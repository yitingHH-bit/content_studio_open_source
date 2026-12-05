extends SceneTree

const Store = preload("res://addons/content_studio/content_store.gd")
const Locale = preload("res://addons/content_studio/studio_locale.gd")

func _init() -> void:
	call_deferred("run_checks")

func run_checks() -> void:
	var content: Dictionary = Store.load_authoring()
	for key in ["characters", "books", "story_chains", "regions"]:
		assert(content.get(key, []).is_empty(), key)
	var dock = load("res://addons/content_studio/content_studio_dock.tscn").instantiate()
	root.add_child(dock)
	await process_frame
	await process_frame
	for language in ["en", "zh"]:
		Locale.language = language
		dock._apply_interface_language(true)
		await process_frame
		var tabs = dock.get_node("MainTabs")
		assert(tabs.get_tab_title(0) == ("Objects & Books" if language == "en" else "物件与书籍"))
	assert(Store.validate(content, Store.load_item_catalog()).filter(func(issue): return issue.get("severity") == "ERROR").is_empty())
	print("PUBLIC_STUDIO_EMPTY_DATA_AND_BILINGUAL_STARTUP_OK")
	quit(0)
