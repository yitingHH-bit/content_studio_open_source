@tool
class_name StudioStudioConsistency
extends RefCounted

const WorldIndex := preload("res://addons/content_studio/studio_world_index.gd")
const EntityBinding := preload("res://addons/content_studio/studio_entity_binding.gd")
const Workspace := preload("res://addons/content_studio/studio_workspace.gd")


static func validate(content: Dictionary, item_catalog: Dictionary = {}) -> Array[Dictionary]:
	var issues: Array[Dictionary] = []
	var index := WorldIndex.build(content)
	var markers: Dictionary = {}
	for marker in Store.scan_scene_markers():
		if marker is Dictionary:
			var marker_id := str(marker.get("marker_id", ""))
			if not marker_id.is_empty():
				markers[marker_id] = marker
	var pickups_by_item: Dictionary = {}
	for pickup in index.get("scene_pickups", []):
		if not pickup is Dictionary:
			continue
		var item_id := str(pickup.get("item_id", ""))
		if item_id.is_empty():
			continue
		if not pickups_by_item.has(item_id):
			pickups_by_item[item_id] = []
		pickups_by_item[item_id].append(pickup)
	for raw_entry in content.get("characters", []):
		if not raw_entry is Dictionary:
			continue
		var entry: Dictionary = raw_entry
		var path := "characters.%s" % str(entry.get("entry_id", ""))
		var status := EntityBinding.resolve_status(entry, index.get("scene_anchors", []))
		match str(status.get("state", "")):
			"AUTHORING_ONLY", "BOUND_NO_SCENE_ANCHOR":
				issues.append({
					"severity": "WARNING",
					"path": path,
					"message": "%s：%s（entity_id=%s）" % [
						_localized(entry.get("title", {}), "zh"),
						str(status.get("label", "")),
						str(entry.get("entity_id", "")),
					],
				})
		var portrait_path := str(status.get("portrait_path", ""))
		if portrait_path.is_empty():
			issues.append({
				"severity": "WARNING",
				"path": path + ".visual.portrait_path",
				"message": "角色尚未设置预览图；可在后台填写 portrait_path。",
			})
		elif not portrait_path.begins_with("res://") or not Workspace.file_exists(portrait_path):
			issues.append({
				"severity": "WARNING",
				"path": path + ".visual.portrait_path",
				"message": "预览图资源不存在：%s" % portrait_path,
			})
	for raw_book in content.get("books", []):
		if not raw_book is Dictionary:
			continue
		var book: Dictionary = raw_book
		var book_id := str(book.get("book_id", ""))
		var placement_spaces: Array = book.get("placement", {}).get("space_ids", [])
		if placement_spaces.is_empty():
			issues.append({
				"severity": "WARNING",
				"path": "books.%s.placement" % book_id,
				"message": "书籍未填写出现地点。",
			})
		elif not pickups_by_item.has(book_id):
			issues.append({
				"severity": "WARNING",
				"path": "books.%s.placement" % book_id,
				"message": "场景扫描未找到 item_id=%s 的地上拾取点。" % book_id,
			})
	for raw_item in item_catalog.get("items", []):
		if not raw_item is Dictionary:
			continue
		var item: Dictionary = raw_item
		var item_id := str(item.get("item_id", ""))
		var placement_spaces: Array = item.get("placement", {}).get("space_ids", [])
		if not placement_spaces.is_empty() and not pickups_by_item.has(item_id):
			issues.append({
				"severity": "WARNING",
				"path": "item_catalog.%s.placement" % item_id,
				"message": "已填写出生地点，但场景扫描未找到 item_id=%s 的 GroundLoot。" % item_id,
			})
	for raw_chain in content.get("story_chains", []):
		if not raw_chain is Dictionary:
			continue
		var chain: Dictionary = raw_chain
		var chain_region := str(chain.get("region", ""))
		for raw_event in chain.get("events", []):
			if not raw_event is Dictionary:
				continue
			var event: Dictionary = raw_event
			var event_id := str(event.get("event_id", ""))
			var trigger: Dictionary = event.get("trigger", {})
			var marker_id := str(trigger.get("marker_id", ""))
			if str(trigger.get("mode", "")) == "ENTER_MARKER" and not marker_id.is_empty() and not markers.has(marker_id):
				issues.append({
					"severity": "WARNING",
					"path": "events.%s.trigger.marker_id" % event_id,
					"message": "挂点 %s 在场景扫描中未找到；请在地图放置 ContentEventMarker 或确认 marker_id。" % marker_id,
				})
			var space_id := str(trigger.get("space_id", ""))
			if not chain_region.is_empty() and not space_id.is_empty():
				var event_region := _region_for_space(space_id, index)
				if not event_region.is_empty() and event_region != chain_region:
					issues.append({
						"severity": "WARNING",
						"path": "events.%s" % event_id,
						"message": "事件地点 %s 属于区域 %s，但剧情链区域为 %s。" % [space_id, event_region, chain_region],
					})
	WorldIndex.clear_scene_text_cache()
	return issues


static func collect_known_flags(content: Dictionary) -> Array[String]:
	var flags: Dictionary = {}
	for raw_chain in content.get("story_chains", []):
		if not raw_chain is Dictionary:
			continue
		for raw_event in raw_chain.get("events", []):
			if not raw_event is Dictionary:
				continue
			var event: Dictionary = raw_event
			var trigger: Dictionary = event.get("trigger", {})
			for flag_name in trigger.get("requires_flags", []):
				flags[str(flag_name)] = true
			for flag_name in trigger.get("requires_absent_flags", []):
				flags[str(flag_name)] = true
			_collect_action_flags(event.get("actions", []), flags)
			var presentation: Dictionary = event.get("presentation", {})
			for choice in presentation.get("choices", []):
				if choice is Dictionary:
					_collect_action_flags(choice.get("actions", []), flags)
					var choice_flag := str(choice.get("set_flag", ""))
					if not choice_flag.is_empty():
						flags[choice_flag] = true
	var result: Array[String] = []
	for flag_name in flags:
		result.append(String(flag_name))
	result.sort()
	return result


static func _collect_action_flags(actions: Array, flags: Dictionary) -> void:
	for action in actions:
		if not action is Dictionary:
			continue
		var action_type := str(action.get("type", ""))
		if action_type == "SET_FLAG":
			flags[str(action.get("flag", ""))] = true
		elif action_type == "CLEAR_FLAG":
			flags[str(action.get("flag", ""))] = true


static func _region_for_space(space_id: String, index: Dictionary) -> String:
	for region in index.get("regions", []):
		if not region is Dictionary:
			continue
		for space in region.get("spaces", []):
			if space is Dictionary and str(space.get("space_id", "")) == space_id:
				return str(region.get("region_id", ""))
	return ""


static func _localized(value, locale: String) -> String:
	if value is Dictionary:
		return str(value.get(locale, value.get("zh", value.get("en", ""))))
	return str(value)


const Store := preload("res://addons/content_studio/content_store.gd")
