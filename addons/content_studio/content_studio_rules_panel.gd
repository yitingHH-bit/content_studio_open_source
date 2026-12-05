@tool
extends HSplitContainer

signal dirtiness_changed()

const JsonStore := preload("res://addons/content_studio/studio_json_store.gd")
const Catalog := preload("res://addons/content_studio/studio_rules_catalog.gd")
const Locale := preload("res://addons/content_studio/studio_locale.gd")

var _current_path := ""
var _loaded_mtime: int = 0
var _dirty := false
var _loading := false
var _drafts: Dictionary = {}


@onready var _rules_tree: Tree = %RulesTree
@onready var _rules_search: LineEdit = %RulesSearch
@onready var _rules_editor: TextEdit = %RulesEditor
@onready var _rules_meta: RichTextLabel = %RulesMeta
@onready var _rules_hint: Label = %RulesHint


func _ready() -> void:
	_rules_tree.item_selected.connect(_on_rule_selected)
	_rules_search.text_changed.connect(func(_text: String) -> void: _refresh_rules_tree())
	_rules_editor.text_changed.connect(_on_editor_changed)
	%RulesFormatButton.pressed.connect(_format_current_rule)
	reload_all()


func is_dirty() -> bool:
	return _dirty or not _drafts.is_empty()


func reload_all() -> void:
	_loading = true
	_drafts.clear()
	_refresh_rules_tree()
	if _current_path.is_empty():
		var entries := Catalog.list_entries()
		if not entries.is_empty():
			_select_rule(str(entries[0].get("path", "")))
	else:
		_load_rule_text(_current_path)
	_dirty = false
	_loading = false
	dirtiness_changed.emit()


func commit() -> void:
	pass


func save_current() -> Dictionary:
	if _current_path.is_empty():
		return {"ok": true, "error": "", "path": ""}
	var text := _rules_editor.text
	var parsed := JsonStore.validate_json_text(text)
	if not bool(parsed.get("ok", false)):
		return {"ok": false, "error": str(parsed.get("error", "JSON 无效")), "path": _current_path}
	var result := JsonStore.save_json(_current_path, parsed.get("data", {}))
	if bool(result.get("ok", false)):
		_loaded_mtime = JsonStore.get_modified_time(_current_path)
		_drafts.erase(_current_path)
		_dirty = false
		dirtiness_changed.emit()
	return result


func save_all() -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	if _dirty and not _current_path.is_empty():
		_drafts[_current_path] = _rules_editor.text
	for path in _drafts.keys():
		var parsed := JsonStore.validate_json_text(str(_drafts[path]))
		if not bool(parsed.get("ok", false)):
			results.append({"ok": false, "error": str(parsed.get("error", "JSON 无效")), "path": str(path)})
			continue
		var result := JsonStore.save_json(str(path), parsed.get("data", {}))
		results.append(result)
		if bool(result.get("ok", false)):
			_drafts.erase(path)
	_dirty = not _drafts.is_empty()
	if not _dirty and _current_path.is_empty():
		pass
	elif _dirty and _current_path.is_empty():
		pass
	if not is_dirty():
		dirtiness_changed.emit()
	return results


func get_current_path() -> String:
	return _current_path


func get_loaded_mtime() -> int:
	return _loaded_mtime


func check_external_change() -> bool:
	if _current_path.is_empty():
		return false
	var disk_mtime := JsonStore.get_modified_time(_current_path)
	return disk_mtime > 0 and disk_mtime != _loaded_mtime


func reload_external() -> void:
	if _current_path.is_empty():
		return
	_loading = true
	_load_rule_text(_current_path)
	_loading = false


func validate() -> Array[Dictionary]:
	if _current_path.is_empty():
		return []
	return Catalog.validate_rule_text(_current_path, _rules_editor.text)


func _refresh_rules_tree() -> void:
	_rules_tree.clear()
	var root: TreeItem = _rules_tree.create_item()
	var query := _rules_search.text.strip_edges().to_lower()
	for entry in Catalog.list_entries():
		var path := str(entry.get("path", ""))
		var domain := str(entry.get("domain", ""))
		var status := str(entry.get("status", ""))
		var haystack := ("%s %s %s" % [path, domain, status]).to_lower()
		if not query.is_empty() and query not in haystack:
			continue
		var item: TreeItem = _rules_tree.create_item(root)
		var short_name := path.get_file()
		item.set_text(0, "%s  [%s]" % [short_name, status])
		item.set_tooltip_text(0, "%s\n%s" % [path, domain])
		item.set_metadata(0, path)
		if path == _current_path:
			item.select(0)


func _on_rule_selected() -> void:
	var selected: TreeItem = _rules_tree.get_selected()
	if selected == null:
		return
	var next_path := str(selected.get_metadata(0))
	if next_path == _current_path:
		return
	if _dirty and not _current_path.is_empty():
		_drafts[_current_path] = _rules_editor.text
	_select_rule(next_path)


func _select_rule(path: String) -> void:
	if path.is_empty():
		return
	_current_path = path
	_load_rule_text(path)
	_refresh_rules_tree()


func _load_rule_text(path: String) -> void:
	_loading = true
	var data := JsonStore.load_json(path)
	if _drafts.has(path):
		_rules_editor.text = str(_drafts[path])
		_dirty = true
	else:
		_rules_editor.text = JSON.stringify(data, "  ", false, true)
		_dirty = false
	_loaded_mtime = JsonStore.get_modified_time(path)
	var entry := Catalog.entry_for_path(path)
	_rules_meta.text = Locale.pick("[b]%s[/b]\n状态：%s\n领域：%s\n\n修改后点工具栏「保存源数据」或「保存并同步到游戏」写回磁盘。运行中需重新进入场景或重启游戏才会加载新规则。", "[b]%s[/b]\nStatus: %s\nDomain: %s\n\nAfter editing, click Save Sources or Save & Sync to Game. A running game must re-enter the scene or restart to load new rules.") % [
		path,
		str(entry.get("status", "UNKNOWN")),
		str(entry.get("domain", "")),
	]
	var editable := bool(entry.get("editable", true))
	_rules_hint.text = Locale.pick("可直接编辑 JSON。", "JSON can be edited directly.") if editable else Locale.pick("⚠ 该规则为高优先级锁定项；编辑前请确认设计已解锁。", "⚠ This rule is locked as high priority; confirm the design is unlocked before editing.")
	_rules_hint.modulate = Color.WHITE if editable else Color("ffb0b0")
	_loading = false


func _format_current_rule() -> void:
	var parsed := JsonStore.validate_json_text(_rules_editor.text)
	if not bool(parsed.get("ok", false)):
		_rules_hint.text = Locale.message(str(parsed.get("error", "JSON 无效")))
		_rules_hint.modulate = Color("ffb0b0")
		return
	_loading = true
	_rules_editor.text = JSON.stringify(parsed.get("data", {}), "  ", false, true)
	_loading = false
	_on_editor_changed()


func _on_editor_changed() -> void:
	if _loading:
		return
	_dirty = true
	dirtiness_changed.emit()
