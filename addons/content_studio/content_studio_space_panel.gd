@tool
extends HSplitContainer

signal open_scene_requested(scene_path: String)
signal space_focus_requested(space_id: String)
const Locale := preload("res://addons/content_studio/studio_locale.gd")

var _world_index: Dictionary = {}
var _current_space_id := ""


@onready var _space_tree: Tree = %SpaceTree
@onready var _space_search: LineEdit = %SpaceSearch
@onready var _space_detail: RichTextLabel = %SpaceDetail
@onready var _open_scene_button: Button = %SpaceOpenSceneButton


func _ready() -> void:
	_space_tree.item_selected.connect(_on_space_selected)
	_space_search.text_changed.connect(func(_text: String) -> void: _refresh_space_tree())
	_open_scene_button.pressed.connect(_on_open_scene_pressed)


func bind_world_index(world_index: Dictionary) -> void:
	_world_index = world_index
	_refresh_space_tree()


func focus_space(space_id: String) -> void:
	_current_space_id = space_id
	_space_search.text = ""
	_refresh_space_tree()
	var root: TreeItem = _space_tree.get_root()
	if root == null:
		return
	var item: TreeItem = root.get_first_child()
	while item != null:
		var child: TreeItem = item.get_first_child()
		while child != null:
			var meta = child.get_metadata(0)
			if meta is Dictionary and str(meta.get("space_id", "")) == space_id:
				child.select(0)
				_on_space_selected()
				return
			child = child.get_next()
		item = item.get_next()


func _refresh_space_tree() -> void:
	_space_tree.clear()
	var root: TreeItem = _space_tree.create_item()
	var query := _space_search.text.strip_edges().to_lower()
	for region in _world_index.get("regions", []):
		if not region is Dictionary:
			continue
		var region_id := str(region.get("region_id", ""))
		var region_title := _localized(region.get("title", {}), "zh")
		var region_item: TreeItem = null
		for space in region.get("spaces", []):
			if not space is Dictionary:
				continue
			var space_id := str(space.get("space_id", ""))
			var haystack := ("%s %s %s %s" % [region_id, region_title, space_id, str(space.get("title", ""))]).to_lower()
			if not query.is_empty() and query not in haystack:
				continue
			if region_item == null:
				region_item = _space_tree.create_item(root)
				region_item.set_text(0, "%s  [%s]" % [region_title, region_id])
				region_item.set_metadata(0, {"kind": "region", "region_id": region_id})
			var item: TreeItem = _space_tree.create_item(region_item)
			item.set_text(0, "%s  [%s]" % [str(space.get("title", space_id)), space_id])
			item.set_metadata(0, {"kind": "space", "space_id": space_id, "scene": str(space.get("scene", ""))})
			if space_id == _current_space_id:
				item.select(0)


func _on_space_selected() -> void:
	var selected: TreeItem = _space_tree.get_selected()
	if selected == null:
		return
	var meta = selected.get_metadata(0)
	if not meta is Dictionary or str(meta.get("kind", "")) != "space":
		return
	_current_space_id = str(meta.get("space_id", ""))
	_space_detail.text = _build_space_detail(_current_space_id, str(meta.get("scene", "")))


func _build_space_detail(space_id: String, scene_path: String) -> String:
	var space_row: Dictionary = {}
	for region in _world_index.get("regions", []):
		if not region is Dictionary:
			continue
		for space in region.get("spaces", []):
			if space is Dictionary and str(space.get("space_id", "")) == space_id:
				space_row = space
				break
	var lines: PackedStringArray = []
	lines.append("[b]%s[/b]" % _bb(str(space_row.get("title", space_id))))
	lines.append("[color=#9ab]%s[/color]" % _bb(space_id))
	lines.append(Locale.pick("场景：%s", "Scene: %s") % _bb(scene_path))
	lines.append(Locale.pick("类型：%s", "Kind: %s") % _bb(str(space_row.get("kind", ""))))
	lines.append("")
	lines.append(Locale.pick("[b]链接地点[/b]", "[b]Linked Spaces[/b]"))
	for link in space_row.get("links", []):
		lines.append("• %s" % _bb(str(link)))
	lines.append("")
	lines.append(Locale.pick("[b]场景锚点[/b]", "[b]Scene Markers[/b]"))
	for anchor in _anchors_for_space(space_id):
		lines.append("• %s  %s  [%s]" % [_bb(str(anchor.get("node_name", ""))), _bb(str(anchor.get("entity_id", ""))), _bb(str(anchor.get("marker_group", "")))])
	lines.append("")
	lines.append(Locale.pick("[b]地上物品[/b]", "[b]Ground Items[/b]"))
	for pickup in _pickups_for_space(space_id):
		lines.append("• %s" % _bb(str(pickup.get("item_id", ""))))
	lines.append("")
	lines.append(Locale.pick("[b]事件挂点[/b]", "[b]Event Markers[/b]"))
	for marker in _markers_for_space(space_id):
		lines.append("• %s" % _bb(str(marker.get("marker_id", ""))))
	return "\n".join(lines)


func _anchors_for_space(space_id: String) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for anchor in _world_index.get("scene_anchors", []):
		if anchor is Dictionary and str(anchor.get("space_id", "")) == space_id:
			rows.append(anchor)
	return rows


func _pickups_for_space(space_id: String) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for region in _world_index.get("regions", []):
		if not region is Dictionary:
			continue
		for pickup in region.get("scene_pickups", []):
			if pickup is Dictionary and str(pickup.get("space_id", "")) == space_id:
				rows.append(pickup)
	return rows


func _markers_for_space(space_id: String) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for marker in Store.scan_scene_markers():
		if marker is Dictionary and str(marker.get("space_id", "")) == space_id:
			rows.append(marker)
	return rows


func _on_open_scene_pressed() -> void:
	var selected: TreeItem = _space_tree.get_selected()
	if selected == null:
		return
	var meta = selected.get_metadata(0)
	if not meta is Dictionary:
		return
	var scene_path := str(meta.get("scene", ""))
	if scene_path.is_empty():
		return
	open_scene_requested.emit(scene_path)


func _localized(value, locale: String) -> String:
	if value is Dictionary:
		return str(value.get(locale, value.get("zh", value.get("en", ""))))
	return str(value)


func _bb(text: String) -> String:
	return text.replace("[", "[lb]")


const Store := preload("res://addons/content_studio/content_store.gd")
