@tool
extends HSplitContainer

signal dirtiness_changed()

const JsonStore := preload("res://addons/content_studio/studio_json_store.gd")
const Profiles := preload("res://addons/content_studio/studio_tune_profiles.gd")
const Locale := preload("res://addons/content_studio/studio_locale.gd")

var _data_by_file: Dictionary = {}
var _loaded_mtimes: Dictionary = {}
var _dirty := false
var _loading := false
var _current_group_id := ""
var _field_controls: Dictionary = {}


@onready var _group_tree: Tree = %TuneGroupTree
@onready var _form: VBoxContainer = %TuneForm
@onready var _source_label: Label = %TuneSourceLabel


func _ready() -> void:
	_group_tree.item_selected.connect(_on_group_selected)
	reload_all()


func is_dirty() -> bool:
	return _dirty


func reload_all() -> void:
	_loading = true
	_data_by_file.clear()
	_loaded_mtimes.clear()
	for file_path in Profiles.watched_files():
		_data_by_file[file_path] = JsonStore.load_json(file_path)
		_loaded_mtimes[file_path] = JsonStore.get_modified_time(file_path)
	_refresh_group_tree()
	if _current_group_id.is_empty() and Profiles.groups().size() > 0:
		_current_group_id = str(Profiles.groups()[0].get("id", ""))
	_select_group(_current_group_id)
	_dirty = false
	_loading = false
	dirtiness_changed.emit()


func commit() -> void:
	_commit_current_group()


func save_all() -> Array[Dictionary]:
	commit()
	var results: Array[Dictionary] = []
	for file_path in Profiles.watched_files():
		if not _data_by_file.has(file_path):
			continue
		var result := JsonStore.save_json(file_path, _data_by_file[file_path])
		results.append(result)
		if bool(result.get("ok", false)):
			_loaded_mtimes[file_path] = JsonStore.get_modified_time(file_path)
	if results.all(func(item: Dictionary) -> bool: return bool(item.get("ok", false))):
		_dirty = false
		dirtiness_changed.emit()
	return results


func get_loaded_mtimes() -> Dictionary:
	return _loaded_mtimes.duplicate()


func check_external_changes() -> Array[String]:
	var changed: Array[String] = []
	for file_path in Profiles.watched_files():
		var disk_mtime := JsonStore.get_modified_time(file_path)
		if disk_mtime > 0 and disk_mtime != int(_loaded_mtimes.get(file_path, 0)):
			changed.append(file_path)
	return changed


func reload_external(paths: Array[String]) -> void:
	_loading = true
	for file_path in paths:
		if file_path in Profiles.watched_files():
			_data_by_file[file_path] = JsonStore.load_json(file_path)
			_loaded_mtimes[file_path] = JsonStore.get_modified_time(file_path)
	_refresh_current_group_fields()
	_loading = false


func validate() -> Array[Dictionary]:
	commit()
	return Profiles.validate(_data_by_file)


func _refresh_group_tree() -> void:
	_group_tree.clear()
	var root: TreeItem = _group_tree.create_item()
	for group in Profiles.groups():
		var item: TreeItem = _group_tree.create_item(root)
		item.set_text(0, str(group.get("title", "")))
		item.set_metadata(0, str(group.get("id", "")))
		if str(group.get("id", "")) == _current_group_id:
			item.select(0)


func _on_group_selected() -> void:
	var selected: TreeItem = _group_tree.get_selected()
	if selected == null:
		return
	_commit_current_group()
	_current_group_id = str(selected.get_metadata(0))
	_refresh_current_group_fields()


func _select_group(group_id: String) -> void:
	_current_group_id = group_id
	var root: TreeItem = _group_tree.get_root()
	if root == null:
		return
	var item: TreeItem = root.get_first_child()
	while item != null:
		if str(item.get_metadata(0)) == group_id:
			item.select(0)
			_refresh_current_group_fields()
			return
		item = item.get_next()


func _refresh_current_group_fields() -> void:
	for child in _form.get_children():
		child.queue_free()
	_field_controls.clear()
	var group := _group_for_id(_current_group_id)
	if group.is_empty():
		_source_label.text = Locale.pick("选择左侧分组开始调参。", "Select a group on the left to begin tuning.")
		return
	var file_path := str(group.get("file", ""))
	_source_label.text = Locale.pick("源文件：%s", "Source file: %s") % file_path
	var root: Dictionary = _data_by_file.get(file_path, {})
	for field in group.get("fields", []):
		if not field is Dictionary:
			continue
		var path: Array = field.get("path", [])
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var label := Label.new()
		label.text = str(field.get("label", ""))
		label.custom_minimum_size.x = 220
		row.add_child(label)
		var spin := SpinBox.new()
		spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		spin.min_value = float(field.get("min", 0))
		spin.max_value = float(field.get("max", 999))
		spin.step = float(field.get("step", 1))
		spin.rounded = float(field.get("step", 1)) >= 1.0
		var value = JsonStore.get_nested_value(root, path)
		spin.value = float(value) if value is int or value is float else 0.0
		spin.value_changed.connect(func(_v: float) -> void: _on_field_changed())
		row.add_child(spin)
		_form.add_child(row)
		_field_controls[_field_key(path)] = {"spin": spin, "path": path, "file": file_path}


func _commit_current_group() -> void:
	if _loading or _field_controls.is_empty():
		return
	for key in _field_controls:
		var entry: Dictionary = _field_controls[key]
		var spin: SpinBox = entry.get("spin")
		var path: Array = entry.get("path", [])
		var file_path := str(entry.get("file", ""))
		if spin == null or not _data_by_file.has(file_path):
			continue
		var root: Dictionary = _data_by_file[file_path]
		var value: Variant = spin.value
		if float(entry.get("step", 1)) >= 1.0:
			value = int(roundf(spin.value))
		JsonStore.set_nested_value(root, path, value)


func _group_for_id(group_id: String) -> Dictionary:
	for group in Profiles.groups():
		if str(group.get("id", "")) == group_id:
			return group
	return {}


func _field_key(path: Array) -> String:
	var parts: PackedStringArray = []
	for key in path:
		parts.append(str(key))
	return "|".join(parts)


func _on_field_changed() -> void:
	if _loading:
		return
	_dirty = true
	dirtiness_changed.emit()
