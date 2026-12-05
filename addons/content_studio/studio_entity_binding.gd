@tool
class_name StudioStudioEntityBinding
extends RefCounted

const BINDING_PATH := "res://data/demo/entity_binding.json"


static func load_bindings() -> Dictionary:
	var by_entity: Dictionary = {}
	var by_binding: Dictionary = {}
	for raw_entity in JsonStore.load_json(BINDING_PATH).get("entities", []):
		if not raw_entity is Dictionary:
			continue
		var entity: Dictionary = raw_entity
		var entity_id := str(entity.get("entity_id", ""))
		if not entity_id.is_empty():
			by_entity[entity_id] = entity
		var binding_key := str(entity.get("binding_id", ""))
		if not binding_key.is_empty():
			by_binding[binding_key] = entity
	return {"by_entity": by_entity, "by_binding": by_binding}


static func resolve_status(entry: Dictionary, scene_anchors: Array) -> Dictionary:
	var entity_id := str(entry.get("entity_id", ""))
	var binding_id := str(entry.get("binding_id", ""))
	var bindings := load_bindings()
	var bound_entity: Dictionary = {}
	if not binding_id.is_empty() and bindings.by_binding.has(binding_id):
		bound_entity = bindings.by_binding[binding_id]
	elif not entity_id.is_empty() and bindings.by_entity.has(entity_id):
		bound_entity = bindings.by_entity[entity_id]
	var has_anchor := false
	var anchor_scene := ""
	for anchor in scene_anchors:
		if not anchor is Dictionary:
			continue
		# Empty IDs must never match: "" == "" made every anchor look bound.
		var entity_match := not entity_id.is_empty() and str(anchor.get("entity_id", "")) == entity_id
		var binding_match := not binding_id.is_empty() and str(anchor.get("binding_id", "")) == binding_id
		if entity_match or binding_match:
			has_anchor = true
			anchor_scene = str(anchor.get("scene", ""))
			break
	var state := "DESIGN_ONLY"
	if not bound_entity.is_empty() and has_anchor:
		state = "BOUND_IN_SCENE"
	elif not bound_entity.is_empty():
		state = "BOUND_NO_SCENE_ANCHOR"
	elif has_anchor:
		state = "SCENE_SLOT_ONLY"
	elif not entity_id.is_empty() or not binding_id.is_empty():
		state = "AUTHORING_ONLY"
	var portrait_path := str(entry.get("visual", {}).get("portrait_path", ""))
	if portrait_path.is_empty() and not bound_entity.is_empty():
		portrait_path = str(bound_entity.get("portrait_path", ""))
	return {
		"state": state,
		"label": _state_label(state),
		"bound_entity": bound_entity,
		"portrait_path": portrait_path,
		"map_sprite_path": _resolve_map_sprite(entry, bound_entity),
		"anchor_scene": anchor_scene,
	}


static func _resolve_map_sprite(entry: Dictionary, bound_entity: Dictionary) -> String:
	var visual: Dictionary = entry.get("visual", {})
	var path := str(visual.get("map_sprite_path", ""))
	if path.is_empty() and not bound_entity.is_empty():
		path = str(bound_entity.get("map_sprite_path", ""))
	return path


static func _state_label(state: String) -> String:
	match state:
		"BOUND_IN_SCENE": return "已绑定 · 场景有锚点"
		"BOUND_NO_SCENE_ANCHOR": return "已绑定 · 场景未找到锚点"
		"SCENE_SLOT_ONLY": return "场景有空槽 · 未写入 binding"
		"AUTHORING_ONLY": return "仅后台登记"
		_: return "设计占位"


const JsonStore := preload("res://addons/content_studio/studio_json_store.gd")
