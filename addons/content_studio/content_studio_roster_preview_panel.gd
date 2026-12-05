@tool
extends VBoxContainer

const EntityBinding := preload("res://addons/content_studio/studio_entity_binding.gd")
const Workspace := preload("res://addons/content_studio/studio_workspace.gd")
const Locale := preload("res://addons/content_studio/studio_locale.gd")

var _world_index: Dictionary = {}
var _filter_region := ""


@onready var _region_filter: OptionButton = %RosterRegionFilter
@onready var _grid: GridContainer = %RosterCardGrid
@onready var _hint: Label = %RosterPreviewHint


func _ready() -> void:
	_region_filter.item_selected.connect(func(_index: int) -> void: _refresh_cards())


func bind_world_index(world_index: Dictionary) -> void:
	_world_index = world_index
	_refresh_region_filter()
	_refresh_cards()


func set_region_filter(region_id: String) -> void:
	_filter_region = region_id
	for index in range(_region_filter.item_count):
		if str(_region_filter.get_item_metadata(index)) == region_id:
			_region_filter.select(index)
			break
	_refresh_cards()


func _refresh_region_filter() -> void:
	_region_filter.clear()
	_region_filter.add_item(Locale.pick("全部区域", "All Regions"))
	_region_filter.set_item_metadata(0, "")
	for region in _world_index.get("regions", []):
		if not region is Dictionary:
			continue
		var region_id := str(region.get("region_id", ""))
		var title := _localized(region.get("title", {}), "en" if Locale.is_english() else "zh")
		_region_filter.add_item("%s  [%s]" % [title, region_id])
		_region_filter.set_item_metadata(_region_filter.item_count - 1, region_id)
	if _filter_region.is_empty():
		_region_filter.select(0)
	else:
		set_region_filter(_filter_region)


func _refresh_cards() -> void:
	_filter_region = str(_region_filter.get_item_metadata(_region_filter.selected))
	for child in _grid.get_children():
		child.queue_free()
	var count := 0
	for region in _world_index.get("regions", []):
		if not region is Dictionary:
			continue
		var region_id := str(region.get("region_id", ""))
		if not _filter_region.is_empty() and region_id != _filter_region:
			continue
		for actor in _all_actors(region):
			_grid.add_child(_make_card(region, actor))
			count += 1
	_hint.text = Locale.pick("共 %d 个角色条目。填写 portrait_path 后此处显示预览图。", "%d character records. Fill in portrait_path to show a preview here.") % count


func _all_actors(region: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for key in ["npcs", "elites", "bosses", "monsters"]:
		for actor in region.get(key, []):
			if actor is Dictionary:
				rows.append(actor)
	return rows


func _make_card(region: Dictionary, actor: Dictionary) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(180, 220)
	var body := VBoxContainer.new()
	body.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_child(body)
	var portrait := TextureRect.new()
	portrait.custom_minimum_size = Vector2(160, 120)
	portrait.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var status := EntityBinding.resolve_status(actor, _world_index.get("scene_anchors", []))
	var portrait_path := str(status.get("portrait_path", ""))
	if portrait_path.begins_with("res://"):
		portrait.texture = Workspace.load_texture(portrait_path)
	body.add_child(portrait)
	var title := Label.new()
	title.text = "%s\n[%s] %s" % [
		_localized(actor.get("title", {}), "en" if Locale.is_english() else "zh"),
		str(actor.get("role", "")),
		str(actor.get("entity_id", "")),
	]
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(title)
	var meta := Label.new()
	meta.text = "%s\n@%s\n%s" % [
		_localized(region.get("title", {}), "en" if Locale.is_english() else "zh"),
		str(actor.get("space_id", "")),
		Locale.message(str(status.get("label", ""))),
	]
	meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	meta.add_theme_color_override("font_color", Color("9ab0a0"))
	body.add_child(meta)
	return panel


func _localized(value, locale: String) -> String:
	if value is Dictionary:
		return str(value.get(locale, value.get("zh", value.get("en", ""))))
	return str(value)
