@tool
class_name StudioStudioTuneProfiles
extends RefCounted

const NUMERICAL_PATH := "res://data/demo/numerical_config.json"
const ACTION_COST_PATH := "res://data/rules/action_cost_rules.json"
const EXPLORATION_PATH := "res://data/rules/exploration_world_rules.json"


static func groups() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry in JsonStore.load_json("res://data/studio/tuning_profiles.json").get("groups", []):
		if entry is Dictionary:
			result.append(entry)
	return result


static func watched_files() -> Array[String]:
	var result: Array[String] = []
	for group in groups():
		var path := str(group.get("file", ""))
		if not path.is_empty() and not path in result:
			result.append(path)
	return result


static func validate(data_by_file: Dictionary) -> Array[Dictionary]:
	var issues: Array[Dictionary] = []
	for group in groups():
		var file_path := str(group.get("file", ""))
		var root: Dictionary = data_by_file.get(file_path, {})
		for field in group.get("fields", []):
			if not field is Dictionary:
				continue
			var path: Array = field.get("path", [])
			var label := str(field.get("label", ""))
			var value = JsonStore.get_nested_value(root, path)
			if value == null:
				issues.append({
					"severity": "WARNING",
					"path": "%s :: %s" % [file_path, label],
					"message": "数值字段不存在：%s" % label,
				})
				continue
			if not (value is int or value is float):
				issues.append({
					"severity": "ERROR",
					"path": file_path,
					"message": "%s 必须是数字。" % label,
				})
				continue
			var min_v := float(field.get("min", -INF))
			var max_v := float(field.get("max", INF))
			if float(value) < min_v or float(value) > max_v:
				issues.append({
					"severity": "ERROR",
					"path": file_path,
					"message": "%s 超出范围 %s—%s。" % [label, str(min_v), str(max_v)],
				})
	return issues


static func _field(path: Array, label: String, min_v: float, max_v: float, step: float = 1.0) -> Dictionary:
	return {"path": path, "label": label, "min": min_v, "max": max_v, "step": step}


const JsonStore := preload("res://addons/content_studio/studio_json_store.gd")
