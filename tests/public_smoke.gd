extends SceneTree

const Store = preload("res://addons/content_studio/content_store.gd")
const Locale = preload("res://addons/content_studio/studio_locale.gd")
const EntityBinding = preload("res://addons/content_studio/studio_entity_binding.gd")

var _failures: Array[String] = []

func _init() -> void:
	call_deferred("run_checks")

func run_checks() -> void:
	var content: Dictionary = Store.load_authoring()
	for key in ["characters", "books", "story_chains", "regions"]:
		assert(content.get(key, []).is_empty(), key)
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	var dock = main.get_node("ContentStudioDock")
	await process_frame
	await process_frame
	assert(dock.is_visible_in_tree(), "Main interface must be visible")
	assert(dock.size.x > 0 and dock.size.y > 0, "Main interface must have a usable size")
	for language in ["en", "zh"]:
		Locale.language = language
		dock._apply_interface_language(true)
		await process_frame
		var tabs = dock.get_node("MainTabs")
		assert(tabs.get_tab_title(0) == ("Objects & Books" if language == "en" else "物件与书籍"))
	assert(Store.validate(content, Store.load_item_catalog()).filter(func(issue): return issue.get("severity") == "ERROR").is_empty())
	await _check_story_creation(dock)
	_check_archive_reorder(dock)
	await _check_language_switch(dock)
	_check_entity_binding()
	if not _failures.is_empty():
		for failure in _failures:
			printerr("FAILED: " + failure)
		quit(1)
		return
	print("PUBLIC_STUDIO_EMPTY_DATA_AND_BILINGUAL_STARTUP_OK")
	quit(0)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _error_count(dock) -> int:
	return Store.validate(dock.content, dock.item_catalog).filter(func(issue): return issue.get("severity") == "ERROR").size()


# Regression: rebuilding the story tree used to commit the old/empty form into
# the newly created chain or event (empty IDs, copies of the previous event).
func _check_story_creation(dock) -> void:
	dock._new_chain()
	dock._new_chain()
	dock._new_event()
	dock._new_event()
	await process_frame
	var chains: Array = dock.content.story_chains
	_expect(chains.size() == 2, "two chains created")
	_expect(chains.size() == 2 and chains[0].chain_id == "chain_new_001" and chains[1].chain_id == "chain_new_002", "new chains keep their IDs")
	_expect(chains.size() == 2 and chains[1].events.size() == 2 and chains[1].events[0].event_id == "evt_new_001" and chains[1].events[1].event_id == "evt_new_002", "new events keep their IDs")
	dock._commit_forms()
	_expect(_error_count(dock) == 0, "new chains/events validate without errors")


# Regression: renaming a record re-sorts the archive; the open form must stay
# attached to the same record instead of being committed into another one.
func _check_archive_reorder(dock) -> void:
	dock._new_book()
	dock._new_book()
	dock._new_book()
	dock.current_book_index = dock._archive_index_for_id("itm_book_new_001")
	dock._load_book_form()
	dock.get_node("%BookId").text = "zzz_renamed"
	dock._on_book_selected(dock.book_visible_indices.find(dock._archive_index_for_id("itm_book_new_003")))
	dock._refresh_book_list()
	_expect(dock._current_book_id() == dock.get_node("%BookId").text, "form and record stay aligned after re-sorting")
	dock._on_book_selected(dock.book_visible_indices.find(dock._archive_index_for_id("itm_book_new_002")))
	var ids: Array = []
	for book in dock.content.books:
		ids.append(book.book_id)
	ids.sort()
	_expect(ids == ["itm_book_new_002", "itm_book_new_003", "zzz_renamed"], "no record overwritten: %s" % str(ids))


# Regression: the language cache restored stale text into code-owned controls.
func _check_language_switch(dock) -> void:
	for language in ["zh", "en", "zh", "en"]:
		Locale.language = language
		dock._apply_interface_language(true)
		await process_frame
		var trigger: OptionButton = dock.get_node("%TriggerMode")
		_expect(trigger.text == trigger.get_item_text(trigger.selected), "[%s] trigger dropdown shows its selected item, got %s" % [language, trigger.text])
		var hint: Label = dock.get_node("%RosterPreviewHint")
		_expect(("共" in hint.text) == (language == "zh"), "[%s] roster hint follows the language: %s" % [language, hint.text])
		var tabs = dock.get_node("MainTabs")
		_expect(tabs.get_tab_title(1) == ("Stories & Events" if language == "en" else "剧情链与事件"), "[%s] tab titles follow the language" % language)
		var save_button: Button = dock.get_node("%SaveButton")
		_expect(save_button.text == ("Save Sources" if language == "en" else "保存源数据"), "[%s] static button follows the language: %s" % [language, save_button.text])


# Regression: binding_id lookups used entity_id, and empty IDs matched anything.
func _check_entity_binding() -> void:
	var anchors := [{"entity_id": "", "binding_id": "", "scene": "res://somewhere.tscn"}]
	var status: Dictionary = EntityBinding.resolve_status({"entity_id": "npc_a", "binding_id": ""}, anchors)
	_expect(str(status.state) == "AUTHORING_ONLY", "empty anchor IDs must not match: %s" % str(status.state))
