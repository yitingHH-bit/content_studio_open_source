@tool
extends RefCounted

## Empty data files Content Studio needs. When the addon is installed into a
## project that has none of them yet, ensure_workspace() writes these templates.
## Existing files are never overwritten.

const TEMPLATES := {
	"res://data/content/content_authoring.json": {
		"schema": "godot_content_studio_content_authoring",
		"schema_version": 1,
		"content_version": 1,
		"chapter_groups": [],
		"regions": [],
		"characters": [],
		"books": [],
		"story_chains": [],
	},
	"res://data/items/item_catalog.json": {
		"schema": "godot_content_studio_item_catalog",
		"schema_version": 1,
		"items": [],
	},
	"res://data/world/new_world_space_catalog.json": {"spaces": {}},
	"res://data/rules/rules_manifest.json": {"files": []},
	"res://data/rules/character_rules.json": {"actors": []},
	"res://data/studio/tuning_profiles.json": {"groups": []},
	"res://data/demo/entity_binding.json": {},
}


## Returns the paths of files that were created.
static func ensure_workspace() -> Array[String]:
	var created: Array[String] = []
	for path: String in TEMPLATES:
		if FileAccess.file_exists(path):
			continue
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file == null:
			push_warning("Content Studio: could not create %s (error %s)" % [path, FileAccess.get_open_error()])
			continue
		file.store_string(JSON.stringify(TEMPLATES[path], "  ", false) + "\n")
		file.close()
		created.append(path)
	return created
