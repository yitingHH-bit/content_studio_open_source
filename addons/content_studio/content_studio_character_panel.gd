@tool
extends HSplitContainer

signal dirtiness_changed()
signal jump_to_region(region_id: String)

const Store := preload("res://addons/content_studio/content_store.gd")
const WorldIndex := preload("res://addons/content_studio/studio_world_index.gd")
const EntityBinding := preload("res://addons/content_studio/studio_entity_binding.gd")
const Locale := preload("res://addons/content_studio/studio_locale.gd")

var _content: Dictionary = {}
var _world_index: Dictionary = {}
var _visible_indices: Array[int] = []
var _current_index := -1
var _dirty := false
var _loading := false
var _filter_region := ""


@onready var _region_filter: OptionButton = %CharacterRegionFilter
@onready var _character_search: LineEdit = %CharacterSearch
@onready var _character_list: ItemList = %CharacterList
@onready var _entry_id: LineEdit = %CharacterEntryId
@onready var _region_id: LineEdit = %CharacterRegionId
@onready var _entity_id: LineEdit = %CharacterEntityId
@onready var _binding_id: LineEdit = %CharacterBindingId
@onready var _role: OptionButton = %CharacterRole
@onready var _space_id: LineEdit = %CharacterSpaceId
@onready var _anchor_node: LineEdit = %CharacterAnchorNode
@onready var _presence: OptionButton = %CharacterPresence
@onready var _title_zh: LineEdit = %CharacterTitleZh
@onready var _title_en: LineEdit = %CharacterTitleEn
@onready var _summary_zh: TextEdit = %CharacterSummaryZh
@onready var _summary_en: TextEdit = %CharacterSummaryEn
@onready var _portrait_path: LineEdit = %CharacterPortraitPath
@onready var _map_sprite_path: LineEdit = %CharacterMapSpritePath
@onready var _binding_status: Label = %CharacterBindingStatus
@onready var _entry_hint: Label = %CharacterEntryHint
@onready var _entity_hint: Label = %CharacterEntityHint
@onready var _scene_hint: Label = %CharacterSceneHint


func _ready() -> void:
	_populate_roles()
	_populate_presence()
	_region_filter.item_selected.connect(func(_index: int) -> void: _on_filter_changed())
	_character_search.text_changed.connect(func(_text: String) -> void: _refresh_character_list())
	_character_list.item_selected.connect(_on_character_selected)
	%NewCharacterButton.pressed.connect(_new_character)
	%DuplicateCharacterButton.pressed.connect(_duplicate_character)
	%DeleteCharacterButton.pressed.connect(_delete_character)
	%PickCharacterSpaceButton.pressed.connect(_open_space_picker)
	%PickCharacterAnchorButton.pressed.connect(_open_anchor_picker)
	%CharacterOpenSceneButton.pressed.connect(_open_scene_for_character)
	for field in [_entry_id, _region_id, _entity_id, _binding_id, _space_id, _anchor_node, _portrait_path, _map_sprite_path, _title_zh, _title_en, _summary_zh, _summary_en, _role, _presence]:
		if field is LineEdit:
			field.text_changed.connect(_on_field_changed)
		elif field is TextEdit:
			field.text_changed.connect(_on_field_changed)
		elif field is OptionButton:
			field.item_selected.connect(func(_index: int) -> void: _on_field_changed())


func is_dirty() -> bool:
	return _dirty


func bind_content(content: Dictionary, world_index: Dictionary) -> void:
	_loading = true
	_content = content
	_world_index = world_index
	_refresh_region_filter()
	_refresh_character_list()
	if _current_index < 0 and not _visible_indices.is_empty():
		_current_index = _visible_indices[0]
		_load_character_form()
	_loading = false
	_dirty = false


func commit() -> void:
	_commit_current_character()


func set_region_filter(region_id: String) -> void:
	_filter_region = region_id
	for index in range(_region_filter.item_count):
		if str(_region_filter.get_item_metadata(index)) == region_id:
			_region_filter.select(index)
			break
	_refresh_character_list()


func select_entry(entry_id: String) -> void:
	_commit_current_character()
	for index in range(_visible_indices.size()):
		var real_index: int = _visible_indices[index]
		var entry := _character_at(real_index)
		if str(entry.get("entry_id", "")) == entry_id or str(entry.get("entity_id", "")) == entry_id:
			_character_list.select(index)
			_current_index = real_index
			_load_character_form()
			return


func get_filter_region() -> String:
	return _filter_region


func _populate_roles() -> void:
	_role.clear()
	for role in ["NPC", "ELITE", "BOSS", "MONSTER"]:
		_role.add_item(role)
		_role.set_item_metadata(_role.item_count - 1, role)


func _populate_presence() -> void:
	_presence.clear()
	for value in ["ANY", "DAY", "NIGHT", "RIFT"]:
		_presence.add_item(value)
		_presence.set_item_metadata(_presence.item_count - 1, value)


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
	if not _filter_region.is_empty():
		set_region_filter(_filter_region)
	else:
		_region_filter.select(0)


func _on_filter_changed() -> void:
	_commit_current_character()
	_filter_region = str(_region_filter.get_item_metadata(_region_filter.selected))
	_refresh_character_list()


func _refresh_character_list() -> void:
	var selected_entry := _current_entry_id()
	_character_list.clear()
	_visible_indices.clear()
	var query := _character_search.text.strip_edges().to_lower()
	var characters: Array = _content.get("characters", [])
	for index in range(characters.size()):
		if not characters[index] is Dictionary:
			continue
		var entry: Dictionary = characters[index]
		if not _filter_region.is_empty() and str(entry.get("region_id", "")) != _filter_region:
			continue
		var haystack := ("%s %s %s %s" % [
			str(entry.get("entry_id", "")),
			str(entry.get("entity_id", "")),
			_localized(entry.get("title", {}), "zh"),
			str(entry.get("space_id", "")),
		]).to_lower()
		if not query.is_empty() and query not in haystack:
			continue
		_visible_indices.append(index)
		_character_list.add_item("%s\n%s · %s" % [
			_localized(entry.get("title", {}), "en" if Locale.is_english() else "zh"),
			str(entry.get("entity_id", "")),
			str(entry.get("role", "NPC")),
		])
		if str(entry.get("entry_id", "")) == selected_entry:
			_character_list.select(_character_list.item_count - 1)


func _on_character_selected(visible_index: int) -> void:
	_commit_current_character()
	if visible_index < 0 or visible_index >= _visible_indices.size():
		return
	_current_index = _visible_indices[visible_index]
	_load_character_form()


func _load_character_form() -> void:
	_loading = true
	var entry := _character_at(_current_index)
	var enabled := not entry.is_empty()
	%CharacterForm.visible = enabled
	if enabled:
		_entry_id.text = str(entry.get("entry_id", ""))
		_region_id.text = str(entry.get("region_id", ""))
		_entity_id.text = str(entry.get("entity_id", ""))
		_binding_id.text = str(entry.get("binding_id", ""))
		_select_option(_role, str(entry.get("role", "NPC")))
		_space_id.text = str(entry.get("space_id", ""))
		_anchor_node.text = str(entry.get("anchor_node", ""))
		_select_option(_presence, str(entry.get("presence", "ANY")))
		_title_zh.text = _localized(entry.get("title", {}), "zh")
		_title_en.text = _localized(entry.get("title", {}), "en")
		_summary_zh.text = _localized(entry.get("summary", {}), "zh")
		_summary_en.text = _localized(entry.get("summary", {}), "en")
		var visual: Dictionary = entry.get("visual", {})
		_portrait_path.text = str(visual.get("portrait_path", ""))
		_map_sprite_path.text = str(visual.get("map_sprite_path", ""))
	_refresh_hints()
	_loading = false


func _commit_current_character() -> void:
	if _current_index < 0:
		return
	var characters: Array = _content.get("characters", [])
	if _current_index >= characters.size():
		return
	var entry: Dictionary = characters[_current_index]
	entry["entry_id"] = _entry_id.text.strip_edges()
	entry["region_id"] = _region_id.text.strip_edges()
	entry["entity_id"] = _entity_id.text.strip_edges()
	entry["binding_id"] = _binding_id.text.strip_edges()
	entry["role"] = str(_role.get_item_metadata(_role.selected))
	entry["space_id"] = _space_id.text.strip_edges()
	entry["anchor_node"] = _anchor_node.text.strip_edges()
	entry["presence"] = str(_presence.get_item_metadata(_presence.selected))
	entry["title"] = {"zh": _title_zh.text.strip_edges(), "en": _title_en.text.strip_edges()}
	entry["summary"] = {"zh": _summary_zh.text.strip_edges(), "en": _summary_en.text.strip_edges()}
	entry["visual"] = {
		"portrait_path": _portrait_path.text.strip_edges(),
		"map_sprite_path": _map_sprite_path.text.strip_edges(),
	}
	characters[_current_index] = entry
	_content["characters"] = characters


func _new_character() -> void:
	_commit_current_character()
	var region_id := _filter_region if not _filter_region.is_empty() else _region_id.text.strip_edges()
	if region_id.is_empty():
		_scene_hint.text = Locale.pick("请先在上方选择区域，或填写所属区域 ID。", "Choose a region above or enter a region ID.")
		return
	var characters: Array = _content.get("characters", [])
	var existing: Dictionary = {}
	for entry in characters:
		if entry is Dictionary:
			existing[str(entry.get("entry_id", ""))] = true
	var new_entry := {
		"entry_id": Store.unique_entry_id("char_", existing),
		"entity_id": "",
		"binding_id": "",
		"role": "NPC",
		"region_id": region_id,
		"space_id": "",
		"anchor_node": "",
		"presence": "ANY",
		"title": {"zh": "新角色", "en": "New Character"},
		"summary": {"zh": "", "en": ""},
	}
	characters.append(new_entry)
	_content["characters"] = characters
	_current_index = characters.size() - 1
	_refresh_character_list()
	_load_character_form()
	_mark_dirty()


func _duplicate_character() -> void:
	_commit_current_character()
	var source := _character_at(_current_index)
	if source.is_empty():
		return
	var characters: Array = _content.get("characters", [])
	var existing: Dictionary = {}
	for entry in characters:
		if entry is Dictionary:
			existing[str(entry.get("entry_id", ""))] = true
	var copy := source.duplicate(true)
	copy["entry_id"] = Store.unique_entry_id("char_", existing)
	copy["entity_id"] = str(source.get("entity_id", "")) + "_copy"
	characters.append(copy)
	_content["characters"] = characters
	_current_index = characters.size() - 1
	_refresh_character_list()
	_load_character_form()
	_mark_dirty()


func _delete_character() -> void:
	if _current_index < 0:
		return
	var characters: Array = _content.get("characters", [])
	if _current_index >= characters.size():
		return
	characters.remove_at(_current_index)
	_content["characters"] = characters
	_current_index = -1 if characters.is_empty() else mini(_current_index, characters.size() - 1)
	_refresh_character_list()
	if _current_index >= 0:
		_load_character_form()
	else:
		%CharacterForm.visible = false
	_mark_dirty()


func _open_space_picker() -> void:
	var menu := PopupMenu.new()
	add_child(menu)
	var region_id := _region_id.text.strip_edges()
	if region_id.is_empty():
		region_id = _filter_region
	for space in WorldIndex.spaces_for_region(region_id):
		var space_id := str(space.get("space_id", ""))
		menu.add_item("%s  [%s]" % [str(space.get("title", space_id)), space_id])
		menu.set_item_metadata(menu.item_count - 1, space_id)
	menu.id_pressed.connect(func(index: int) -> void:
		_space_id.text = str(menu.get_item_metadata(index))
		_on_field_changed()
	)
	menu.popup_hide.connect(menu.queue_free, CONNECT_DEFERRED)
	menu.position = %PickCharacterSpaceButton.get_global_position() + Vector2(0, %PickCharacterSpaceButton.size.y)
	menu.popup()


func _open_anchor_picker() -> void:
	var menu := PopupMenu.new()
	add_child(menu)
	var space_filter := _space_id.text.strip_edges()
	for anchor in _world_index.get("scene_anchors", []):
		if not anchor is Dictionary:
			continue
		if not space_filter.is_empty() and str(anchor.get("space_id", "")) != space_filter:
			continue
		var label := "%s  %s  [%s]" % [str(anchor.get("node_name", "")), str(anchor.get("entity_id", "")), str(anchor.get("marker_group", ""))]
		menu.add_item(label)
		menu.set_item_metadata(menu.item_count - 1, anchor)
	menu.id_pressed.connect(func(index: int) -> void:
		var anchor: Dictionary = menu.get_item_metadata(index)
		_anchor_node.text = str(anchor.get("node_name", ""))
		if _entity_id.text.strip_edges().is_empty():
			_entity_id.text = str(anchor.get("entity_id", ""))
		if _binding_id.text.strip_edges().is_empty():
			_binding_id.text = str(anchor.get("binding_id", ""))
		if _space_id.text.strip_edges().is_empty():
			_space_id.text = str(anchor.get("space_id", ""))
		_on_field_changed()
	)
	menu.popup_hide.connect(menu.queue_free, CONNECT_DEFERRED)
	menu.position = %PickCharacterAnchorButton.get_global_position() + Vector2(0, %PickCharacterAnchorButton.size.y)
	menu.popup()


func _refresh_hints() -> void:
	var entry_conflict := Store.find_character_entry_owner(_content, _entry_id.text.strip_edges(), _current_index)
	_entry_hint.text = "⚠ %s" % Locale.message(entry_conflict) if not entry_conflict.is_empty() else ""
	var entity_conflict := Store.find_character_entity_owner(_content, _entity_id.text.strip_edges(), _current_index)
	_entity_hint.text = "⚠ %s" % Locale.message(entity_conflict) if not entity_conflict.is_empty() else ""
	var entry := _character_at(_current_index)
	if not entry.is_empty():
		var status := EntityBinding.resolve_status(entry, _world_index.get("scene_anchors", []))
		_binding_status.text = Locale.message(str(status.get("label", "")))
	var space_id := _space_id.text.strip_edges()
	var entity_id := _entity_id.text.strip_edges()
	if space_id.is_empty() or entity_id.is_empty():
		_scene_hint.text = Locale.pick("填写地点与 entity_id 后，可与场景锚点对照。", "Enter a space and entity_id to compare against scene markers.")
		return
	var matched := false
	for anchor in _world_index.get("scene_anchors", []):
		if anchor is Dictionary and str(anchor.get("space_id", "")) == space_id and str(anchor.get("entity_id", "")) == entity_id:
			matched = true
			_scene_hint.text = Locale.pick("✓ 场景已找到锚点：%s（%s）", "✓ Scene marker found: %s (%s)") % [str(anchor.get("node_name", "")), str(anchor.get("scene", "")).get_file()]
			return
	_scene_hint.text = Locale.pick("⚠ 当前场景扫描未找到对应锚点；请确认已在地图放置 resident_anchor。", "⚠ No matching marker in the scanned scenes; make sure a resident_anchor is placed on the map.")


func _open_scene_for_character() -> void:
	var entry := _character_at(_current_index)
	var scene_path := ""
	for anchor in _world_index.get("scene_anchors", []):
		if anchor is Dictionary and str(anchor.get("entity_id", "")) == str(entry.get("entity_id", "")):
			scene_path = str(anchor.get("scene", ""))
			break
	if scene_path.is_empty() and not str(entry.get("space_id", "")).is_empty():
		for space in WorldIndex.spaces_for_region(str(entry.get("region_id", ""))):
			if str(space.get("space_id", "")) == str(entry.get("space_id", "")):
				scene_path = str(space.get("scene", ""))
				break
	if scene_path.is_empty():
		_scene_hint.text = Locale.pick("未找到可打开的场景路径。", "No scene path is available to open.")
		return
	if Engine.is_editor_hint() and Engine.has_singleton("EditorInterface"):
		Engine.get_singleton("EditorInterface").open_scene_from_path(scene_path)
	else:
		_scene_hint.text = scene_path


func _character_at(index: int) -> Dictionary:
	var characters: Array = _content.get("characters", [])
	return characters[index] if index >= 0 and index < characters.size() and characters[index] is Dictionary else {}


func _current_entry_id() -> String:
	return str(_character_at(_current_index).get("entry_id", ""))


func _select_option(option: OptionButton, value: String) -> void:
	for index in range(option.item_count):
		if str(option.get_item_metadata(index)) == value:
			option.select(index)
			return


func _localized(value, locale: String) -> String:
	if value is Dictionary:
		return str(value.get(locale, value.get("zh", value.get("en", ""))))
	return str(value)


func _mark_dirty() -> void:
	_dirty = true
	dirtiness_changed.emit()


func _on_field_changed() -> void:
	if _loading:
		return
	_mark_dirty()
	_refresh_hints()
