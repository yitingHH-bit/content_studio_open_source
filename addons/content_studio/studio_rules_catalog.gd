@tool
class_name StudioStudioRulesCatalog
extends RefCounted

const MANIFEST_PATH := "res://data/rules/rules_manifest.json"
const PROPOSAL_PREFIX := "res://data/rules/proposals/"


static func list_entries() -> Array[Dictionary]:
	var manifest := JsonStore.load_json(MANIFEST_PATH)
	var entries: Array[Dictionary] = []
	for raw_entry in manifest.get("files", []):
		if not raw_entry is Dictionary:
			continue
		var entry: Dictionary = raw_entry
		var path := str(entry.get("path", ""))
		if path.is_empty() or path.begins_with(PROPOSAL_PREFIX):
			continue
		entries.append({
			"path": path,
			"domain": str(entry.get("domain", "")),
			"status": str(entry.get("overall_status", "UNKNOWN")),
			"editable": _is_editable(str(entry.get("overall_status", ""))),
		})
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.path) < str(b.path))
	return entries


static func entry_for_path(path: String) -> Dictionary:
	for entry in list_entries():
		if str(entry.get("path", "")) == path:
			return entry
	return {}


static func validate_rule_text(path: String, text: String) -> Array[Dictionary]:
	var issues: Array[Dictionary] = []
	var parsed := JsonStore.validate_json_text(text)
	if not bool(parsed.get("ok", false)):
		issues.append({"severity": "ERROR", "path": path, "message": str(parsed.get("error", "JSON 无效"))})
		return issues
	var data: Dictionary = parsed.get("data", {})
	if data.has("schema") and str(data.get("schema", "")).is_empty():
		issues.append({"severity": "WARNING", "path": path, "message": "缺少 schema 字段。"})
	var entry := entry_for_path(path)
	var status := str(entry.get("status", ""))
	if status == "LOCKED" or status == "LOCKED_BASELINE":
		issues.append({
			"severity": "WARNING",
			"path": path,
			"message": "该规则状态为 %s；修改前请确认设计已解锁。" % status,
		})
	return issues


static func _is_editable(status: String) -> bool:
	return status not in ["LOCKED", "CANON_SCRIPT_ID_AUTHORITY", "CANON_STORY_REGISTRY_NORMALIZED"]


const JsonStore := preload("res://addons/content_studio/studio_json_store.gd")
