@tool
class_name StudioRegionEvents
extends RefCounted

const CHAIN_KIND_MAIN := "main"
const CHAIN_KIND_LOCATION := "location"
const CHAIN_KIND_RANDOM := "random"
const Locale := preload("res://addons/content_studio/studio_locale.gd")

const CHAIN_SUFFIX := {
	CHAIN_KIND_LOCATION: "location",
	CHAIN_KIND_RANDOM: "random",
}

const CHAIN_TITLE_ZH := {
	CHAIN_KIND_LOCATION: "地点事件",
	CHAIN_KIND_RANDOM: "随机事件",
}

const CHAIN_TITLE_EN := {
	CHAIN_KIND_LOCATION: "Location Events",
	CHAIN_KIND_RANDOM: "Random Events",
}

const CHAIN_SUMMARY_ZH := {
	CHAIN_KIND_LOCATION: "与主线剧情链无关的地点挂点事件；按 space_id + marker_id 触发。",
	CHAIN_KIND_RANDOM: "进入本区域地点时按概率触发的见闻；不占用主线剧情链顺序。",
}

const EVENT_PREFIX := {
	CHAIN_KIND_LOCATION: "evt_loc_",
	CHAIN_KIND_RANDOM: "evt_rand_",
}


static func chain_id_for(region_id: String, kind: String) -> String:
	return "%s_%s" % [region_id, CHAIN_SUFFIX.get(kind, kind)]


static func ensure_region_chain(content: Dictionary, region_id: String, kind: String) -> int:
	if kind not in CHAIN_SUFFIX:
		return -1
	var target_id := chain_id_for(region_id, kind)
	var chains: Array = content.get("story_chains", [])
	for index in range(chains.size()):
		var chain: Dictionary = chains[index]
		if str(chain.get("chain_id", "")) == target_id:
			if str(chain.get("chain_kind", CHAIN_KIND_MAIN)) != kind:
				chain["chain_kind"] = kind
				chains[index] = chain
				content["story_chains"] = chains
			return index
	var region_title := region_id
	for raw_region in content.get("regions", []):
		if raw_region is Dictionary and str(raw_region.get("region_id", "")) == region_id:
			var title: Dictionary = raw_region.get("title", {})
			if title is Dictionary and not str(title.get("zh", "")).is_empty():
				region_title = str(title.get("zh", region_id))
			break
	chains.append({
		"chain_id": target_id,
		"chain_kind": kind,
		"title": {
			"zh": "%s · %s" % [region_title, CHAIN_TITLE_ZH[kind]],
			"en": "%s · %s" % [region_id, CHAIN_TITLE_EN[kind]],
		},
		"region": region_id,
		"summary": CHAIN_SUMMARY_ZH[kind],
		"events": [],
	})
	content["story_chains"] = chains
	return chains.size() - 1


static func create_region_event(content: Dictionary, region_id: String, kind: String) -> Dictionary:
	if region_id.is_empty() or kind not in CHAIN_SUFFIX:
		return {}
	var chain_index := ensure_region_chain(content, region_id, kind)
	if chain_index < 0:
		return {}
	var chains: Array = content.get("story_chains", [])
	var chain: Dictionary = chains[chain_index]
	var events: Array = chain.get("events", [])
	var existing_ids := _event_id_set(content)
	var event_id := _unique_id(EVENT_PREFIX[kind], existing_ids)
	var order := events.size() * 10
	if kind == CHAIN_KIND_RANDOM:
		order = 100 + events.size() * 10
	var trigger: Dictionary
	if kind == CHAIN_KIND_LOCATION:
		trigger = {
			"mode": "ENTER_MARKER",
			"space_id": "",
			"marker_id": "",
			"region_id": region_id,
			"phases": [],
			"time_start": 0,
			"time_end": 1439,
			"once": true,
			"requires_flags": [],
			"requires_absent_flags": [],
			"requires_items": [],
		}
	else:
		trigger = {
			"mode": "REGION_RANDOM",
			"region_id": region_id,
			"space_id": "",
			"marker_id": "",
			"chance": 0.1,
			"phases": [],
			"time_start": 0,
			"time_end": 1439,
			"once": true,
			"requires_flags": [],
			"requires_absent_flags": [],
			"requires_items": [],
		}
	var event := {
		"event_id": event_id,
		"title": {
			"zh": "新地点事件" if kind == CHAIN_KIND_LOCATION else "新随机事件",
			"en": "New Location Event" if kind == CHAIN_KIND_LOCATION else "New Random Event",
		},
		"enabled": true,
		"order": order,
		"trigger": trigger,
		"presentation": {
			"kind": "NARRATION",
			"speaker": "",
			"lines": {
				"zh": ["在这里写事件正文。"],
				"en": ["Write the event text here."],
			},
			"choices": [],
		},
		"actions": [],
		"next_event_id": "",
	}
	events.append(event)
	chain["events"] = events
	chains[chain_index] = chain
	content["story_chains"] = chains
	return {"chain_index": chain_index, "event_index": events.size() - 1, "event_id": event_id}


static func chain_kind_label(kind: String) -> String:
	match kind:
		CHAIN_KIND_LOCATION: return Locale.pick("地点", "Space")
		CHAIN_KIND_RANDOM: return Locale.pick("随机", "Random")
		_: return Locale.pick("主线", "Main")


static func _event_id_set(content: Dictionary) -> Dictionary:
	var ids: Dictionary = {}
	for raw_chain in content.get("story_chains", []):
		if not raw_chain is Dictionary:
			continue
		for raw_event in raw_chain.get("events", []):
			if raw_event is Dictionary:
				var event_id := str(raw_event.get("event_id", ""))
				if not event_id.is_empty():
					ids[event_id] = true
	return ids

static func _unique_id(prefix: String, existing: Dictionary) -> String:
	var counter := 1
	while true:
		var candidate := "%s%03d" % [prefix, counter]
		if not existing.has(candidate):
			return candidate
		counter += 1
	# Static return-path guard. Logically unreachable because the loop returns as
	# soon as it finds a free suffix, but Godot's analyzer still requires it.
	return ""
