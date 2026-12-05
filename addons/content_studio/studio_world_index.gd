@tool
class_name StudioStudioWorldIndex
extends RefCounted

const SPACE_CATALOG_PATH := "res://data/world/new_world_space_catalog.json"
const CHARACTER_RULES_PATH := "res://data/rules/character_rules.json"
const SCENE_ROOT := "res://scenes/world/new_world/"
const Workspace := preload("res://addons/content_studio/studio_workspace.gd")

# Scene maps can be larger than one megabyte. Keep their text in memory while the
# editor dock is alive so anchors and pickups do not read the same file twice.
static var _scene_text_cache: Dictionary = {}


static func build(content: Dictionary, item_catalog: Dictionary = {}, include_scene_scan := true) -> Dictionary:
	var spaces_catalog: Dictionary = JsonStore.load_json(SPACE_CATALOG_PATH).get("spaces", {})
	var regions: Dictionary = {}
	var spaces_by_region: Dictionary = {}
	for space_id in spaces_catalog:
		var entry: Dictionary = spaces_catalog[space_id]
		var region_id := str(entry.get("region", ""))
		if region_id.is_empty():
			continue
		if not regions.has(region_id):
			regions[region_id] = _default_region(region_id, content)
		var space_row := {
			"space_id": str(space_id),
			"title": str(entry.get("title", space_id)),
			"kind": str(entry.get("kind", "")),
			"scene": str(entry.get("scene", "")),
			"region": region_id,
			"functions": entry.get("functions", []),
			"links": entry.get("links", []),
		}
		if not spaces_by_region.has(region_id):
			spaces_by_region[region_id] = []
		spaces_by_region[region_id].append(space_row)
	for region_id in spaces_by_region:
		spaces_by_region[region_id].sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.space_id) < str(b.space_id))
	var scene_anchors: Array[Dictionary] = []
	var scene_pickups: Array[Dictionary] = []
	if include_scene_scan:
		scene_anchors = _scan_scene_anchors(spaces_catalog)
		scene_pickups = _scan_scene_pickups(spaces_catalog)
	var events_by_region := _events_by_region(content, spaces_catalog)
	var characters_by_region := _characters_by_region(content, scene_anchors)
	var archive_by_region := _archive_by_region(content, item_catalog, scene_pickups)
	for region_id in regions:
		var region: Dictionary = regions[region_id]
		region["spaces"] = spaces_by_region.get(region_id, [])
		region["events"] = events_by_region.get(region_id, [])
		region["characters"] = characters_by_region.get(region_id, [])
		region["elites"] = _filter_role(characters_by_region.get(region_id, []), "ELITE")
		region["bosses"] = _filter_role(characters_by_region.get(region_id, []), "BOSS")
		region["monsters"] = _filter_role(characters_by_region.get(region_id, []), "MONSTER")
		region["npcs"] = _filter_role(characters_by_region.get(region_id, []), "NPC")
		region["books"] = archive_by_region.get(region_id, [])
		region["archive"] = archive_by_region.get(region_id, [])
		region["scene_anchors"] = _anchors_for_region(scene_anchors, region_id)
		region["scene_pickups"] = _pickups_for_region(scene_pickups, region_id)
	var region_list: Array[Dictionary] = []
	for region_id in regions:
		region_list.append(regions[region_id])
	region_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.region_id) < str(b.region_id))
	return {
		"chapter_groups": content.get("chapter_groups", []).duplicate(true),
		"regions": region_list,
		"regions_by_id": regions,
		"scene_anchors": scene_anchors,
		"scene_pickups": scene_pickups,
		"known_actors": _known_actors(),
	}


static func clear_scene_text_cache() -> void:
	_scene_text_cache.clear()


static func region_ids() -> Array[String]:
	var ids: Array[String] = []
	var index := build({"regions": [], "characters": [], "books": [], "story_chains": []})
	for region in index.get("regions", []):
		if region is Dictionary:
			ids.append(String(region.get("region_id", "")))
	return ids


static func spaces_for_region(region_id: String) -> Array[Dictionary]:
	var spaces_catalog: Dictionary = JsonStore.load_json(SPACE_CATALOG_PATH).get("spaces", {})
	var rows: Array[Dictionary] = []
	for space_id in spaces_catalog:
		var entry: Dictionary = spaces_catalog[space_id]
		if str(entry.get("region", "")) != region_id:
			continue
		rows.append({
			"space_id": str(space_id),
			"title": str(entry.get("title", space_id)),
			"kind": str(entry.get("kind", "")),
			"scene": str(entry.get("scene", "")),
		})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.space_id) < str(b.space_id))
	return rows


static func _default_region(region_id: String, content: Dictionary) -> Dictionary:
	var authored := _authored_region(content, region_id)
	var chapter_id := str(authored.get("chapter_id", ""))
	return {
		"region_id": region_id,
		"chapter_id": chapter_id,
		"chapter_title": _chapter_title(content, chapter_id),
		"title": authored.get("title", {"zh": _region_title_guess(region_id), "en": region_id}),
		"summary": authored.get("summary", {"zh": "", "en": ""}),
		"notes": str(authored.get("notes", "")),
	}


static func _chapter_title(content: Dictionary, chapter_id: String) -> Dictionary:
	if chapter_id.is_empty():
		return {"zh": "", "en": ""}
	for raw_group in content.get("chapter_groups", []):
		if raw_group is Dictionary and str(raw_group.get("chapter_id", "")) == chapter_id:
			return raw_group.get("title", {"zh": chapter_id, "en": chapter_id})
	return {"zh": chapter_id, "en": chapter_id}


static func _authored_region(content: Dictionary, region_id: String) -> Dictionary:
	for raw_region in content.get("regions", []):
		if raw_region is Dictionary and str(raw_region.get("region_id", "")) == region_id:
			return raw_region
	return {}


static func _region_title_guess(region_id: String) -> String:
	return region_id

static func _scan_scene_anchors(spaces_catalog: Dictionary) -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	for scene_path in _catalog_scene_paths(spaces_catalog):
		_parse_scene_anchors(scene_path, spaces_catalog, results)
	return results


static func _scan_anchors_recursive(path: String, spaces_catalog: Dictionary, results: Array[Dictionary]) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry_name := dir.get_next()
	while entry_name != "":
		if not entry_name.begins_with("."):
			var full_path := path.path_join(entry_name)
			if dir.current_is_dir():
				_scan_anchors_recursive(full_path, spaces_catalog, results)
			elif entry_name.ends_with(".tscn"):
				_parse_scene_anchors(full_path, spaces_catalog, results)
		entry_name = dir.get_next()
	dir.list_dir_end()


static func _parse_scene_anchors(scene_path: String, spaces_catalog: Dictionary, results: Array[Dictionary]) -> void:
	if not Workspace.file_exists(scene_path):
		return
	var text := _scene_text(scene_path)
	var space_id := _space_id_for_scene(scene_path, spaces_catalog)
	var region_id := ""
	if not space_id.is_empty() and spaces_catalog.has(space_id):
		region_id = str(spaces_catalog[space_id].get("region", ""))
	var lines := text.split("\n")
	var node_name := ""
	var parent_path := ""
	var marker_group := ""
	var entity_id := ""
	var binding_id := ""
	var presence := "DAY"
	for line in lines:
		var trimmed := line.strip_edges()
		if trimmed.begins_with("[node "):
			if not node_name.is_empty():
				_append_anchor(results, scene_path, space_id, region_id, node_name, marker_group, entity_id, binding_id, presence)
			node_name = _extract_quoted(trimmed, "name=")
			parent_path = _extract_quoted(trimmed, "parent=")
			marker_group = _marker_group_from_parent(parent_path)
			entity_id = ""
			binding_id = ""
			presence = "DAY"
			continue
		if trimmed.begins_with("entity_id = "):
			entity_id = _extract_assignment(trimmed)
		elif trimmed.begins_with("binding_id = "):
			binding_id = _extract_assignment(trimmed)
		elif trimmed.begins_with("presence = "):
			presence = _extract_assignment(trimmed)
	if not node_name.is_empty():
		_append_anchor(results, scene_path, space_id, region_id, node_name, marker_group, entity_id, binding_id, presence)


static func _append_anchor(results: Array[Dictionary], scene_path: String, space_id: String, region_id: String, node_name: String, marker_group: String, entity_id: String, binding_id: String, presence: String) -> void:
	if marker_group.is_empty():
		return
	var role := _role_from_group(marker_group)
	if entity_id.is_empty() and binding_id.is_empty() and node_name.begins_with("Unbound_"):
		return
	results.append({
		"scene": scene_path,
		"space_id": space_id,
		"region_id": region_id,
		"node_name": node_name,
		"marker_group": marker_group,
		"role": role,
		"entity_id": entity_id,
		"binding_id": binding_id,
		"presence": presence,
		"bound": not binding_id.is_empty(),
	})


static func _scan_scene_pickups(spaces_catalog: Dictionary) -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	for scene_path in _catalog_scene_paths(spaces_catalog):
		_parse_scene_pickups(scene_path, spaces_catalog, results)
	return results


static func _scan_pickups_recursive(path: String, spaces_catalog: Dictionary, results: Array[Dictionary]) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry_name := dir.get_next()
	while entry_name != "":
		if not entry_name.begins_with("."):
			var full_path := path.path_join(entry_name)
			if dir.current_is_dir():
				_scan_pickups_recursive(full_path, spaces_catalog, results)
			elif entry_name.ends_with(".tscn"):
				_parse_scene_pickups(full_path, spaces_catalog, results)
		entry_name = dir.get_next()
	dir.list_dir_end()


static func _parse_scene_pickups(scene_path: String, spaces_catalog: Dictionary, results: Array[Dictionary]) -> void:
	if not Workspace.file_exists(scene_path):
		return
	var text := _scene_text(scene_path)
	var space_id := _space_id_for_scene(scene_path, spaces_catalog)
	var region_id := ""
	if not space_id.is_empty() and spaces_catalog.has(space_id):
		region_id = str(spaces_catalog[space_id].get("region", ""))
	var regex := RegEx.new()
	regex.compile("item_id\\s*=\\s*\"([^\"]+)\"")
	for match in regex.search_all(text):
		var item_id := match.get_string(1)
		if item_id.is_empty():
			continue
		results.append({
			"scene": scene_path,
			"space_id": space_id,
			"region_id": region_id,
			"item_id": item_id,
		})


static func _space_id_for_scene(scene_path: String, spaces_catalog: Dictionary) -> String:
	for space_id in spaces_catalog:
		if str(spaces_catalog[space_id].get("scene", "")) == scene_path:
			return str(space_id)
	return ""


static func _catalog_scene_paths(spaces_catalog: Dictionary) -> Array[String]:
	var paths: Array[String] = []
	var seen: Dictionary = {}
	for space_id in spaces_catalog:
		var entry = spaces_catalog[space_id]
		if not entry is Dictionary:
			continue
		var scene_path := str((entry as Dictionary).get("scene", ""))
		if scene_path.is_empty() or seen.has(scene_path) or not Workspace.file_exists(scene_path):
			continue
		seen[scene_path] = true
		paths.append(scene_path)
	paths.sort()
	return paths


static func _scene_text(scene_path: String) -> String:
	var modified := Workspace.modified_time(scene_path)
	var cached: Dictionary = _scene_text_cache.get(scene_path, {})
	if int(cached.get("modified", -1)) == modified:
		return str(cached.get("text", ""))
	var text := Workspace.read_text(scene_path)
	_scene_text_cache[scene_path] = {"modified": modified, "text": text}
	return text


static func _events_by_region(content: Dictionary, spaces_catalog: Dictionary) -> Dictionary:
	var by_region: Dictionary = {}
	for raw_chain in content.get("story_chains", []):
		if not raw_chain is Dictionary:
			continue
		var chain: Dictionary = raw_chain
		var chain_region := str(chain.get("region", ""))
		for raw_event in chain.get("events", []):
			if not raw_event is Dictionary:
				continue
			var event: Dictionary = raw_event
			var trigger: Dictionary = event.get("trigger", {})
			var space_id := str(trigger.get("space_id", ""))
			var region_id := chain_region
			if not space_id.is_empty() and spaces_catalog.has(space_id):
				region_id = str(spaces_catalog[space_id].get("region", region_id))
			if region_id.is_empty():
				continue
			if not by_region.has(region_id):
				by_region[region_id] = []
			by_region[region_id].append({
				"event_id": str(event.get("event_id", "")),
				"title": event.get("title", {}),
				"chain_id": str(chain.get("chain_id", "")),
				"chain_kind": str(chain.get("chain_kind", "main")),
				"space_id": space_id,
				"marker_id": str(trigger.get("marker_id", "")),
				"trigger_mode": str(trigger.get("mode", "")),
				"chance": float(trigger.get("chance", 0.0)),
				"enabled": bool(event.get("enabled", true)),
			})
	for region_id in by_region:
		by_region[region_id].sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.event_id) < str(b.event_id))
	return by_region


static func _characters_by_region(content: Dictionary, scene_anchors: Array[Dictionary]) -> Dictionary:
	var by_region: Dictionary = {}
	var authored_by_entity: Dictionary = {}
	for raw_entry in content.get("characters", []):
		if not raw_entry is Dictionary:
			continue
		var entry: Dictionary = raw_entry
		var entity_id := str(entry.get("entity_id", ""))
		if not entity_id.is_empty():
			authored_by_entity[entity_id] = entry
	for anchor in scene_anchors:
		var region_id := str(anchor.get("region_id", ""))
		if region_id.is_empty():
			continue
		var entity_id := str(anchor.get("entity_id", ""))
		var row := _merge_character_row(anchor, authored_by_entity.get(entity_id, {}))
		if not by_region.has(region_id):
			by_region[region_id] = []
		by_region[region_id].append(row)
	for raw_entry in content.get("characters", []):
		if not raw_entry is Dictionary:
			continue
		var entry: Dictionary = raw_entry
		var region_id := str(entry.get("region_id", ""))
		var entity_id := str(entry.get("entity_id", ""))
		if region_id.is_empty():
			continue
		if not by_region.has(region_id):
			by_region[region_id] = []
		if _entity_exists_in_rows(by_region[region_id], entity_id):
			continue
		by_region[region_id].append(_merge_character_row({}, entry))
	for region_id in by_region:
		by_region[region_id].sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.entity_id) < str(b.entity_id))
	return by_region


static func _merge_character_row(anchor: Dictionary, authored: Dictionary) -> Dictionary:
	var entity_id := str(anchor.get("entity_id", authored.get("entity_id", "")))
	var role := str(authored.get("role", anchor.get("role", "NPC")))
	if role == "NPC" and str(anchor.get("role", "")) in ["BOSS", "ELITE", "MONSTER"]:
		role = str(anchor.get("role", role))
	return {
		"entry_id": str(authored.get("entry_id", "")),
		"entity_id": entity_id,
		"binding_id": str(anchor.get("binding_id", authored.get("binding_id", ""))),
		"role": role,
		"title": authored.get("title", {"zh": entity_id, "en": entity_id}),
		"summary": authored.get("summary", {"zh": "", "en": ""}),
		"visual": authored.get("visual", {}),
		"region_id": str(authored.get("region_id", anchor.get("region_id", ""))),
		"space_id": str(anchor.get("space_id", authored.get("space_id", ""))),
		"anchor_node": str(anchor.get("node_name", authored.get("anchor_node", ""))),
		"presence": str(anchor.get("presence", authored.get("presence", "ANY"))),
		"scene": str(anchor.get("scene", authored.get("scene", ""))),
		"bound": bool(anchor.get("bound", not str(authored.get("binding_id", "")).is_empty())),
		"source": "scene+authoring" if not authored.is_empty() and not anchor.is_empty() else ("scene" if anchor.is_empty() else "authoring"),
	}


static func _archive_by_region(content: Dictionary, item_catalog: Dictionary, scene_pickups: Array[Dictionary]) -> Dictionary:
	var by_region: Dictionary = {}
	var pickup_lookup: Dictionary = {}
	for pickup in scene_pickups:
		var item_id := str(pickup.get("item_id", ""))
		if item_id.is_empty():
			continue
		if not pickup_lookup.has(item_id):
			pickup_lookup[item_id] = []
		pickup_lookup[item_id].append(pickup)
	for raw_book in content.get("books", []):
		if not raw_book is Dictionary:
			continue
		var book: Dictionary = raw_book
		var book_id := str(book.get("book_id", ""))
		var region_id := str(book.get("region_id", ""))
		var placement: Dictionary = book.get("placement", {})
		var space_ids: Array = placement.get("space_ids", [])
		var row := {
			"record_id": book_id,
			"book_id": book_id,
			"record_kind": "BOOK",
			"item_type": "BOOK",
			"title": book.get("title", {}),
			"region_id": region_id,
			"space_ids": space_ids,
			"scene_pickups": pickup_lookup.get(book_id, []),
		}
		var target_region := region_id
		if target_region.is_empty() and not space_ids.is_empty():
			target_region = _region_for_space(str(space_ids[0]))
		if target_region.is_empty() and pickup_lookup.has(book_id):
			var first_pickup: Dictionary = pickup_lookup[book_id][0]
			target_region = str(first_pickup.get("region_id", ""))
		if target_region.is_empty():
			continue
		if not by_region.has(target_region):
			by_region[target_region] = []
		by_region[target_region].append(row)
	var authored_ids: Dictionary = {}
	for raw_book in content.get("books", []):
		if raw_book is Dictionary:
			authored_ids[str(raw_book.get("book_id", ""))] = true
	for raw_item in item_catalog.get("items", []):
		if not raw_item is Dictionary:
			continue
		var item: Dictionary = raw_item
		var item_id := str(item.get("item_id", ""))
		if item_id.is_empty() or authored_ids.has(item_id):
			continue
		var region_id := str(item.get("region_id", ""))
		var space_ids: Array = item.get("placement", {}).get("space_ids", [])
		if space_ids.is_empty() and pickup_lookup.has(item_id):
			for pickup in pickup_lookup[item_id]:
				var discovered_space := str(pickup.get("space_id", ""))
				if not discovered_space.is_empty() and discovered_space not in space_ids:
					space_ids.append(discovered_space)
		var target_region := region_id
		if target_region.is_empty() and not space_ids.is_empty():
			target_region = _region_for_space(str(space_ids[0]))
		if target_region.is_empty() and pickup_lookup.has(item_id):
			target_region = str((pickup_lookup[item_id][0] as Dictionary).get("region_id", ""))
		if target_region.is_empty():
			continue
		if not by_region.has(target_region):
			by_region[target_region] = []
		by_region[target_region].append({
			"record_id": item_id,
			"book_id": item_id,
			"record_kind": "ITEM",
			"item_type": str(item.get("item_type", "ITEM")),
			"title": {"zh": str(item.get("display_name", item_id)), "en": str(item.get("display_name_en", ""))},
			"region_id": region_id,
			"space_ids": space_ids,
			"scene_pickups": pickup_lookup.get(item_id, []),
		})
	for region_id in by_region:
		by_region[region_id].sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.record_id) < str(b.record_id))
	return by_region


static func _region_for_space(space_id: String) -> String:
	var spaces_catalog: Dictionary = JsonStore.load_json(SPACE_CATALOG_PATH).get("spaces", {})
	if spaces_catalog.has(space_id):
		return str(spaces_catalog[space_id].get("region", ""))
	return ""


static func _anchors_for_region(scene_anchors: Array[Dictionary], region_id: String) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for anchor in scene_anchors:
		if str(anchor.get("region_id", "")) == region_id:
			rows.append(anchor)
	return rows


static func _pickups_for_region(scene_pickups: Array[Dictionary], region_id: String) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for pickup in scene_pickups:
		if str(pickup.get("region_id", "")) == region_id:
			rows.append(pickup)
	return rows


static func _filter_role(rows: Array, role: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for row in rows:
		if row is Dictionary and str(row.get("role", "")) == role:
			result.append(row)
	return result


static func _entity_exists_in_rows(rows: Array, entity_id: String) -> bool:
	if entity_id.is_empty():
		return false
	for row in rows:
		if row is Dictionary and str(row.get("entity_id", "")) == entity_id:
			return true
	return false


static func _known_actors() -> Dictionary:
	var actors: Dictionary = {}
	for raw_actor in JsonStore.load_json(CHARACTER_RULES_PATH).get("actors", []):
		if raw_actor is Dictionary:
			var actor_id := str(raw_actor.get("actor_id", ""))
			if not actor_id.is_empty():
				actors[actor_id] = raw_actor
	return actors


static func _marker_group_from_parent(parent_path: String) -> String:
	if parent_path.contains("NPCMarkers"):
		return "NPCMarkers"
	if parent_path.contains("BossMarkers"):
		return "BossMarkers"
	if parent_path.contains("EliteMarkers"):
		return "EliteMarkers"
	if parent_path.contains("MonsterMarkers"):
		return "MonsterMarkers"
	return ""


static func _role_from_group(marker_group: String) -> String:
	match marker_group:
		"BossMarkers": return "BOSS"
		"EliteMarkers": return "ELITE"
		"MonsterMarkers": return "MONSTER"
		_: return "NPC"


static func _extract_quoted(line: String, key: String) -> String:
	var start := line.find(key)
	if start < 0:
		return ""
	var quote_start := line.find("\"", start)
	if quote_start < 0:
		return ""
	var quote_end := line.find("\"", quote_start + 1)
	if quote_end < 0:
		return ""
	return line.substr(quote_start + 1, quote_end - quote_start - 1)


static func _extract_assignment(line: String) -> String:
	var parts := line.split("=", false, 1)
	if parts.size() < 2:
		return ""
	return parts[1].strip_edges().trim_prefix("\"").trim_suffix("\"")


const JsonStore := preload("res://addons/content_studio/studio_json_store.gd")
