@tool
extends HSplitContainer

signal dirtiness_changed()
signal region_selected(region_id: String)
signal navigate_requested(action: String, payload: Dictionary)
signal region_event_requested(kind: String, region_id: String)

const WorldIndex := preload("res://addons/content_studio/studio_world_index.gd")
const RegionEvents := preload("res://addons/content_studio/studio_region_events.gd")
const Locale := preload("res://addons/content_studio/studio_locale.gd")

var _content: Dictionary = {}
var _world_index: Dictionary = {}
var _current_region_id := ""
var _dirty := false
var _loading := false
var _refreshing_tree := false


@onready var _region_tree: Tree = %RegionTree
@onready var _region_search: LineEdit = %RegionSearch
@onready var _region_detail: RichTextLabel = %RegionDetail
@onready var _region_title_zh: LineEdit = %RegionTitleZh
@onready var _region_title_en: LineEdit = %RegionTitleEn
@onready var _region_summary_zh: TextEdit = %RegionSummaryZh
@onready var _region_summary_en: TextEdit = %RegionSummaryEn
@onready var _region_notes: TextEdit = %RegionNotes
@onready var _add_location_event_button: Button = %AddLocationEventButton
@onready var _add_random_event_button: Button = %AddRandomEventButton


func _ready() -> void:
	_region_tree.item_selected.connect(_on_region_selected)
	_region_tree.item_activated.connect(_on_region_activated)
	_region_search.text_changed.connect(func(_text: String) -> void: _refresh_region_tree())
	_region_detail.meta_clicked.connect(_on_detail_meta_clicked)
	_add_location_event_button.pressed.connect(func() -> void: _request_region_event(RegionEvents.CHAIN_KIND_LOCATION))
	_add_random_event_button.pressed.connect(func() -> void: _request_region_event(RegionEvents.CHAIN_KIND_RANDOM))
	for field in [_region_title_zh, _region_title_en, _region_summary_zh, _region_summary_en, _region_notes]:
		field.text_changed.connect(_on_field_changed)


func is_dirty() -> bool:
	return _dirty


func bind_content(content: Dictionary, world_index: Dictionary) -> void:
	_loading = true
	_content = content
	_world_index = world_index
	_refresh_region_tree()
	if _current_region_id.is_empty() and not _world_index.get("regions", []).is_empty():
		# Initial display is not a user navigation request. Emitting region_selected
		# here used to force the Character tab to the first region,
		# making a valid character catalogue in another region appear empty.
		_current_region_id = str(_world_index.get("regions", [])[0].get("region_id", ""))
		_load_region_form(_current_region_id)
		_sync_tree_selection(_current_region_id)
	elif not _current_region_id.is_empty():
		_load_region_form(_current_region_id)
	_dirty = false
	_loading = false


func commit() -> void:
	if _current_region_id.is_empty():
		return
	var regions: Array = _content.get("regions", [])
	var index := _region_index(_current_region_id)
	var region: Dictionary = {}
	if index >= 0:
		region = regions[index]
	else:
		index = regions.size()
	region["region_id"] = _current_region_id
	region["title"] = {"zh": _region_title_zh.text.strip_edges(), "en": _region_title_en.text.strip_edges()}
	region["summary"] = {"zh": _region_summary_zh.text.strip_edges(), "en": _region_summary_en.text.strip_edges()}
	region["notes"] = _region_notes.text.strip_edges()
	if index >= regions.size():
		regions.append(region)
	else:
		regions[index] = region
	_content["regions"] = regions


func get_current_region_id() -> String:
	return _current_region_id


func _refresh_region_tree() -> void:
	_refreshing_tree = true
	_region_tree.clear()
	var root: TreeItem = _region_tree.create_item()
	var query := _region_search.text.strip_edges().to_lower()
	var chapter_items: Dictionary = {}
	var chapter_totals := _chapter_totals()
	for region in _world_index.get("regions", []):
		if not region is Dictionary:
			continue
		var region_id := str(region.get("region_id", ""))
		var title_zh := _localized(region.get("title", {}), "zh")
		var display_title := _localized(region.get("title", {}), "en" if Locale.is_english() else "zh")
		var haystack := ("%s %s %s" % [region_id, title_zh, _localized(region.get("title", {}), "en")]).to_lower()
		if not query.is_empty() and query not in haystack:
			continue
		var parent := root
		var chapter_id := str(region.get("chapter_id", ""))
		if not chapter_id.is_empty():
			if not chapter_items.has(chapter_id):
				var chapter_item: TreeItem = _region_tree.create_item(root)
				var chapter_title := _localized(region.get("chapter_title", {}), "en" if Locale.is_english() else "zh")
				var totals: Dictionary = chapter_totals.get(chapter_id, {})
				chapter_item.set_text(0, Locale.pick("%s  [%s]  %d分区 · %d地点 · %d事件", "%s  [%s]  %d regions · %d spaces · %d events") % [
					chapter_title,
					chapter_id,
					int(totals.get("regions", 0)),
					int(totals.get("spaces", 0)),
					int(totals.get("events", 0)),
				])
				chapter_item.set_selectable(0, false)
				chapter_item.collapsed = false
				chapter_items[chapter_id] = chapter_item
			parent = chapter_items[chapter_id]
		var item: TreeItem = _region_tree.create_item(parent)
		var space_count: int = region.get("spaces", []).size()
		var event_count: int = region.get("events", []).size()
		var location_count := 0
		var random_count := 0
		for event in region.get("events", []):
			if not event is Dictionary:
				continue
			match str(event.get("chain_kind", "main")):
				RegionEvents.CHAIN_KIND_LOCATION: location_count += 1
				RegionEvents.CHAIN_KIND_RANDOM: random_count += 1
		item.set_text(0, Locale.pick("%s  [%s]  %d地点 · %d事件（地点%d/随机%d）", "%s  [%s]  %d spaces · %d events (space %d / random %d)") % [
			display_title, region_id, space_count, event_count, location_count, random_count,
		])
		item.set_metadata(0, region_id)
		if region_id == _current_region_id:
			item.select(0)
	_refreshing_tree = false


func _chapter_totals() -> Dictionary:
	var totals := {}
	for region in _world_index.get("regions", []):
		if not region is Dictionary:
			continue
		var chapter_id := str(region.get("chapter_id", ""))
		if chapter_id.is_empty():
			continue
		var row: Dictionary = totals.get(chapter_id, {"regions": 0, "spaces": 0, "events": 0})
		row["regions"] = int(row.get("regions", 0)) + 1
		row["spaces"] = int(row.get("spaces", 0)) + region.get("spaces", []).size()
		row["events"] = int(row.get("events", 0)) + region.get("events", []).size()
		totals[chapter_id] = row
	return totals


func _on_region_selected() -> void:
	if _refreshing_tree:
		return
	var selected: TreeItem = _region_tree.get_selected()
	if selected == null:
		return
	commit()
	_select_region(str(selected.get_metadata(0)))


func _select_region(region_id: String) -> void:
	if region_id.is_empty():
		return
	_current_region_id = region_id
	_load_region_form(region_id)
	_sync_tree_selection(region_id)
	region_selected.emit(region_id)


func _sync_tree_selection(region_id: String) -> void:
	# Rebuilding the Tree from inside item_selected invalidates the clicked item and
	# can leave the highlight on one row while the detail pane still shows another.
	# Keep the existing rows and only synchronize their selected state.
	var root := _region_tree.get_root()
	if root == null:
		return
	_refreshing_tree = true
	var item := _find_region_item(root, region_id)
	if item != null:
		item.select(0)
		_region_tree.scroll_to_item(item)
	_refreshing_tree = false


func _find_region_item(parent: TreeItem, region_id: String) -> TreeItem:
	var item := parent.get_first_child()
	while item != null:
		if str(item.get_metadata(0)) == region_id:
			return item
		var nested := _find_region_item(item, region_id)
		if nested != null:
			return nested
		item = item.get_next()
	return null


func _load_region_form(region_id: String) -> void:
	_loading = true
	var region := _region_row(region_id)
	_region_detail.text = _build_detail(region)
	var authored := _authored_region(region_id)
	_region_title_zh.text = _localized(authored.get("title", region.get("title", {})), "zh")
	_region_title_en.text = _localized(authored.get("title", region.get("title", {})), "en")
	_region_summary_zh.text = _localized(authored.get("summary", {}), "zh")
	_region_summary_en.text = _localized(authored.get("summary", {}), "en")
	_region_notes.text = str(authored.get("notes", ""))
	_add_location_event_button.disabled = region_id.is_empty()
	_add_random_event_button.disabled = region_id.is_empty()
	_loading = false


func _build_detail(region: Dictionary) -> String:
	if region.is_empty():
		return Locale.pick("选择左侧区域查看详情。", "Select a region on the left to view details.")
	var lines: PackedStringArray = []
	lines.append("[b]%s[/b]  [color=#9ab]%s[/color]" % [_bb(_localized(region.get("title", {}), "en" if Locale.is_english() else "zh")), _bb(str(region.get("region_id", "")))])
	lines.append("")
	lines.append(_bb(_localized(region.get("summary", {}), "en" if Locale.is_english() else "zh")))
	lines.append("")
	lines.append(Locale.pick("[b]地点[/b]（%d）", "[b]Spaces[/b] (%d)") % region.get("spaces", []).size())
	for space in region.get("spaces", []):
		if space is Dictionary:
			var space_id := str(space.get("space_id", ""))
			lines.append("• [url=space:%s]%s[/url]  [color=#9ab]%s[/color]  %s" % [
				space_id,
				_bb(str(space.get("title", ""))),
				_bb(space_id),
				_bb(str(space.get("kind", ""))),
			])
	lines.append("")
	_append_event_group(lines, region, Locale.pick("主线剧情", "Main Story"), RegionEvents.CHAIN_KIND_MAIN)
	_append_event_group(lines, region, Locale.pick("地点事件", "Space Events"), RegionEvents.CHAIN_KIND_LOCATION)
	_append_event_group(lines, region, Locale.pick("随机事件", "Random Events"), RegionEvents.CHAIN_KIND_RANDOM)
	lines.append("")
	lines.append(Locale.pick("[b]角色[/b]（%d）", "[b]Characters[/b] (%d)") % region.get("npcs", []).size())
	for actor in region.get("npcs", []):
		if actor is Dictionary:
			lines.append("• [url=character:%s]%s[/url]  [color=#9ab]%s[/color]  @%s  %s" % [
				str(actor.get("entry_id", actor.get("entity_id", ""))),
				_bb(_localized(actor.get("title", {}), "en" if Locale.is_english() else "zh")),
				_bb(str(actor.get("entity_id", ""))),
				_bb(str(actor.get("space_id", ""))),
				_bb(str(actor.get("source", ""))),
			])
	lines.append("")
	lines.append(Locale.pick("[b]精英[/b]（%d）  [b]Boss[/b]（%d）  [b]怪物[/b]（%d）", "[b]Elites[/b] (%d)  [b]Bosses[/b] (%d)  [b]Monsters[/b] (%d)") % [
		region.get("elites", []).size(),
		region.get("bosses", []).size(),
		region.get("monsters", []).size(),
	])
	for actor in region.get("elites", []):
		if actor is Dictionary:
			lines.append((Locale.pick("• 精英 %s", "• Elite %s") + "  [color=#9ab]%s[/color]") % [_bb(_localized(actor.get("title", {}), "en" if Locale.is_english() else "zh")), _bb(str(actor.get("entity_id", "")))])
	for actor in region.get("bosses", []):
		if actor is Dictionary:
			lines.append("• Boss %s  [color=#9ab]%s[/color]" % [_bb(_localized(actor.get("title", {}), "en" if Locale.is_english() else "zh")), _bb(str(actor.get("entity_id", "")))])
	for actor in region.get("monsters", []):
		if actor is Dictionary:
			lines.append((Locale.pick("• 怪物 %s", "• Monster %s") + "  [color=#9ab]%s[/color]") % [_bb(_localized(actor.get("title", {}), "en" if Locale.is_english() else "zh")), _bb(str(actor.get("entity_id", "")))])
	lines.append("")
	lines.append(Locale.pick("[b]物件与书籍[/b]（%d）", "[b]Objects & Books[/b] (%d)") % region.get("archive", region.get("books", [])).size())
	for record in region.get("archive", region.get("books", [])):
		if record is Dictionary:
			var space_labels: PackedStringArray = []
			for space_value in record.get("space_ids", []):
				space_labels.append(str(space_value))
			lines.append(Locale.pick("• [%s] %s  [color=#9ab]%s[/color]  出生地点：%s", "• [%s] %s  [color=#9ab]%s[/color]  Spawn spaces: %s") % [
				_bb(str(record.get("item_type", "ITEM"))),
				_bb(_localized(record.get("title", {}), "en" if Locale.is_english() else "zh")),
				_bb(str(record.get("record_id", record.get("book_id", "")))),
				_bb(", ".join(space_labels)),
			])
	lines.append("")
	lines.append(Locale.pick("[b]场景扫描[/b]：%d 个锚点，%d 个地上物品", "[b]Scene scan[/b]: %d markers, %d ground items") % [region.get("scene_anchors", []).size(), region.get("scene_pickups", []).size()])
	return "\n".join(lines)


func _append_event_group(lines: PackedStringArray, region: Dictionary, title: String, kind: String) -> void:
	var matched: Array[Dictionary] = []
	for event in region.get("events", []):
		if event is Dictionary and str(event.get("chain_kind", RegionEvents.CHAIN_KIND_MAIN)) == kind:
			matched.append(event)
	lines.append(Locale.pick("[b]%s[/b]（%d）", "[b]%s[/b] (%d)") % [title, matched.size()])
	for event in matched:
		var event_id := str(event.get("event_id", ""))
		var enabled := Locale.pick("启用", "enabled") if bool(event.get("enabled", true)) else Locale.pick("停用", "disabled")
		var extra := ""
		if kind == RegionEvents.CHAIN_KIND_RANDOM:
			extra = "  %.0f%%" % (float(event.get("chance", 0.0)) * 100.0)
		elif kind == RegionEvents.CHAIN_KIND_LOCATION:
			extra = "  @%s #%s" % [str(event.get("space_id", "")), str(event.get("marker_id", ""))]
		lines.append("• [url=event:%s]%s[/url]  [color=#9ab]%s[/color]%s  %s" % [
			event_id,
			_bb(_localized(event.get("title", {}), "en" if Locale.is_english() else "zh")),
			_bb(event_id),
			extra,
			enabled,
		])
	if matched.is_empty():
		lines.append(Locale.pick("• （暂无）", "• (none)"))


func _request_region_event(kind: String) -> void:
	if _current_region_id.is_empty():
		return
	region_event_requested.emit(kind, _current_region_id)


func _region_row(region_id: String) -> Dictionary:
	for region in _world_index.get("regions", []):
		if region is Dictionary and str(region.get("region_id", "")) == region_id:
			return region
	return {}


func _authored_region(region_id: String) -> Dictionary:
	for raw_region in _content.get("regions", []):
		if raw_region is Dictionary and str(raw_region.get("region_id", "")) == region_id:
			return raw_region
	return {}


func _region_index(region_id: String) -> int:
	var regions: Array = _content.get("regions", [])
	for index in range(regions.size()):
		if regions[index] is Dictionary and str(regions[index].get("region_id", "")) == region_id:
			return index
	return -1


func _on_region_activated() -> void:
	var selected: TreeItem = _region_tree.get_selected()
	if selected == null:
		return
	navigate_requested.emit("region_characters", {"region_id": str(selected.get_metadata(0))})


func _on_detail_meta_clicked(meta: Variant) -> void:
	var text := str(meta)
	if text.begins_with("event:"):
		navigate_requested.emit("event", {"event_id": text.substr(6)})
	elif text.begins_with("character:"):
		navigate_requested.emit("character", {"entry_id": text.substr(10)})
	elif text.begins_with("space:"):
		navigate_requested.emit("space", {"space_id": text.substr(6)})


func _localized(value, locale: String) -> String:
	if value is Dictionary:
		return str(value.get(locale, value.get("zh", value.get("en", ""))))
	return str(value)


func _bb(text: String) -> String:
	return text.replace("[", "[lb]")


func _on_field_changed() -> void:
	if _loading:
		return
	_dirty = true
	dirtiness_changed.emit()
