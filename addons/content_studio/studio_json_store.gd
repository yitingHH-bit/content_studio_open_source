@tool
class_name StudioStudioJsonStore
extends RefCounted

const BACKUP_DIR := "user://content_studio_public/backups"
const MAX_BACKUPS_PER_FILE := 100
const Locale := preload("res://addons/content_studio/studio_locale.gd")


static func load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


static func save_json(path: String, content: Dictionary, create_backup := true) -> Dictionary:
	var original_text := FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
	var backup_path := ""
	if create_backup and FileAccess.file_exists(path):
		var backup := create_backup_snapshot(path, original_text)
		if not bool(backup.get("ok", false)):
			return {"ok": false, "error": "保存前备份失败，已停止写入：%s" % str(backup.get("error", "未知错误")), "path": path}
		backup_path = str(backup.get("backup_path", ""))
	var json_text := JSON.stringify(content, "  ", false, true) + "\n"
	var error := _write_verified_json_text(path, json_text)
	if not error.is_empty() and not original_text.is_empty():
		_write_text(path, original_text)
	return {
		"ok": error.is_empty(),
		"error": error,
		"path": path,
		"backup_path": backup_path,
	}


static func create_backup_snapshot(source_path: String, source_text := "") -> Dictionary:
	if source_text.is_empty() and FileAccess.file_exists(source_path):
		source_text = FileAccess.get_file_as_string(source_path)
	if source_text.is_empty():
		return {"ok": false, "error": "源文件为空或不存在：%s" % source_path}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(BACKUP_DIR))
	var backup_path := _unique_backup_path(source_path)
	var error := _write_text(backup_path, source_text)
	if error.is_empty() and FileAccess.get_file_as_string(backup_path) != source_text:
		error = "备份写入后校验不一致：%s" % backup_path
	if error.is_empty():
		_prune_backups(source_path)
	return {"ok": error.is_empty(), "error": error, "backup_path": backup_path, "source_path": source_path}


static func list_backups(source_path: String) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var directory := DirAccess.open(BACKUP_DIR)
	if directory == null:
		return rows
	var prefix := _backup_prefix(source_path)
	for file_name in directory.get_files():
		if file_name.begins_with(prefix) and file_name.ends_with(".json"):
			var backup_path := BACKUP_DIR.path_join(file_name)
			rows.append({
				"path": backup_path,
				"file_name": file_name,
				"modified_time": int(FileAccess.get_modified_time(backup_path)),
				"size": FileAccess.get_file_as_string(backup_path).length(),
			})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.get("modified_time", 0)) == int(b.get("modified_time", 0)):
			return str(a.get("file_name", "")) > str(b.get("file_name", ""))
		return int(a.get("modified_time", 0)) > int(b.get("modified_time", 0))
	)
	return rows


static func restore_backup(source_path: String, backup_path: String) -> Dictionary:
	if not FileAccess.file_exists(backup_path):
		return {"ok": false, "error": "备份不存在：%s" % backup_path}
	var backup_text := FileAccess.get_file_as_string(backup_path)
	var validation := validate_json_text(backup_text)
	if not bool(validation.get("ok", false)):
		return {"ok": false, "error": "备份文件已损坏：%s" % str(validation.get("error", "无法解析"))}
	var rescue_path := ""
	if FileAccess.file_exists(source_path):
		var rescue := create_backup_snapshot(source_path, FileAccess.get_file_as_string(source_path))
		if not bool(rescue.get("ok", false)):
			return {"ok": false, "error": "恢复前无法备份当前版本：%s" % str(rescue.get("error", "未知错误"))}
		rescue_path = str(rescue.get("backup_path", ""))
	var error := _write_verified_json_text(source_path, backup_text)
	return {"ok": error.is_empty(), "error": error, "path": source_path, "restored_from": backup_path, "rescue_backup": rescue_path}


static func get_modified_time(path: String) -> int:
	if not FileAccess.file_exists(path):
		return 0
	return int(FileAccess.get_modified_time(path))


static func validate_json_text(text: String) -> Dictionary:
	var parsed = JSON.parse_string(text)
	if parsed == null:
		return {
			"ok": false,
			"error": "JSON 语法错误：%s" % _json_error_line(text),
			"data": {},
		}
	if not parsed is Dictionary:
		return {"ok": false, "error": "根节点必须是 JSON 对象。", "data": {}}
	return {"ok": true, "error": "", "data": parsed}


static func get_nested_value(root: Dictionary, path: Array) -> Variant:
	var current: Variant = root
	for key in path:
		if not current is Dictionary:
			return null
		current = current.get(str(key), null)
	return current


static func set_nested_value(root: Dictionary, path: Array, value: Variant) -> void:
	if path.is_empty():
		return
	var current: Dictionary = root
	for index in range(path.size() - 1):
		var key := str(path[index])
		if not current.has(key) or not current[key] is Dictionary:
			current[key] = {}
		current = current[key]
	current[str(path[path.size() - 1])] = value


static func _json_error_line(text: String) -> String:
	var json := JSON.new()
	var error := json.parse(text)
	if error != OK:
		return Locale.pick("第 %d 行附近", "near line %d") % json.get_error_line()
	return "无法解析"


static func _write_json(path: String, value: Dictionary) -> String:
	return _write_text(path, JSON.stringify(value, "  ", false, true) + "\n")


static func _write_verified_json_text(path: String, text: String) -> String:
	var validation := validate_json_text(text)
	if not bool(validation.get("ok", false)):
		return str(validation.get("error", "JSON 无法解析"))
	var temp_path := "%s.content_studio_tmp_%d" % [path, Time.get_ticks_usec()]
	var error := _write_text(temp_path, text)
	if not error.is_empty():
		return error
	if FileAccess.get_file_as_string(temp_path) != text:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temp_path))
		return "临时文件校验失败：%s" % temp_path
	error = _write_text(path, text)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(temp_path))
	if not error.is_empty():
		return error
	if FileAccess.get_file_as_string(path) != text:
		return "写入后校验失败：%s" % path
	return ""


static func _backup_prefix(source_path: String) -> String:
	var normalized := source_path.trim_prefix("res://").trim_prefix("user://")
	normalized = normalized.replace("/", "__").replace("\\", "__").replace(":", "_")
	return normalized.get_basename() + "__"


static func _unique_backup_path(source_path: String) -> String:
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	var unique := "%d" % Time.get_ticks_usec()
	return BACKUP_DIR.path_join("%s%s__%s.json" % [_backup_prefix(source_path), stamp, unique])


static func _prune_backups(source_path: String) -> void:
	var rows := list_backups(source_path)
	for index in range(MAX_BACKUPS_PER_FILE, rows.size()):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(str(rows[index].get("path", ""))))


static func _write_text(path: String, text: String) -> String:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return "无法写入 %s（错误码 %s）" % [path, FileAccess.get_open_error()]
	file.store_string(text)
	file.close()
	return ""
