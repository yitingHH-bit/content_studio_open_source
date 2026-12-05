@tool
class_name StudioContentStore
extends RefCounted

const AUTHORING_PATH := "res://data/content/content_authoring.json"
const RUNTIME_PATH := "res://data/generated/content_runtime.json"
const ITEM_CATALOG_PATH := "res://data/items/item_catalog.json"
const SPACE_CATALOG_PATH := "res://data/world/new_world_space_catalog.json"
const VALID_PHASES := ["DAY", "DUSK", "NIGHT", "RIFT"]
const VALID_TRIGGER_MODES := ["MANUAL", "SPACE_ENTERED", "ENTER_MARKER", "WORLD_STATE_CHANGED", "REGION_RANDOM"]
const RegionEvents := preload("res://addons/content_studio/studio_region_events.gd")
const VALID_ACTIONS := [
	"SET_FLAG", "CLEAR_FLAG", "GIVE_ITEM", "REMOVE_ITEM", "ADVANCE_TIME",
	"CHANGE_SURVIVAL", "SHOW_MESSAGE", "REQUEST", "COMPLETE_CHAIN"
]
const WorldIndex := preload("res://addons/content_studio/studio_world_index.gd")
const Consistency := preload("res://addons/content_studio/studio_consistency.gd")
const EntityBinding := preload("res://addons/content_studio/studio_entity_binding.gd")
const JsonStore := preload("res://addons/content_studio/studio_json_store.gd")
const Workspace := preload("res://addons/content_studio/studio_workspace.gd")
const Locale := preload("res://addons/content_studio/studio_locale.gd")


static func load_authoring() -> Dictionary:
	var value := load_json(AUTHORING_PATH)
	return value if not value.is_empty() else empty_authoring()


static func load_item_catalog() -> Dictionary:
	var value := load_json(ITEM_CATALOG_PATH)
	return value if not value.is_empty() else {
		"schema": "godot_content_studio_item_catalog",
		"schema_version": 1,
		"items": [],
	}


static func empty_authoring() -> Dictionary:
	return {
		"schema": "godot_content_studio_content_authoring",
		"schema_version": 1,
		"content_version": 1,
		"chapter_groups": [],
		"regions": [],
		"characters": [],
		"books": [],
		"story_chains": [],
	}


static func load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


static func save_authoring(content: Dictionary, create_backup := true) -> Dictionary:
	var saved_content := content.duplicate(true)
	saved_content["content_version"] = maxi(1, int(saved_content.get("content_version", 0)) + 1)
	var result := JsonStore.save_json(AUTHORING_PATH, saved_content, create_backup)
	if bool(result.get("ok", false)):
		content["content_version"] = saved_content["content_version"]
	return result


static func save_item_catalog(catalog: Dictionary, create_backup := true) -> Dictionary:
	return JsonStore.save_json(ITEM_CATALOG_PATH, catalog, create_backup)


static func sync_runtime(content: Dictionary) -> Dictionary:
	var issues := validate(content)
	for issue in issues:
		if str(issue.get("severity", "")) == "ERROR":
			return {"ok": false, "error": "存在阻止同步的错误。", "issues": issues}
	var runtime := build_runtime(content)
	var result := JsonStore.save_json(RUNTIME_PATH, runtime, true)
	result["issues"] = issues
	result["runtime"] = runtime
	return result


static func build_runtime(content: Dictionary) -> Dictionary:
	var item_definitions: Array = []
	var books_by_id: Dictionary = {}
	for raw_book in content.get("books", []):
		if not raw_book is Dictionary:
			continue
		var book: Dictionary = raw_book
		var item := _book_to_item(book)
		var book_id := str(item.get("item_id", ""))
		if book_id.is_empty():
			continue
		item_definitions.append(item)
		books_by_id[book_id] = item.duplicate(true)
	var chains_by_id: Dictionary = {}
	var events_by_id: Dictionary = {}
	for raw_chain in content.get("story_chains", []):
		if not raw_chain is Dictionary:
			continue
		var chain: Dictionary = raw_chain.duplicate(true)
		var chain_id := str(chain.get("chain_id", ""))
		var event_ids: Array[String] = []
		for raw_event in chain.get("events", []):
			if not raw_event is Dictionary:
				continue
			var event: Dictionary = raw_event.duplicate(true)
			var event_id := str(event.get("event_id", ""))
			if event_id.is_empty():
				continue
			event["chain_id"] = chain_id
			event_ids.append(event_id)
			events_by_id[event_id] = event
		chain.erase("events")
		chain["event_ids"] = event_ids
		chains_by_id[chain_id] = chain
	return {
		"schema": "godot_content_studio_content_runtime",
		"schema_version": 1,
		"content_version": int(content.get("content_version", 1)),
		"generated_at": Time.get_datetime_string_from_system(),
		"chapter_groups": content.get("chapter_groups", []).duplicate(true),
		"regions": _runtime_regions(content),
		"characters": _runtime_characters(content),
		"books": books_by_id,
		"item_definitions": item_definitions,
		"story_chains": chains_by_id,
		"events": events_by_id,
	}


static func validate(content: Dictionary, item_catalog_override: Dictionary = {}) -> Array[Dictionary]:
	var issues: Array[Dictionary] = []
	var item_catalog := item_catalog_override if not item_catalog_override.is_empty() else load_json(ITEM_CATALOG_PATH)
	var known_items: Dictionary = {}
	for raw_item in item_catalog.get("items", []):
		if raw_item is Dictionary:
			known_items[str(raw_item.get("item_id", ""))] = true
	var known_spaces: Dictionary = load_json(SPACE_CATALOG_PATH).get("spaces", {})
	var known_regions: Dictionary = {}
	for space_id in known_spaces:
		var region_id := str(known_spaces[space_id].get("region", ""))
		if not region_id.is_empty():
			known_regions[region_id] = true
	_validate_regions(issues, content, known_regions)
	_validate_characters(issues, content, known_regions, known_spaces)
	_validate_item_catalog(issues, item_catalog, known_regions, known_spaces)
	var book_ids: Dictionary = {}
	for index in range(content.get("books", []).size()):
		var book = content.get("books", [])[index]
		var path := "books[%d]" % index
		if not book is Dictionary:
			_add_issue(issues, "ERROR", path, "书籍数据不是对象。")
			continue
		var book_id := str(book.get("book_id", ""))
		_validate_id(issues, book_id, path + ".book_id")
		if book_ids.has(book_id):
			_add_issue(issues, "ERROR", path, "书籍 ID 重复：%s" % book_id)
		book_ids[book_id] = true
		known_items[book_id] = true
		if _localized_text(book.get("title", {}), "zh").is_empty():
			_add_issue(issues, "ERROR", path + ".title.zh", "中文书名不能为空。")
		var pages: Dictionary = book.get("pages", {})
		if not pages.get("zh", []) is Array or pages.get("zh", []).is_empty():
			_add_issue(issues, "ERROR", path + ".pages.zh", "至少需要一页中文正文。")
		var region_id := str(book.get("region_id", ""))
		if not region_id.is_empty() and not known_regions.has(region_id):
			_add_issue(issues, "ERROR", path + ".region_id", "区域 ID 不存在：%s" % region_id)
		for space_id in book.get("placement", {}).get("space_ids", []):
			if not known_spaces.has(str(space_id)):
				_add_issue(issues, "ERROR", path + ".placement.space_ids", "地点 ID 不存在：%s" % str(space_id))
			elif not region_id.is_empty() and str(known_spaces[str(space_id)].get("region", "")) != region_id:
				_add_issue(issues, "WARNING", path + ".placement.space_ids", "地点 %s 不属于区域 %s（书籍仍可在该地点出现）。" % [str(space_id), region_id])
		var icon_path := str(book.get("icon", {}).get("path", ""))
		if not icon_path.is_empty() and not Workspace.file_exists(icon_path):
			_add_issue(issues, "WARNING", path + ".icon.path", "图标资源不存在：%s" % icon_path)
	var chain_ids: Dictionary = {}
	var event_ids: Dictionary = {}
	var all_events: Array[Dictionary] = []
	for chain_index in range(content.get("story_chains", []).size()):
		var chain = content.get("story_chains", [])[chain_index]
		var chain_path := "story_chains[%d]" % chain_index
		if not chain is Dictionary:
			_add_issue(issues, "ERROR", chain_path, "剧情链数据不是对象。")
			continue
		var chain_id := str(chain.get("chain_id", ""))
		_validate_id(issues, chain_id, chain_path + ".chain_id")
		if chain_ids.has(chain_id):
			_add_issue(issues, "ERROR", chain_path, "剧情链 ID 重复：%s" % chain_id)
		chain_ids[chain_id] = true
		for event_index in range(chain.get("events", []).size()):
			var event = chain.get("events", [])[event_index]
			var event_path := "%s.events[%d]" % [chain_path, event_index]
			if not event is Dictionary:
				_add_issue(issues, "ERROR", event_path, "事件数据不是对象。")
				continue
			var event_id := str(event.get("event_id", ""))
			_validate_id(issues, event_id, event_path + ".event_id")
			if event_ids.has(event_id):
				_add_issue(issues, "ERROR", event_path, "事件 ID 重复：%s" % event_id)
			event_ids[event_id] = true
			all_events.append({"event": event, "path": event_path})
	for wrapper in all_events:
		_validate_event(issues, wrapper.event, wrapper.path, known_items, known_spaces, event_ids, chain_ids)
	for issue in Consistency.validate(content, item_catalog):
		issues.append(issue)
	return issues


static func _validate_item_catalog(issues: Array[Dictionary], item_catalog: Dictionary, known_regions: Dictionary, known_spaces: Dictionary) -> void:
	var item_ids: Dictionary = {}
	for index in range(item_catalog.get("items", []).size()):
		var raw_item = item_catalog.get("items", [])[index]
		var path := "item_catalog.items[%d]" % index
		if not raw_item is Dictionary:
			_add_issue(issues, "ERROR", path, "物件数据不是对象。")
			continue
		var item: Dictionary = raw_item
		var item_id := str(item.get("item_id", ""))
		_validate_id(issues, item_id, path + ".item_id")
		if item_ids.has(item_id):
			_add_issue(issues, "ERROR", path, "物件 ID 重复：%s" % item_id)
		item_ids[item_id] = true
		if str(item.get("display_name", "")).strip_edges().is_empty():
			_add_issue(issues, "ERROR", path + ".display_name", "物件中文名称不能为空。")
		if str(item.get("description", "")).strip_edges().is_empty():
			_add_issue(issues, "WARNING", path + ".description", "物件尚未填写拾取与背包说明。")
		var region_id := str(item.get("region_id", ""))
		if not region_id.is_empty() and not known_regions.has(region_id):
			_add_issue(issues, "ERROR", path + ".region_id", "来源区域 ID 不存在：%s" % region_id)
		for space_id in item.get("placement", {}).get("space_ids", []):
			if not known_spaces.has(str(space_id)):
				_add_issue(issues, "ERROR", path + ".placement.space_ids", "出生地点 ID 不存在：%s" % str(space_id))
			elif not region_id.is_empty() and str(known_spaces[str(space_id)].get("region", "")) != region_id:
				_add_issue(issues, "WARNING", path + ".placement.space_ids", "地点 %s 不属于来源区域 %s（物件仍可在该地点出生）。" % [str(space_id), region_id])
		var icon_path := str(item.get("icon", {}).get("path", ""))
		if not icon_path.is_empty() and not Workspace.file_exists(icon_path):
			_add_issue(issues, "WARNING", path + ".icon.path", "图标资源不存在：%s" % icon_path)


static func _validate_event(issues: Array[Dictionary], event: Dictionary, path: String, known_items: Dictionary, known_spaces: Dictionary, event_ids: Dictionary, chain_ids: Dictionary) -> void:
	var trigger: Dictionary = event.get("trigger", {})
	var mode := str(trigger.get("mode", "MANUAL"))
	if mode not in VALID_TRIGGER_MODES:
		_add_issue(issues, "ERROR", path + ".trigger.mode", "未知触发方式：%s" % mode)
	var space_id := str(trigger.get("space_id", ""))
	if not space_id.is_empty() and not known_spaces.has(space_id):
		_add_issue(issues, "ERROR", path + ".trigger.space_id", "场景区域 ID 不存在：%s" % space_id)
	if mode == "ENTER_MARKER" and str(trigger.get("marker_id", "")).is_empty():
		_add_issue(issues, "ERROR", path + ".trigger.marker_id", "进入挂点触发必须填写挂点 ID。")
	if mode == "REGION_RANDOM":
		var region_id := str(trigger.get("region_id", ""))
		if region_id.is_empty():
			_add_issue(issues, "ERROR", path + ".trigger.region_id", "区域随机事件必须填写区域 ID。")
		var chance := float(trigger.get("chance", 0.0))
		if chance <= 0.0 or chance > 1.0:
			_add_issue(issues, "ERROR", path + ".trigger.chance", "随机概率 chance 必须在 0—1 之间（后台用百分比填写）。")
	for phase in trigger.get("phases", []):
		if str(phase) not in VALID_PHASES:
			_add_issue(issues, "ERROR", path + ".trigger.phases", "未知世界阶段：%s" % phase)
	var start_minute := int(trigger.get("time_start", 0))
	var end_minute := int(trigger.get("time_end", 1439))
	if start_minute < 0 or start_minute > 1439 or end_minute < 0 or end_minute > 1439:
		_add_issue(issues, "ERROR", path + ".trigger.time", "时间必须位于 0—1439 分钟。")
	for requirement in trigger.get("requires_items", []):
		var item_id := str((requirement as Dictionary).get("item_id", "")) if requirement is Dictionary else ""
		if not known_items.has(item_id):
			_add_issue(issues, "ERROR", path + ".trigger.requires_items", "前置物品不存在：%s" % item_id)
	var next_event_id := str(event.get("next_event_id", ""))
	if not next_event_id.is_empty() and not event_ids.has(next_event_id):
		_add_issue(issues, "ERROR", path + ".next_event_id", "后续事件不存在：%s" % next_event_id)
	for action in event.get("actions", []):
		_validate_action(issues, action, path + ".actions", known_items, chain_ids)
	var presentation: Dictionary = event.get("presentation", {})
	for choice in presentation.get("choices", []):
		if not choice is Dictionary:
			_add_issue(issues, "ERROR", path + ".presentation.choices", "选项必须是对象。")
			continue
		for action in choice.get("actions", []):
			_validate_action(issues, action, path + ".presentation.choices.actions", known_items, chain_ids)


static func _validate_action(issues: Array[Dictionary], action, path: String, known_items: Dictionary, chain_ids: Dictionary) -> void:
	if not action is Dictionary:
		_add_issue(issues, "ERROR", path, "结果动作必须是对象。")
		return
	var action_type := str(action.get("type", ""))
	if action_type not in VALID_ACTIONS:
		_add_issue(issues, "ERROR", path, "未知结果动作：%s" % action_type)
	if action_type in ["GIVE_ITEM", "REMOVE_ITEM"] and not known_items.has(str(action.get("item_id", ""))):
		_add_issue(issues, "ERROR", path, "结果动作引用了不存在的物品：%s" % str(action.get("item_id", "")))
	if action_type == "COMPLETE_CHAIN" and not chain_ids.has(str(action.get("chain_id", ""))):
		_add_issue(issues, "ERROR", path, "结果动作引用了不存在的剧情链：%s" % str(action.get("chain_id", "")))


static func _book_to_item(book: Dictionary) -> Dictionary:
	var title: Dictionary = book.get("title", {})
	var description: Dictionary = book.get("description", {})
	var pages: Dictionary = book.get("pages", {})
	var item: Dictionary = book.get("item", {})
	var tags: Array = (item.get("tags", ["BOOK", "READABLE"]) as Array).duplicate()
	if "BOOK" not in tags:
		tags.append("BOOK")
	if "READABLE" not in tags:
		tags.append("READABLE")
	return {
		"item_id": str(book.get("book_id", "")),
		"display_name": _localized_text(title, "zh"),
		"display_name_en": _localized_text(title, "en"),
		"item_type": "BOOK",
		"size_x": maxi(1, int(item.get("size_x", 1))),
		"size_y": maxi(1, int(item.get("size_y", 2))),
		"stack_max": maxi(1, int(item.get("stack_max", 1))),
		"load": maxf(0.0, float(item.get("load", 0.4))),
		"base_value": maxi(0, int(item.get("base_value", 0))),
		"rarity": str(item.get("rarity", "COMMON")),
		"tags": tags,
		"hazard": maxi(0, int(item.get("hazard", 0))),
		"description": _localized_text(description, "zh"),
		"description_en": _localized_text(description, "en"),
		"reading": {"title": title.duplicate(true), "pages": pages.duplicate(true)},
		"icon": book.get("icon", {}).duplicate(true),
		"region_id": str(book.get("region_id", "")),
		"placement": book.get("placement", {}).duplicate(true),
		"content_source": "CONTENT_STUDIO",
	}


static func _localized_text(value, locale: String) -> String:
	if value is Dictionary:
		return str(value.get(locale, value.get("zh", value.get("en", ""))))
	return str(value)


static func _validate_id(issues: Array[Dictionary], value: String, path: String) -> void:
	if value.is_empty():
		_add_issue(issues, "ERROR", path, "ID 不能为空。")
		return
	var regex := RegEx.new()
	regex.compile("^[A-Za-z][A-Za-z0-9_.:-]*$")
	if regex.search(value) == null:
		_add_issue(issues, "ERROR", path, "ID 只能使用英文字母、数字、下划线、点、冒号和短横线，并以字母开头。")


static func _validate_region_id(issues: Array[Dictionary], value: String, path: String) -> void:
	if value.is_empty():
		_add_issue(issues, "ERROR", path, "区域 ID 不能为空。")
		return
	var regex := RegEx.new()
	regex.compile("^[A-Za-z0-9][A-Za-z0-9_.:-]*$")
	if regex.search(value) == null:
		_add_issue(issues, "ERROR", path, "区域 ID 格式无效：%s" % value)


static func _add_issue(issues: Array[Dictionary], severity: String, path: String, message: String) -> void:
	issues.append({"severity": severity, "path": path, "message": message})


static func _write_json(path: String, value: Dictionary) -> String:
	return _write_text(path, JSON.stringify(value, "  ", false, true) + "\n")


static func _write_text(path: String, text: String) -> String:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return "无法写入 %s（错误码 %s）" % [path, FileAccess.get_open_error()]
	file.store_string(text)
	file.close()
	return ""


static func get_authoring_modified_time() -> int:
	if not FileAccess.file_exists(AUTHORING_PATH):
		return 0
	return int(FileAccess.get_modified_time(AUTHORING_PATH))


static func get_item_catalog_modified_time() -> int:
	if not FileAccess.file_exists(ITEM_CATALOG_PATH):
		return 0
	return int(FileAccess.get_modified_time(ITEM_CATALOG_PATH))


static func build_reference_index(content: Dictionary, item_catalog_override: Dictionary = {}, include_scene_scan := true) -> Dictionary:
	var spaces_catalog: Dictionary = load_json(SPACE_CATALOG_PATH).get("spaces", {})
	var spaces: Array[Dictionary] = []
	var regions: Dictionary = {}
	for space_id in spaces_catalog:
		var entry: Dictionary = spaces_catalog[space_id]
		var region := str(entry.get("region", ""))
		if not region.is_empty():
			regions[region] = true
		spaces.append({
			"space_id": str(space_id),
			"title": str(entry.get("title", space_id)),
			"region": region,
			"kind": str(entry.get("kind", "")),
			"scene": str(entry.get("scene", "")),
		})
	spaces.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.space_id) < str(b.space_id))
	var region_list: Array[String] = []
	for region in regions:
		region_list.append(String(region))
	region_list.sort()
	var items: Array[Dictionary] = []
	var item_catalog := item_catalog_override if not item_catalog_override.is_empty() else load_json(ITEM_CATALOG_PATH)
	for raw_item in item_catalog.get("items", []):
		if raw_item is Dictionary:
			items.append({
				"item_id": str(raw_item.get("item_id", "")),
				"name": str(raw_item.get("display_name", raw_item.get("item_id", ""))),
			})
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.item_id) < str(b.item_id))
	var books: Array[Dictionary] = []
	for raw_book in content.get("books", []):
		if raw_book is Dictionary:
			books.append({
				"book_id": str(raw_book.get("book_id", "")),
				"title": _localized_text(raw_book.get("title", {}), "zh"),
			})
	var chains: Array[Dictionary] = []
	var events: Array[Dictionary] = []
	for raw_chain in content.get("story_chains", []):
		if not raw_chain is Dictionary:
			continue
		var chain: Dictionary = raw_chain
		var chain_id := str(chain.get("chain_id", ""))
		chains.append({
			"chain_id": chain_id,
			"title": _localized_text(chain.get("title", {}), "zh"),
			"region": str(chain.get("region", "")),
			"event_count": chain.get("events", []).size(),
		})
		for raw_event in chain.get("events", []):
			if not raw_event is Dictionary:
				continue
			var event: Dictionary = raw_event
			var trigger: Dictionary = event.get("trigger", {})
			events.append({
				"event_id": str(event.get("event_id", "")),
				"title": _localized_text(event.get("title", {}), "zh"),
				"chain_id": chain_id,
				"space_id": str(trigger.get("space_id", "")),
				"marker_id": str(trigger.get("marker_id", "")),
				"mode": str(trigger.get("mode", "MANUAL")),
				"enabled": bool(event.get("enabled", true)),
			})
	events.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.event_id) < str(b.event_id))
	var markers: Dictionary = {}
	for marker in scan_scene_markers() if include_scene_scan else []:
		var marker_id := str(marker.get("marker_id", ""))
		if marker_id.is_empty():
			continue
		markers[marker_id] = marker
	for event_entry in events:
		var marker_id := str(event_entry.get("marker_id", ""))
		if marker_id.is_empty():
			continue
		if not markers.has(marker_id):
			markers[marker_id] = {
				"marker_id": marker_id,
				"space_id": str(event_entry.get("space_id", "")),
				"scene": "(仅后台事件引用)",
				"source": "authoring",
			}
	var marker_list: Array[Dictionary] = []
	for marker_id in markers:
		marker_list.append(markers[marker_id])
	marker_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.marker_id) < str(b.marker_id))
	return {
		"spaces": spaces,
		"regions": region_list,
		"region_rows": _build_region_rows(content),
		"items": items,
		"books": books,
		"chains": chains,
		"events": events,
		"markers": marker_list,
		"known_flags": Consistency.collect_known_flags(content),
		"combat_targets": _combat_target_list(),
	}


static func scan_scene_markers(root_path := "") -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	# Only formal space scenes can own runtime markers. Recursively scanning the
	# whole new_world directory also parsed generated layers and reference maps.
	if root_path.is_empty():
		var spaces: Dictionary = load_json(SPACE_CATALOG_PATH).get("spaces", {})
		var seen: Dictionary = {}
		for space_id in spaces:
			var entry = spaces[space_id]
			if not entry is Dictionary:
				continue
			var scene_path := str((entry as Dictionary).get("scene", ""))
			if scene_path.is_empty() or seen.has(scene_path):
				continue
			seen[scene_path] = true
			_extract_markers_from_scene(scene_path, results)
	else:
		_scan_markers_recursive(root_path, results)
	return results


static func _scan_markers_recursive(path: String, results: Array[Dictionary]) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry_name := dir.get_next()
	while entry_name != "":
		if not entry_name.begins_with("."):
			var full_path := path.path_join(entry_name)
			if dir.current_is_dir():
				_scan_markers_recursive(full_path, results)
			elif entry_name.ends_with(".tscn"):
				_extract_markers_from_scene(full_path, results)
		entry_name = dir.get_next()
	dir.list_dir_end()


static func _extract_markers_from_scene(scene_path: String, results: Array[Dictionary]) -> void:
	if not Workspace.file_exists(scene_path):
		return
	var text := Workspace.read_text(scene_path)
	var space_id := ""
	var space_regex := RegEx.new()
	space_regex.compile("space_id\\s*=\\s*\"([^\"]+)\"")
	var space_match := space_regex.search(text)
	if space_match != null:
		space_id = space_match.get_string(1)
	var marker_regex := RegEx.new()
	marker_regex.compile("marker_id\\s*=\\s*\"([^\"]+)\"")
	for marker_match in marker_regex.search_all(text):
		var marker_id := marker_match.get_string(1)
		if marker_id.is_empty():
			continue
		results.append({
			"marker_id": marker_id,
			"space_id": space_id,
			"scene": scene_path,
			"source": "scene",
		})


static func find_book_id_owner(content: Dictionary, book_id: String, except_index: int) -> String:
	if book_id.is_empty():
		return ""
	var books: Array = content.get("books", [])
	for index in range(books.size()):
		if index == except_index:
			continue
		if books[index] is Dictionary and str(books[index].get("book_id", "")) == book_id:
			return Locale.pick("与第 %d 本书重复", "Duplicates book #%d") % (index + 1)
	return ""


static func find_chain_id_owner(content: Dictionary, chain_id: String, except_index: int) -> String:
	if chain_id.is_empty():
		return ""
	var chains: Array = content.get("story_chains", [])
	for index in range(chains.size()):
		if index == except_index:
			continue
		if chains[index] is Dictionary and str(chains[index].get("chain_id", "")) == chain_id:
			return Locale.pick("与第 %d 条剧情链重复", "Duplicates story chain #%d") % (index + 1)
	return ""


static func find_event_id_owner(content: Dictionary, event_id: String, except_chain: int, except_event: int) -> String:
	if event_id.is_empty():
		return ""
	var chains: Array = content.get("story_chains", [])
	for chain_index in range(chains.size()):
		if not chains[chain_index] is Dictionary:
			continue
		var chain: Dictionary = chains[chain_index]
		for event_index in range(chain.get("events", []).size()):
			if chain_index == except_chain and event_index == except_event:
				continue
			var event = chain.get("events", [])[event_index]
			if event is Dictionary and str(event.get("event_id", "")) == event_id:
				return Locale.pick("与剧情链「%s」中的事件重复", "Duplicates an event in story chain \"%s\"") % str(chain.get("chain_id", ""))
	return ""


static func unique_entry_id(prefix: String, existing_ids: Dictionary) -> String:
	var index := 1
	var candidate := "%s%03d" % [prefix, index]
	while existing_ids.has(candidate):
		index += 1
		candidate = "%s%03d" % [prefix, index]
	return candidate


static func find_character_entry_owner(content: Dictionary, entry_id: String, except_index: int) -> String:
	if entry_id.is_empty():
		return ""
	var entries: Array = content.get("characters", [])
	for index in range(entries.size()):
		if index == except_index:
			continue
		if entries[index] is Dictionary and str(entries[index].get("entry_id", "")) == entry_id:
			return Locale.pick("与第 %d 个角色条目重复", "Duplicates character record #%d") % (index + 1)
	return ""


static func find_character_entity_owner(content: Dictionary, entity_id: String, except_index: int) -> String:
	if entity_id.is_empty():
		return ""
	var entries: Array = content.get("characters", [])
	for index in range(entries.size()):
		if index == except_index:
			continue
		if entries[index] is Dictionary and str(entries[index].get("entity_id", "")) == entity_id:
			return Locale.pick("与第 %d 个角色条目的 entity_id 重复", "Same entity_id as character record #%d") % (index + 1)
	return ""


static func _validate_regions(issues: Array[Dictionary], content: Dictionary, known_regions: Dictionary) -> void:
	var region_ids: Dictionary = {}
	for index in range(content.get("regions", []).size()):
		var region = content.get("regions", [])[index]
		var path := "regions[%d]" % index
		if not region is Dictionary:
			_add_issue(issues, "ERROR", path, "区域数据不是对象。")
			continue
		var region_id := str(region.get("region_id", ""))
		_validate_region_id(issues, region_id, path + ".region_id")
		if not known_regions.has(region_id):
			_add_issue(issues, "ERROR", path + ".region_id", "区域 ID 不在场景目录中：%s" % region_id)
		if region_ids.has(region_id):
			_add_issue(issues, "ERROR", path, "区域 ID 重复：%s" % region_id)
		region_ids[region_id] = true


static func _validate_characters(issues: Array[Dictionary], content: Dictionary, known_regions: Dictionary, known_spaces: Dictionary) -> void:
	var entry_ids: Dictionary = {}
	var entity_ids: Dictionary = {}
	for index in range(content.get("characters", []).size()):
		var entry = content.get("characters", [])[index]
		var path := "characters[%d]" % index
		if not entry is Dictionary:
			_add_issue(issues, "ERROR", path, "角色数据不是对象。")
			continue
		var entry_id := str(entry.get("entry_id", ""))
		_validate_id(issues, entry_id, path + ".entry_id")
		if entry_ids.has(entry_id):
			_add_issue(issues, "ERROR", path, "角色条目 ID 重复：%s" % entry_id)
		entry_ids[entry_id] = true
		var entity_id := str(entry.get("entity_id", ""))
		if entity_id.is_empty():
			_add_issue(issues, "ERROR", path + ".entity_id", "entity_id 不能为空。")
		elif entity_ids.has(entity_id):
			_add_issue(issues, "ERROR", path, "entity_id 重复：%s" % entity_id)
		else:
			entity_ids[entity_id] = true
		var region_id := str(entry.get("region_id", ""))
		if region_id.is_empty() or not known_regions.has(region_id):
			_add_issue(issues, "ERROR", path + ".region_id", "区域 ID 不存在：%s" % region_id)
		var space_id := str(entry.get("space_id", ""))
		if not space_id.is_empty() and not known_spaces.has(space_id):
			_add_issue(issues, "ERROR", path + ".space_id", "地点 ID 不存在：%s" % space_id)
		elif not space_id.is_empty() and str(known_spaces[space_id].get("region", "")) != region_id:
			_add_issue(issues, "ERROR", path + ".space_id", "地点 %s 不属于区域 %s。" % [space_id, region_id])
		var role := str(entry.get("role", "NPC"))
		if role not in ["NPC", "ELITE", "BOSS", "MONSTER"]:
			_add_issue(issues, "ERROR", path + ".role", "未知角色类型：%s" % role)
		var portrait_path := str(entry.get("visual", {}).get("portrait_path", ""))
		if not portrait_path.is_empty() and not portrait_path.begins_with("res://"):
			_add_issue(issues, "ERROR", path + ".visual.portrait_path", "预览图路径必须以 res:// 开头。")


static func _runtime_regions(content: Dictionary) -> Dictionary:
	var result := {}
	for raw_region in content.get("regions", []):
		if raw_region is Dictionary:
			var region_id := str(raw_region.get("region_id", ""))
			if not region_id.is_empty():
				result[region_id] = raw_region.duplicate(true)
	return result


static func _runtime_characters(content: Dictionary) -> Dictionary:
	var index := WorldIndex.build(content)
	var result := {}
	for raw_entry in content.get("characters", []):
		if not raw_entry is Dictionary:
			continue
		var entry: Dictionary = raw_entry.duplicate(true)
		var entry_id := str(entry.get("entry_id", ""))
		if entry_id.is_empty():
			continue
		var status := EntityBinding.resolve_status(entry, index.get("scene_anchors", []))
		entry["binding_status"] = str(status.get("state", ""))
		if str(entry.get("visual", {}).get("portrait_path", "")).is_empty():
			var visual: Dictionary = entry.get("visual", {})
			visual["portrait_path"] = str(status.get("portrait_path", ""))
			entry["visual"] = visual
		result[entry_id] = entry
	return result


static func _build_region_rows(content: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for region in WorldIndex.build(content).get("regions", []):
		if region is Dictionary:
			rows.append(region)
	return rows


static func _combat_target_list() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for raw_actor in load_json("res://data/rules/character_rules.json").get("actors", []):
		if not raw_actor is Dictionary:
			continue
		var actor: Dictionary = raw_actor
		var classes: Array = actor.get("role_classes", [])
		if "ENCOUNTER_ACTOR" in classes or str(actor.get("actor_id", "")).begins_with("entity_"):
			rows.append({
				"id": str(actor.get("actor_id", "")),
				"name": str(actor.get("display_name", actor.get("actor_id", ""))),
			})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))
	return rows
