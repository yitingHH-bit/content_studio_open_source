@tool
extends VBoxContainer

const Store := preload("res://addons/content_studio/content_store.gd")
const WorldIndex := preload("res://addons/content_studio/studio_world_index.gd")
const RegionEvents := preload("res://addons/content_studio/studio_region_events.gd")
const JsonStore := preload("res://addons/content_studio/studio_json_store.gd")
const Locale := preload("res://addons/content_studio/studio_locale.gd")
const PAGE_DIVIDER := "\n--- PAGE ---\n"
const VALIDATION_TAB := 9

var content: Dictionary = {}
var item_catalog: Dictionary = {}
var world_index: Dictionary = {}
var reference_index: Dictionary = {}
var archive_entries: Array[Dictionary] = []
var book_visible_indices: Array[int] = []
var current_book_index := -1
var current_chain_index := -1
var current_event_index := -1
var loading_form := false
var dirty := false
var pending_delete := ""
var _loaded_mtime: int = 0
var _loaded_item_catalog_mtime: int = 0
var _ignore_external_change := false
var _picker_menu: PopupMenu
var _pending_reload := false
var _tune_dirty := false
var _rules_dirty := false
var _region_dirty := false
var _character_dirty := false
var _item_catalog_dirty := false
var _world_scan_loaded := false
var _status_source := "正在载入……"
var _status_is_error := false


@onready var _tune_panel: HSplitContainer = %数值调参
@onready var _rules_panel: HSplitContainer = %规则编辑
@onready var _region_panel: HSplitContainer = %区域
@onready var _character_panel: HSplitContainer = %角色
@onready var _roster_panel: VBoxContainer = %角色预览
@onready var _space_panel: HSplitContainer = %地点


func _ready() -> void:
	Locale.load_preference()
	_setup_language_selector()
	_picker_menu = PopupMenu.new()
	add_child(_picker_menu)
	_picker_menu.id_pressed.connect(_on_picker_selected)
	_populate_trigger_modes()
	_apply_interface_language(false)
	%TriggerMode.item_selected.connect(func(_index: int) -> void: _update_trigger_field_visibility())
	_bind_buttons()
	_wire_form_signals(%BookFormContent, "ARCHIVE")
	_wire_form_signals(%StoryFormContent, "STORY")
	%BookSearch.text_changed.connect(func(_text: String) -> void: _refresh_book_list())
	%MainTabs.tab_changed.connect(_on_main_tab_changed)
	%StorySearch.text_changed.connect(func(_text: String) -> void: _refresh_story_tree())
	%CatalogSearch.text_changed.connect(func(_text: String) -> void: _refresh_catalog_tree())
	%CatalogTree.item_selected.connect(_on_catalog_selected)
	%CatalogTree.item_activated.connect(_on_catalog_activated)
	%FileSyncReloadButton.pressed.connect(_reload_from_disk)
	%FileSyncKeepButton.pressed.connect(func() -> void: _dismiss_external_change())
	%ReloadConfirm.confirmed.connect(func() -> void:
		_pending_reload = true
		_reload_from_disk()
	)
	%PickRegionButton.pressed.connect(func() -> void: _open_region_picker())
	%PickSpaceButton.pressed.connect(func() -> void: _open_space_picker())
	%PickMarkerButton.pressed.connect(func() -> void: _open_marker_picker())
	%PickNextEventButton.pressed.connect(func() -> void: _open_next_event_picker())
	%PickFlagButton.pressed.connect(func() -> void: _open_flag_picker())
	%PickItemButton.pressed.connect(func() -> void: _open_item_picker())
	%PickCombatButton.pressed.connect(func() -> void: _open_combat_picker())
	%PickBookRegionButton.pressed.connect(_open_book_region_picker)
	%PickBookSpaceButton.pressed.connect(_open_book_space_picker)
	_tune_panel.dirtiness_changed.connect(_on_child_dirtiness_changed)
	_rules_panel.dirtiness_changed.connect(_on_child_dirtiness_changed)
	_region_panel.dirtiness_changed.connect(_on_child_dirtiness_changed)
	_character_panel.dirtiness_changed.connect(_on_child_dirtiness_changed)
	_region_panel.navigate_requested.connect(_on_region_navigate_requested)
	_region_panel.region_event_requested.connect(_on_region_event_requested)
	_space_panel.open_scene_requested.connect(_open_scene_in_editor)
	_region_panel.region_selected.connect(_on_region_selected_for_characters)
	set_process(true)
	_load_content()
	_apply_interface_language(false)


func _setup_language_selector() -> void:
	%LanguageSelector.clear()
	%LanguageSelector.add_item("中文")
	%LanguageSelector.set_item_metadata(0, "zh")
	%LanguageSelector.add_item("English")
	%LanguageSelector.set_item_metadata(1, "en")
	%LanguageSelector.select(1 if Locale.is_english() else 0)
	%LanguageSelector.item_selected.connect(_on_language_selected)


func _on_language_selected(index: int) -> void:
	var selected_language := str(%LanguageSelector.get_item_metadata(index))
	if selected_language == Locale.language:
		return
	Locale.set_language(selected_language)
	_apply_interface_language(true)


func _apply_interface_language(refresh_dynamic_content: bool) -> void:
	Locale.apply_to_tree(self)
	var tab_titles := [
		Locale.pick("物件与书籍", "Objects & Books"),
		Locale.pick("剧情链与事件", "Stories & Events"),
		Locale.pick("ID目录", "ID Catalog"),
		Locale.pick("数值调参", "Tuning"),
		Locale.pick("规则编辑", "Rules"),
		Locale.pick("区域", "Regions"),
		Locale.pick("角色", "Characters"),
		Locale.pick("角色预览", "Character Preview"),
		Locale.pick("地点", "Spaces"),
		Locale.pick("校验报告", "Validation"),
	]
	for index in range(mini(%MainTabs.get_tab_count(), tab_titles.size())):
		%MainTabs.set_tab_title(index, tab_titles[index])
	%LanguageSelector.set_item_text(0, "中文")
	%LanguageSelector.set_item_text(1, "English")
	if refresh_dynamic_content and not content.is_empty():
		var selected_trigger_mode := _selected_trigger_mode()
		_populate_trigger_modes()
		_select_trigger_mode(selected_trigger_mode)
		_refresh_book_list()
		_refresh_story_tree()
		_refresh_catalog_tree()
		_refresh_world_panels()
		Locale.apply_to_tree(self)
		_update_book_preview()
		_update_story_preview()
		_render_validation(_collect_all_issues())
		_refresh_id_hints()
		%CatalogDetail.text = Locale.pick("选择左侧条目查看详情。", "Select an entry on the left to view details.")
	_update_dirty_label()
	%StatusLabel.text = Locale.message(_status_source)


func _bind_buttons() -> void:
	%ReloadButton.pressed.connect(_request_reload)
	%RestoreButton.pressed.connect(_request_restore_latest_authoring)
	%RestoreConfirm.confirmed.connect(_restore_latest_authoring)
	%ValidateButton.pressed.connect(_validate_content)
	%SaveButton.pressed.connect(_save_content)
	%SyncButton.pressed.connect(_save_and_sync)
	%NewBookButton.pressed.connect(_new_book)
	%NewItemButton.pressed.connect(_new_item)
	%ScanPlacementsButton.pressed.connect(_scan_archive_placements)
	%DuplicateBookButton.pressed.connect(_duplicate_book)
	%DeleteBookButton.pressed.connect(func() -> void: _request_delete("BOOK"))
	%NewChainButton.pressed.connect(_new_chain)
	%NewEventButton.pressed.connect(_new_event)
	%DuplicateStoryButton.pressed.connect(_duplicate_story)
	%DeleteStoryButton.pressed.connect(func() -> void: _request_delete("STORY"))
	%DeleteConfirm.confirmed.connect(_confirm_delete)
	%BookList.item_selected.connect(_on_book_selected)
	%StoryTree.item_selected.connect(_on_story_selected)


func _request_restore_latest_authoring() -> void:
	var backups := JsonStore.list_backups(Store.AUTHORING_PATH)
	if backups.is_empty():
		_set_status("没有可恢复的剧情源数据备份。先保存一次修改后才会产生备份。", true)
		return
	var newest: Dictionary = backups[0]
	%RestoreConfirm.dialog_text = Locale.pick(
		"将恢复最近一次保存前的剧情源数据：\n%s\n\n当前磁盘版本会先另存一份补救备份。是否继续？",
		"Restore the story source saved before the latest save:\n%s\n\nThe current disk version will be backed up first. Continue?"
	) % str(newest.get("file_name", ""))
	%RestoreConfirm.popup_centered()


func _restore_latest_authoring() -> void:
	var backups := JsonStore.list_backups(Store.AUTHORING_PATH)
	if backups.is_empty():
		_set_status("恢复失败：没有可用备份。", true)
		return
	var backup_path := str(backups[0].get("path", ""))
	var result := JsonStore.restore_backup(Store.AUTHORING_PATH, backup_path)
	if not bool(result.get("ok", false)):
		_set_status("恢复失败：%s" % str(result.get("error", "未知错误")), true)
		return
	_reload_from_disk()
	_set_status("已恢复剧情备份；恢复前的当前版本也已另存，可再次补救。", false)


func _populate_trigger_modes() -> void:
	%TriggerMode.clear()
	for mode in Store.VALID_TRIGGER_MODES:
		%TriggerMode.add_item(_trigger_mode_label(mode))
		%TriggerMode.set_item_metadata(%TriggerMode.item_count - 1, mode)


func _load_content() -> void:
	loading_form = true
	content = Store.load_authoring()
	item_catalog = Store.load_item_catalog()
	_world_scan_loaded = false
	_rebuild_archive_entries()
	_refresh_reference_index()
	_refresh_world_panels()
	current_book_index = -1
	current_chain_index = -1
	current_event_index = -1
	_refresh_book_list()
	_refresh_story_tree()
	_refresh_catalog_tree()
	if not archive_entries.is_empty():
		current_book_index = 0
		_load_book_form()
		_select_book_index(0)
	if not content.get("story_chains", []).is_empty():
		current_chain_index = 0
		_load_story_form()
		_select_story_index(0, -1)
	loading_form = false
	dirty = false
	_item_catalog_dirty = false
	_loaded_mtime = Store.get_authoring_modified_time()
	_loaded_item_catalog_mtime = Store.get_item_catalog_modified_time()
	_ignore_external_change = false
	%FileSyncBanner.visible = false
	_update_dirty_label()
	_refresh_id_hints()
	_set_status("已载入 %d 个物件与书籍、%d 条剧情链、%d 个事件、%d 个区域、%d 个角色。" % [
		archive_entries.size(),
		content.get("story_chains", []).size(),
		reference_index.get("events", []).size(),
		world_index.get("regions", []).size(),
		content.get("characters", []).size(),
	], false)


func _save_content() -> void:
	_commit_forms()
	var issues := _collect_all_issues()
	if _has_errors(issues):
		_render_validation(issues)
		%MainTabs.current_tab = VALIDATION_TAB
		_set_status("保存已停止：请先处理校验报告中的错误。", true)
		return
	if not _save_all_sources():
		return
	dirty = false
	_item_catalog_dirty = false
	_tune_dirty = false
	_rules_dirty = false
	_region_dirty = false
	_character_dirty = false
	_loaded_mtime = Store.get_authoring_modified_time()
	_loaded_item_catalog_mtime = Store.get_item_catalog_modified_time()
	_ignore_external_change = false
	%FileSyncBanner.visible = false
	_update_dirty_label()
	_refresh_reference_index()
	_refresh_world_panels()
	_refresh_catalog_tree()
	_set_status("全部源数据已保存，并在用户数据目录创建了时间戳备份。", false)
	_scan_filesystem()


func _save_and_sync() -> void:
	_commit_forms()
	var issues := _collect_all_issues()
	_render_validation(issues)
	if _has_errors(issues):
		%MainTabs.current_tab = VALIDATION_TAB
		_set_status("同步已停止：请先处理校验报告中的错误。", true)
		return
	if not _save_all_sources():
		return
	var synced := Store.sync_runtime(content)
	if not bool(synced.get("ok", false)):
		_set_status("剧情同步失败：" + str(synced.get("error", "未知错误")), true)
		return
	dirty = false
	_item_catalog_dirty = false
	_tune_dirty = false
	_rules_dirty = false
	_region_dirty = false
	_character_dirty = false
	_loaded_mtime = Store.get_authoring_modified_time()
	_loaded_item_catalog_mtime = Store.get_item_catalog_modified_time()
	_ignore_external_change = false
	%FileSyncBanner.visible = false
	_update_dirty_label()
	_refresh_reference_index()
	_refresh_world_panels()
	_refresh_catalog_tree()
	_set_status("同步完成：剧情、数值与规则已写回磁盘；剧情运行数据已生成。重新运行游戏后加载新数值与规则。", false)
	_scan_filesystem()


func _validate_content() -> void:
	_commit_forms()
	_refresh_reference_index()
	_refresh_world_panels()
	_refresh_catalog_tree()
	var issues := _collect_all_issues()
	_render_validation(issues)
	%MainTabs.current_tab = VALIDATION_TAB
	if _has_errors(issues):
		_set_status("校验完成：发现阻止同步的错误。", true)
	else:
		_set_status("校验通过；可以同步到游戏。", false)


func _refresh_book_list() -> void:
	var selected_id: String = _current_book_id()
	# The archive is sorted by ID, so a renamed record can move. Track the record
	# itself (source + source index) instead of its old sorted position; otherwise
	# the open form would later be committed into a different record.
	var current_ref: Dictionary = archive_entries[current_book_index].duplicate() if current_book_index >= 0 and current_book_index < archive_entries.size() else {}
	_rebuild_archive_entries()
	if not current_ref.is_empty():
		var remapped := -1
		for index in range(archive_entries.size()):
			if str(archive_entries[index].get("source", "")) == str(current_ref.get("source", "")) and int(archive_entries[index].get("index", -1)) == int(current_ref.get("index", -1)):
				remapped = index
				break
		current_book_index = remapped if remapped >= 0 else mini(current_book_index, archive_entries.size() - 1)
	%BookList.clear()
	book_visible_indices.clear()
	var query: String = %BookSearch.text.strip_edges().to_lower()
	for index in range(archive_entries.size()):
		var record := _book_at(index)
		var book_id := _archive_record_id(record, index)
		var title := _archive_record_title(record, index, "zh")
		var english_title := _archive_record_title(record, index, "en")
		var record_type := _archive_record_type(record, index)
		var source_label := Locale.pick("书籍", "Book") if _archive_source_at(index) == "BOOK" else Locale.pick("物件", "Object")
		var display_title: String = english_title if Locale.is_english() and not english_title.is_empty() else title
		var haystack := (book_id + " " + title + " " + english_title + " " + record_type + " " + source_label).to_lower()
		if not query.is_empty() and query not in haystack:
			continue
		book_visible_indices.append(index)
		%BookList.add_item("[%s] %s\n%s" % [source_label, display_title if not display_title.is_empty() else Locale.pick("（未命名）", "(untitled)"), book_id])
		if book_id == selected_id:
			%BookList.select(%BookList.item_count - 1)


func _refresh_story_tree() -> void:
	# Programmatic TreeItem.select() emits item_selected. Without this guard the
	# handler committed the previous (or empty) form into the row being selected,
	# which wiped new chains/events or turned them into copies of the old one.
	var was_loading := loading_form
	loading_form = true
	_rebuild_story_tree()
	loading_form = was_loading


func _rebuild_story_tree() -> void:
	var selected_id: String = _current_story_id()
	%StoryTree.clear()
	var root: TreeItem = %StoryTree.create_item()
	var query: String = %StorySearch.text.strip_edges().to_lower()
	var chains: Array = content.get("story_chains", [])
	for chain_index in range(chains.size()):
		var chain: Dictionary = chains[chain_index]
		var chain_title_zh: String = _localized(chain.get("title", {}), "zh")
		var chain_title_en: String = _localized(chain.get("title", {}), "en")
		var chain_title: String = chain_title_en if Locale.is_english() and not chain_title_en.is_empty() else chain_title_zh
		var chain_id: String = str(chain.get("chain_id", ""))
		var matching_events: Array[int] = []
		for event_index in range(chain.get("events", []).size()):
			var event: Dictionary = chain.get("events", [])[event_index]
			var event_haystack: String = "%s %s %s %s %s" % [
				str(event.get("event_id", "")), _localized(event.get("title", {}), "zh"),
				_localized(event.get("title", {}), "en"), str(event.get("trigger", {}).get("space_id", "")),
				str(event.get("trigger", {}).get("marker_id", ""))]
			if query.is_empty() or query in event_haystack.to_lower():
				matching_events.append(event_index)
		var chain_haystack: String = "%s %s %s %s" % [chain_id, chain_title_zh, chain_title_en, str(chain.get("region", ""))]
		if not query.is_empty() and query not in chain_haystack.to_lower() and matching_events.is_empty():
			continue
		var chain_kind := str(chain.get("chain_kind", RegionEvents.CHAIN_KIND_MAIN))
		var kind_prefix := ""
		if chain_kind != RegionEvents.CHAIN_KIND_MAIN:
			kind_prefix = "[%s] " % Locale.message(RegionEvents.chain_kind_label(chain_kind))
		var chain_item: TreeItem = %StoryTree.create_item(root)
		chain_item.set_text(0, "%s%s  [%s]" % [kind_prefix, chain_title if not chain_title.is_empty() else Locale.pick("（未命名剧情链）", "(untitled story chain)"), chain_id])
		chain_item.set_metadata(0, {"type": "CHAIN", "chain": chain_index, "event": -1})
		chain_item.set_collapsed(false)
		for event_index in matching_events if not query.is_empty() else range(chain.get("events", []).size()):
			var event: Dictionary = chain.get("events", [])[event_index]
			var event_item: TreeItem = %StoryTree.create_item(chain_item)
			var disabled: String = Locale.pick("（停用）", " (disabled)") if not bool(event.get("enabled", true)) else ""
			var event_id: String = str(event.get("event_id", ""))
			var event_title_zh: String = _localized(event.get("title", {}), "zh")
			var event_title_en: String = _localized(event.get("title", {}), "en")
			var event_title: String = event_title_en if Locale.is_english() and not event_title_en.is_empty() else event_title_zh
			event_item.set_text(0, "%02d · %s  [%s]%s" % [
				int(event.get("order", event_index)),
				event_title,
				event_id,
				disabled,
			])
			event_item.set_tooltip_text(0, Locale.pick("%s\n区域：%s\n挂点：%s", "%s\nSpace: %s\nMarker: %s") % [str(event.get("event_id", "")), str(event.get("trigger", {}).get("space_id", "")), str(event.get("trigger", {}).get("marker_id", ""))])
			event_item.set_metadata(0, {"type": "EVENT", "chain": chain_index, "event": event_index})
			if str(event.get("event_id", "")) == selected_id:
				event_item.select(0)
		if chain_id == selected_id:
			chain_item.select(0)


func _on_book_selected(visible_index: int) -> void:
	_commit_current_book()
	if visible_index < 0 or visible_index >= book_visible_indices.size():
		return
	current_book_index = book_visible_indices[visible_index]
	_load_book_form()


func _on_story_selected() -> void:
	# Tree rows are also selected while rebuilding the catalogue. During a
	# programmatic jump the target index already points at the new event, while
	# the form still contains the old row; committing at that moment erased the
	# target event in memory. Only user selections may commit and navigate here.
	if loading_form:
		return
	var selected: TreeItem = %StoryTree.get_selected()
	if selected == null:
		return
	_commit_current_story()
	var meta = selected.get_metadata(0)
	if not meta is Dictionary:
		return
	current_chain_index = int(meta.get("chain", -1))
	current_event_index = int(meta.get("event", -1))
	_load_story_form()


func _load_book_form() -> void:
	loading_form = true
	var record := _book_at(current_book_index)
	var enabled := not record.is_empty()
	%BookFormContent.visible = enabled
	if enabled:
		var is_book := _archive_source_at(current_book_index) == "BOOK"
		%BookId.text = _archive_record_id(record, current_book_index)
		%BookRegionId.text = str(record.get("region_id", ""))
		var placement: Dictionary = record.get("placement", {})
		var space_labels: PackedStringArray = []
		for space_value in placement.get("space_ids", []):
			space_labels.append(str(space_value))
		if space_labels.is_empty():
			for space_value in _scanned_spawn_spaces(%BookId.text):
				space_labels.append(space_value)
		%BookSpaceIds.text = ", ".join(space_labels)
		%BookTitleZh.text = _archive_record_title(record, current_book_index, "zh")
		%BookTitleEn.text = _archive_record_title(record, current_book_index, "en")
		%BookDescZh.text = _archive_record_description(record, current_book_index, "zh")
		%BookDescEn.text = _archive_record_description(record, current_book_index, "en")
		var pages: Dictionary = record.get("pages", {}) if is_book else record.get("reading", {}).get("pages", {})
		%BookPagesZh.text = _join_pages(pages.get("zh", []))
		%BookPagesEn.text = _join_pages(pages.get("en", []))
		var item_data: Dictionary = record.get("item", {}) if is_book else record
		%BookTags.text = ", ".join(PackedStringArray(item_data.get("tags", ["BOOK", "READABLE"] if is_book else [])))
		%BookLoad.value = float(item_data.get("load", 0.4 if is_book else 0.0))
		%ItemType.text = "BOOK" if is_book else str(record.get("item_type", "ITEM"))
		%ItemType.editable = not is_book
		%BookIconPath.text = str(record.get("icon", {}).get("path", ""))
		%BookIconRegion.text = _region_to_text(record.get("icon", {}).get("region", []))
		_set_reading_fields_visible(is_book or record.has("reading"))
	_update_book_preview()
	loading_form = false
	_refresh_id_hints()


func _load_story_form() -> void:
	loading_form = true
	var chain := _chain_at(current_chain_index)
	var chain_enabled := not chain.is_empty()
	%StoryFormContent.visible = chain_enabled
	if chain_enabled:
		%ChainId.text = str(chain.get("chain_id", ""))
		%ChainTitleZh.text = _localized(chain.get("title", {}), "zh")
		%ChainTitleEn.text = _localized(chain.get("title", {}), "en")
		%ChainRegion.text = str(chain.get("region", ""))
		%ChainSummary.text = str(chain.get("summary", ""))
	var event := _event_at(current_chain_index, current_event_index)
	var event_enabled := not event.is_empty()
	_set_event_fields_editable(event_enabled)
	if event_enabled:
		%EventId.text = str(event.get("event_id", ""))
		%EventTitleZh.text = _localized(event.get("title", {}), "zh")
		%EventTitleEn.text = _localized(event.get("title", {}), "en")
		%EventEnabled.button_pressed = bool(event.get("enabled", true))
		%EventOrder.value = int(event.get("order", 0))
		var trigger: Dictionary = event.get("trigger", {})
		_select_trigger_mode(str(trigger.get("mode", "MANUAL")))
		%EventSpaceId.text = str(trigger.get("space_id", ""))
		%EventMarkerId.text = str(trigger.get("marker_id", ""))
		%EventTriggerRegionId.text = str(trigger.get("region_id", ""))
		%EventChance.value = clampf(float(trigger.get("chance", 0.1)) * 100.0, 1.0, 100.0)
		%EventPhases.text = ", ".join(PackedStringArray(trigger.get("phases", [])))
		%EventTimeStart.value = int(trigger.get("time_start", 0))
		%EventTimeEnd.value = int(trigger.get("time_end", 1439))
		%EventOnce.button_pressed = bool(trigger.get("once", true))
		%EventRequiredFlags.text = ", ".join(PackedStringArray(trigger.get("requires_flags", [])))
		%EventAbsentFlags.text = ", ".join(PackedStringArray(trigger.get("requires_absent_flags", [])))
		%EventRequiredItems.text = _required_items_to_text(trigger.get("requires_items", []))
		%EventNextId.text = str(event.get("next_event_id", ""))
		var presentation: Dictionary = event.get("presentation", {})
		%EventSpeaker.text = str(presentation.get("speaker", ""))
		%EventLinesZh.text = _join_pages(presentation.get("lines", {}).get("zh", []))
		%EventLinesEn.text = _join_pages(presentation.get("lines", {}).get("en", []))
		%EventChoices.text = _choices_to_text(presentation.get("choices", []))
		%EventActions.text = _actions_to_text(event.get("actions", []))
	else:
		_clear_event_fields()
	_update_trigger_field_visibility()
	_update_story_preview()
	loading_form = false
	_refresh_id_hints()


func _commit_forms() -> void:
	_commit_current_book()
	_commit_current_story()
	_region_panel.commit()
	_character_panel.commit()


func _commit_current_book() -> void:
	if current_book_index < 0:
		return
	var source := _archive_source_at(current_book_index)
	var source_index := _archive_source_index_at(current_book_index)
	if source.is_empty() or source_index < 0:
		return
	if source == "BOOK":
		var books: Array = content.get("books", [])
		if source_index >= books.size():
			return
		var book: Dictionary = books[source_index]
		book["book_id"] = %BookId.text.strip_edges()
		book["title"] = {"zh": %BookTitleZh.text.strip_edges(), "en": %BookTitleEn.text.strip_edges()}
		book["description"] = {"zh": %BookDescZh.text.strip_edges(), "en": %BookDescEn.text.strip_edges()}
		book["pages"] = {"zh": _split_pages(%BookPagesZh.text), "en": _split_pages(%BookPagesEn.text)}
		var item: Dictionary = book.get("item", {})
		item["size_x"] = maxi(1, int(item.get("size_x", 1)))
		item["size_y"] = maxi(1, int(item.get("size_y", 2)))
		item["stack_max"] = maxi(1, int(item.get("stack_max", 1)))
		item["load"] = %BookLoad.value
		item["base_value"] = maxi(0, int(item.get("base_value", 0)))
		item["rarity"] = str(item.get("rarity", "COMMON"))
		item["hazard"] = maxi(0, int(item.get("hazard", 0)))
		item["tags"] = _csv(%BookTags.text)
		book["item"] = item
		book["icon"] = _icon_from_form()
		book["region_id"] = %BookRegionId.text.strip_edges()
		book["placement"] = {"space_ids": _csv(%BookSpaceIds.text)}
		books[source_index] = book
		content["books"] = books
	else:
		var items: Array = item_catalog.get("items", [])
		if source_index >= items.size():
			return
		var item: Dictionary = items[source_index]
		item["item_id"] = %BookId.text.strip_edges()
		item["display_name"] = %BookTitleZh.text.strip_edges()
		item["display_name_en"] = %BookTitleEn.text.strip_edges()
		item["description"] = %BookDescZh.text.strip_edges()
		item["description_en"] = %BookDescEn.text.strip_edges()
		item["item_type"] = %ItemType.text.strip_edges().to_upper()
		item["load"] = %BookLoad.value
		item["tags"] = _csv(%BookTags.text)
		item["icon"] = _icon_from_form()
		item["region_id"] = %BookRegionId.text.strip_edges()
		item["placement"] = {"space_ids": _csv(%BookSpaceIds.text)}
		if item.has("reading"):
			var reading: Dictionary = item.get("reading", {})
			reading["title"] = {"zh": %BookTitleZh.text.strip_edges(), "en": %BookTitleEn.text.strip_edges()}
			reading["pages"] = {"zh": _split_pages(%BookPagesZh.text), "en": _split_pages(%BookPagesEn.text)}
			item["reading"] = reading
		items[source_index] = item
		item_catalog["items"] = items


func _commit_current_story() -> void:
	if current_chain_index < 0:
		return
	var chains: Array = content.get("story_chains", [])
	if current_chain_index >= chains.size():
		return
	var chain: Dictionary = chains[current_chain_index]
	chain["chain_id"] = %ChainId.text.strip_edges()
	chain["title"] = {"zh": %ChainTitleZh.text.strip_edges(), "en": %ChainTitleEn.text.strip_edges()}
	chain["region"] = %ChainRegion.text.strip_edges()
	chain["summary"] = %ChainSummary.text.strip_edges()
	if current_event_index >= 0 and current_event_index < chain.get("events", []).size():
		var events: Array = chain.get("events", [])
		var event: Dictionary = events[current_event_index]
		event["event_id"] = %EventId.text.strip_edges()
		event["title"] = {"zh": %EventTitleZh.text.strip_edges(), "en": %EventTitleEn.text.strip_edges()}
		event["enabled"] = %EventEnabled.button_pressed
		event["order"] = int(%EventOrder.value)
		event["trigger"] = {
			"mode": _selected_trigger_mode(),
			"space_id": %EventSpaceId.text.strip_edges(),
			"marker_id": %EventMarkerId.text.strip_edges(),
			"region_id": %EventTriggerRegionId.text.strip_edges(),
			"chance": clampf(%EventChance.value / 100.0, 0.01, 1.0),
			"phases": _csv(%EventPhases.text, true),
			"time_start": int(%EventTimeStart.value),
			"time_end": int(%EventTimeEnd.value),
			"once": %EventOnce.button_pressed,
			"requires_flags": _csv(%EventRequiredFlags.text),
			"requires_absent_flags": _csv(%EventAbsentFlags.text),
			"requires_items": _parse_required_items(%EventRequiredItems.text),
		}
		event["next_event_id"] = %EventNextId.text.strip_edges()
		event["presentation"] = {
			"kind": "DIALOGUE" if not %EventSpeaker.text.strip_edges().is_empty() else "NARRATION",
			"speaker": %EventSpeaker.text.strip_edges(),
			"lines": {"zh": _split_pages(%EventLinesZh.text), "en": _split_pages(%EventLinesEn.text)},
			"choices": _parse_choices(%EventChoices.text),
		}
		event["actions"] = _parse_actions(%EventActions.text)
		events[current_event_index] = event
		chain["events"] = events
	chains[current_chain_index] = chain
	content["story_chains"] = chains


func _new_book() -> void:
	_commit_forms()
	var books: Array = content.get("books", [])
	var book_id := _unique_id("itm_book_new_", _book_ids())
	books.append({
		"book_id": book_id,
		"title": {"zh": "新书籍", "en": "New Book"},
		"description": {"zh": "", "en": ""},
		"pages": {"zh": ["在这里输入正文。"], "en": ["Write the text here."]},
		"item": {"size_x": 1, "size_y": 2, "stack_max": 1, "load": 0.4, "base_value": 0, "rarity": "COMMON", "hazard": 0, "tags": ["BOOK", "READABLE"]},
		"icon": {"path": "", "region": [0, 0, 32, 32]},
	})
	content["books"] = books
	_mark_dirty()
	_refresh_book_list()
	current_book_index = _archive_index_for_id(book_id)
	_load_book_form()
	_select_book_index(current_book_index)


func _new_item() -> void:
	_commit_forms()
	var items: Array = item_catalog.get("items", [])
	var item_id := _unique_id("itm_object_new_", _book_ids())
	items.append({
		"item_id": item_id,
		"display_name": "新物件",
		"display_name_en": "New Object",
		"item_type": "MATERIAL",
		"size_x": 1,
		"size_y": 1,
		"stack_max": 1,
		"load": 0.1,
		"base_value": 0,
		"rarity": "COMMON",
		"tags": [],
		"hazard": 0,
		"description": "",
		"description_en": "",
		"icon": {"path": "", "region": [0, 0, 32, 32]},
		"region_id": "",
		"placement": {"space_ids": []},
	})
	item_catalog["items"] = items
	_mark_item_catalog_dirty()
	_refresh_book_list()
	current_book_index = _archive_index_for_id(item_id)
	_load_book_form()
	_select_book_index(current_book_index)


func _duplicate_book() -> void:
	_commit_current_book()
	var source := _book_at(current_book_index)
	if source.is_empty():
		return
	var source_kind := _archive_source_at(current_book_index)
	var copy: Dictionary = source.duplicate(true)
	var copy_id := _unique_id(_archive_record_id(source, current_book_index) + "_copy_", _book_ids())
	if source_kind == "BOOK":
		copy["book_id"] = copy_id
		copy["title"] = {"zh": _localized(source.get("title", {}), "zh") + "（副本）", "en": _localized(source.get("title", {}), "en") + " Copy"}
		var books: Array = content.get("books", [])
		books.append(copy)
		content["books"] = books
		_mark_dirty()
	else:
		copy["item_id"] = copy_id
		copy["display_name"] = str(source.get("display_name", "")) + "（副本）"
		copy["display_name_en"] = str(source.get("display_name_en", "")) + " Copy"
		var items: Array = item_catalog.get("items", [])
		items.append(copy)
		item_catalog["items"] = items
		_mark_item_catalog_dirty()
	_refresh_book_list()
	current_book_index = _archive_index_for_id(copy_id)
	_load_book_form()
	_select_book_index(current_book_index)


func _new_chain() -> void:
	_commit_forms()
	var chains: Array = content.get("story_chains", [])
	var chain_id := _unique_id("chain_new_", _chain_ids())
	chains.append({"chain_id": chain_id, "chain_kind": RegionEvents.CHAIN_KIND_MAIN, "title": {"zh": "新剧情链", "en": "New Story Chain"}, "region": "", "summary": "", "events": []})
	content["story_chains"] = chains
	current_chain_index = chains.size() - 1
	current_event_index = -1
	_mark_dirty()
	_refresh_story_tree()
	_load_story_form()
	_select_story_index(current_chain_index, -1)


func _new_event() -> void:
	_commit_forms()
	if current_chain_index < 0:
		_new_chain()
	var chains: Array = content.get("story_chains", [])
	var chain: Dictionary = chains[current_chain_index]
	var events: Array = chain.get("events", [])
	var event_id := _unique_id("evt_new_", _event_ids())
	events.append({
		"event_id": event_id, "title": {"zh": "新事件", "en": "New Event"}, "enabled": true,
		"order": events.size() * 10, "trigger": {"mode": "MANUAL", "space_id": "", "marker_id": "", "phases": [], "time_start": 0, "time_end": 1439, "once": true, "requires_flags": [], "requires_absent_flags": [], "requires_items": []},
		"presentation": {"kind": "NARRATION", "speaker": "", "lines": {"zh": ["在这里输入事件文本。"], "en": ["Write the event text here."]}, "choices": []},
		"actions": [], "next_event_id": "",
	})
	chain["events"] = events
	chains[current_chain_index] = chain
	content["story_chains"] = chains
	current_event_index = events.size() - 1
	_mark_dirty()
	_refresh_story_tree()
	_load_story_form()
	_select_story_index(current_chain_index, current_event_index)


func _duplicate_story() -> void:
	_commit_current_story()
	if current_chain_index < 0:
		return
	var chains: Array = content.get("story_chains", [])
	if current_event_index < 0:
		var copy: Dictionary = chains[current_chain_index].duplicate(true)
		copy["chain_id"] = _unique_id(str(copy.get("chain_id", "chain")) + "_copy_", _chain_ids())
		copy["title"] = {"zh": _localized(copy.get("title", {}), "zh") + "（副本）", "en": _localized(copy.get("title", {}), "en") + " Copy"}
		for event in copy.get("events", []):
			if event is Dictionary:
				event["event_id"] = _unique_id(str(event.get("event_id", "evt")) + "_copy_", _event_ids())
		chains.append(copy)
		current_chain_index = chains.size() - 1
		current_event_index = -1
	else:
		var chain: Dictionary = chains[current_chain_index]
		var events: Array = chain.get("events", [])
		var event_copy: Dictionary = events[current_event_index].duplicate(true)
		event_copy["event_id"] = _unique_id(str(event_copy.get("event_id", "evt")) + "_copy_", _event_ids())
		event_copy["title"] = {"zh": _localized(event_copy.get("title", {}), "zh") + "（副本）", "en": _localized(event_copy.get("title", {}), "en") + " Copy"}
		events.append(event_copy)
		chain["events"] = events
		chains[current_chain_index] = chain
		current_event_index = events.size() - 1
	content["story_chains"] = chains
	_mark_dirty()
	_refresh_story_tree()
	_load_story_form()
	_select_story_index(current_chain_index, current_event_index)


func _request_delete(kind: String) -> void:
	if kind == "BOOK" and _book_at(current_book_index).is_empty():
		return
	if kind == "STORY" and _chain_at(current_chain_index).is_empty():
		return
	pending_delete = kind
	var target_label := ""
	if kind == "BOOK":
		target_label = Locale.pick("书籍", "book") if _archive_source_at(current_book_index) == "BOOK" else Locale.pick("物件", "object")
	else:
		target_label = Locale.pick("事件", "event") if current_event_index >= 0 else Locale.pick("剧情链", "story chain")
	%DeleteConfirm.dialog_text = Locale.pick(
		"将删除当前%s。源文件保存前仍可通过“重新载入”恢复。",
		"The current %s will be deleted. Until you save, Reload can still restore it."
	) % target_label
	%DeleteConfirm.popup_centered()


func _confirm_delete() -> void:
	var deleted_kind := pending_delete
	if pending_delete == "BOOK":
		var source := _archive_source_at(current_book_index)
		var source_index := _archive_source_index_at(current_book_index)
		if source == "BOOK":
			var books: Array = content.get("books", [])
			books.remove_at(source_index)
			content["books"] = books
			_mark_dirty()
		elif source == "ITEM":
			var items: Array = item_catalog.get("items", [])
			items.remove_at(source_index)
			item_catalog["items"] = items
			_mark_item_catalog_dirty()
		_refresh_book_list()
		current_book_index = mini(current_book_index, archive_entries.size() - 1)
		_load_book_form()
	elif pending_delete == "STORY":
		var chains: Array = content.get("story_chains", [])
		if current_event_index >= 0:
			var chain: Dictionary = chains[current_chain_index]
			var events: Array = chain.get("events", [])
			events.remove_at(current_event_index)
			chain["events"] = events
			chains[current_chain_index] = chain
			current_event_index = mini(current_event_index, events.size() - 1)
		else:
			chains.remove_at(current_chain_index)
			current_chain_index = mini(current_chain_index, chains.size() - 1)
			current_event_index = -1
		content["story_chains"] = chains
		_refresh_story_tree()
		_load_story_form()
	pending_delete = ""
	if deleted_kind != "BOOK":
		_mark_dirty()


func _on_field_changed(domain := "CONTENT") -> void:
	if loading_form:
		return
	if domain == "ARCHIVE" and _archive_source_at(current_book_index) == "ITEM":
		_mark_item_catalog_dirty()
	else:
		_mark_dirty()
	_update_book_preview()
	_update_story_preview()
	_refresh_id_hints()


func _wire_form_signals(node: Node, domain: String) -> void:
	for child in node.get_children():
		if child is LineEdit:
			child.text_changed.connect(func(_value: String) -> void: _on_field_changed(domain))
		elif child is TextEdit:
			child.text_changed.connect(func() -> void: _on_field_changed(domain))
		elif child is CheckBox:
			child.toggled.connect(func(_value: bool) -> void: _on_field_changed(domain))
		elif child is SpinBox:
			child.value_changed.connect(func(_value: float) -> void: _on_field_changed(domain))
		elif child is OptionButton:
			child.item_selected.connect(func(_index: int) -> void: _on_field_changed(domain))
		_wire_form_signals(child, domain)


func _update_book_preview() -> void:
	if current_book_index < 0:
		%BookPreview.text = Locale.pick("请选择一个物件或一本书。", "Select an object or book.")
		return
	var title: String = %BookTitleEn.text if Locale.is_english() and not %BookTitleEn.text.is_empty() else %BookTitleZh.text
	var description: String = %BookDescEn.text if Locale.is_english() and not %BookDescEn.text.is_empty() else %BookDescZh.text
	var body: String = %BookPagesEn.text if Locale.is_english() and not %BookPagesEn.text.is_empty() else %BookPagesZh.text
	var pages := _split_pages(body)
	var output := Locale.pick(
		"[font_size=22][b]%s[/b][/font_size]\n[color=#9a9a9a]%s · %s[/color]\n来源区域：%s\n出生地点：%s\n\n%s",
		"[font_size=22][b]%s[/b][/font_size]\n[color=#9a9a9a]%s · %s[/color]\nSource region: %s\nSpawn spaces: %s\n\n%s"
	) % [
		_bb(title), _bb(%BookId.text), _bb(%ItemType.text), _bb(%BookRegionId.text),
		_bb(%BookSpaceIds.text), _bb(description),
	]
	for index in range(pages.size()):
		output += Locale.pick("\n\n[color=#b9975b]第 %d 页[/color]\n%s", "\n\n[color=#b9975b]Page %d[/color]\n%s") % [index + 1, _bb(str(pages[index]))]
	%BookPreview.text = output


func _update_story_preview() -> void:
	if current_chain_index < 0:
		%StoryPreview.text = Locale.pick("请选择剧情链。", "Select a story chain.")
		return
	if current_event_index < 0:
		var chain_title: String = %ChainTitleEn.text if Locale.is_english() and not %ChainTitleEn.text.is_empty() else %ChainTitleZh.text
		%StoryPreview.text = Locale.pick("[font_size=22][b]%s[/b][/font_size]\n\n区域：%s\n\n%s", "[font_size=22][b]%s[/b][/font_size]\n\nRegion: %s\n\n%s") % [_bb(chain_title), _bb(%ChainRegion.text), _bb(%ChainSummary.text)]
		return
	var trigger_mode := _selected_trigger_mode()
	var event_title: String = %EventTitleEn.text if Locale.is_english() and not %EventTitleEn.text.is_empty() else %EventTitleZh.text
	var event_lines: String = %EventLinesEn.text if Locale.is_english() and not %EventLinesEn.text.is_empty() else %EventLinesZh.text
	var output := "[font_size=22][b]%s[/b][/font_size]\n[color=#9a9a9a]%s[/color]\n\n" % [_bb(event_title), _bb(%EventId.text)]
	output += Locale.pick(
		"[b]触发[/b]\n%s · %s · %s\n阶段：%s　时间：%d—%d\n前置旗标：%s\n缺席旗标：%s\n需要物品：%s\n\n",
		"[b]Trigger[/b]\n%s · %s · %s\nPhases: %s  Time: %d-%d\nRequired flags: %s\nAbsent flags: %s\nRequired items: %s\n\n"
	) % [
		_trigger_mode_label(trigger_mode), _bb(%EventSpaceId.text), _bb(%EventMarkerId.text),
		_bb(%EventPhases.text), int(%EventTimeStart.value), int(%EventTimeEnd.value),
		_bb(%EventRequiredFlags.text), _bb(%EventAbsentFlags.text), _bb(%EventRequiredItems.text)]
	if not %EventSpeaker.text.is_empty():
		output += "[color=#b9975b]%s[/color]\n" % _bb(%EventSpeaker.text)
	for index in range(_split_pages(event_lines).size()):
		output += "%s%s" % ["\n---\n" if index > 0 else "", _bb(str(_split_pages(event_lines)[index]))]
	if not %EventChoices.text.strip_edges().is_empty():
		output += Locale.pick("\n\n[b]玩家选择[/b]\n", "\n\n[b]Player Choices[/b]\n") + _bb(%EventChoices.text)
	if not %EventActions.text.strip_edges().is_empty():
		output += Locale.pick("\n\n[b]完成结果[/b]\n", "\n\n[b]Results[/b]\n") + _bb(%EventActions.text)
	%StoryPreview.text = output


func _render_validation(issues: Array[Dictionary]) -> void:
	if issues.is_empty():
		%ValidationReport.text = Locale.pick(
			"[color=#78c878][font_size=22]校验通过[/font_size][/color]\n\n没有发现重复 ID、断开的引用或非法条件。",
			"[color=#78c878][font_size=22]Validation passed[/font_size][/color]\n\nNo duplicate IDs, broken references, or invalid conditions were found."
		)
		return
	var errors := 0
	var warnings := 0
	var text := ""
	for issue in issues:
		var severity := str(issue.get("severity", "WARNING"))
		if severity == "ERROR":
			errors += 1
		else:
			warnings += 1
		var color := "#d86b6b" if severity == "ERROR" else "#d0aa65"
		var severity_label := Locale.pick(severity, "Error" if severity == "ERROR" else "Warning")
		text += "[color=%s][b]%s[/b][/color]  %s\n%s\n\n" % [color, severity_label, _bb(str(issue.get("path", ""))), _bb(Locale.message(str(issue.get("message", ""))))]
	%ValidationReport.text = Locale.pick("错误 %d　警告 %d\n\n%s", "Errors %d  Warnings %d\n\n%s") % [errors, warnings, text]


func _set_event_fields_editable(enabled: bool) -> void:
	for node in [%EventId, %EventTitleZh, %EventTitleEn, %EventOrder, %TriggerMode, %EventSpaceId, %EventMarkerId, %EventTriggerRegionId, %EventChance, %EventPhases, %EventTimeStart, %EventTimeEnd, %EventRequiredFlags, %EventAbsentFlags, %EventRequiredItems, %EventNextId, %EventSpeaker, %EventLinesZh, %EventLinesEn, %EventChoices, %EventActions]:
		if node is LineEdit or node is TextEdit or node is SpinBox:
			node.editable = enabled
		elif node is OptionButton:
			node.disabled = not enabled
		node.mouse_filter = Control.MOUSE_FILTER_STOP if enabled else Control.MOUSE_FILTER_IGNORE
	%EventEnabled.disabled = not enabled
	%EventOnce.disabled = not enabled


func _clear_event_fields() -> void:
	for field in [%EventId, %EventTitleZh, %EventTitleEn, %EventSpaceId, %EventMarkerId, %EventTriggerRegionId, %EventPhases, %EventRequiredFlags, %EventAbsentFlags, %EventRequiredItems, %EventNextId, %EventSpeaker, %EventLinesZh, %EventLinesEn, %EventChoices, %EventActions]:
		field.text = ""
	%EventEnabled.button_pressed = false
	%EventOnce.button_pressed = true
	%EventOrder.value = 0
	%EventTimeStart.value = 0
	%EventTimeEnd.value = 1439
	%EventChance.value = 10.0
	_select_trigger_mode("MANUAL")
	_update_trigger_field_visibility()


func _parse_choices(text: String) -> Array:
	var result: Array = []
	for raw_line in text.split("\n", false):
		var line := raw_line.strip_edges()
		if line.is_empty() or line.begins_with("#"):
			continue
		var parts := line.split("|", true)
		if parts.is_empty() or str(parts[0]).strip_edges().is_empty():
			continue
		var choice := {"id": str(parts[0]).strip_edges(), "text": {"zh": _part(parts, 1), "en": _part(parts, 2)}, "actions": []}
		var next_id := _part(parts, 3)
		if not next_id.is_empty():
			choice["next_event_id"] = next_id
		var flag := _part(parts, 4)
		if not flag.is_empty():
			choice["actions"].append({"type": "SET_FLAG", "flag": flag, "value": true})
		result.append(choice)
	return result


func _choices_to_text(choices: Array) -> String:
	var lines: PackedStringArray = []
	for raw_choice in choices:
		if not raw_choice is Dictionary:
			continue
		var choice: Dictionary = raw_choice
		var flag := ""
		for action in choice.get("actions", []):
			if action is Dictionary and str(action.get("type", "")) == "SET_FLAG":
				flag = str(action.get("flag", ""))
				break
		lines.append("%s | %s | %s | %s | %s" % [str(choice.get("id", "")), _localized(choice.get("text", {}), "zh"), _localized(choice.get("text", {}), "en"), str(choice.get("next_event_id", "")), flag])
	return "\n".join(lines)


func _parse_actions(text: String) -> Array:
	var result: Array = []
	for raw_line in text.split("\n", false):
		var line := raw_line.strip_edges()
		if line.is_empty() or line.begins_with("#"):
			continue
		var parts := line.split("|", true)
		var action_type := _part(parts, 0).to_upper()
		match action_type:
			"SET_FLAG": result.append({"type": action_type, "flag": _part(parts, 1), "value": _parse_scalar(_part(parts, 2))})
			"CLEAR_FLAG": result.append({"type": action_type, "flag": _part(parts, 1)})
			"GIVE_ITEM", "REMOVE_ITEM": result.append({"type": action_type, "item_id": _part(parts, 1), "quantity": maxi(1, int(_part(parts, 2)))})
			"ADVANCE_TIME": result.append({"type": action_type, "action_id": _part(parts, 1), "units": maxi(1, int(_part(parts, 2)))})
			"CHANGE_SURVIVAL": result.append({"type": action_type, "field": _part(parts, 1), "delta": float(_part(parts, 2))})
			"SHOW_MESSAGE": result.append({"type": action_type, "message": {"zh": _part(parts, 1), "en": _part(parts, 2)}})
			"REQUEST": result.append({"type": action_type, "request_id": _part(parts, 1), "target_id": _part(parts, 2)})
			"COMPLETE_CHAIN": result.append({"type": action_type, "chain_id": _part(parts, 1)})
			_: result.append({"type": action_type})
	return result


func _actions_to_text(actions: Array) -> String:
	var lines: PackedStringArray = []
	for raw_action in actions:
		if not raw_action is Dictionary:
			continue
		var action: Dictionary = raw_action
		match str(action.get("type", "")):
			"SET_FLAG": lines.append("SET_FLAG | %s | %s" % [str(action.get("flag", "")), str(action.get("value", true))])
			"CLEAR_FLAG": lines.append("CLEAR_FLAG | %s" % str(action.get("flag", "")))
			"GIVE_ITEM", "REMOVE_ITEM": lines.append("%s | %s | %d" % [str(action.get("type", "")), str(action.get("item_id", "")), int(action.get("quantity", 1))])
			"ADVANCE_TIME": lines.append("ADVANCE_TIME | %s | %d" % [str(action.get("action_id", "EVENT")), int(action.get("units", 1))])
			"CHANGE_SURVIVAL": lines.append("CHANGE_SURVIVAL | %s | %s" % [str(action.get("field", "")), str(action.get("delta", 0))])
			"SHOW_MESSAGE": lines.append("SHOW_MESSAGE | %s | %s" % [_localized(action.get("message", {}), "zh"), _localized(action.get("message", {}), "en")])
			"REQUEST": lines.append("REQUEST | %s | %s" % [str(action.get("request_id", "")), str(action.get("target_id", ""))])
			"COMPLETE_CHAIN": lines.append("COMPLETE_CHAIN | %s" % str(action.get("chain_id", "")))
			_: lines.append(str(action.get("type", "")))
	return "\n".join(lines)


func _parse_required_items(text: String) -> Array:
	var result: Array = []
	for token in text.split(",", false):
		var parts := token.strip_edges().split(":", true)
		var item_id := _part(parts, 0)
		if not item_id.is_empty():
			result.append({"item_id": item_id, "quantity": maxi(1, int(_part(parts, 1)))})
	return result


func _required_items_to_text(items: Array) -> String:
	var result: PackedStringArray = []
	for raw_item in items:
		if raw_item is Dictionary:
			result.append("%s:%d" % [str(raw_item.get("item_id", "")), int(raw_item.get("quantity", 1))])
	return ", ".join(result)


func _split_pages(text: String) -> Array[String]:
	var result: Array[String] = []
	for page in text.replace("\r\n", "\n").split(PAGE_DIVIDER, false):
		var cleaned := str(page).strip_edges()
		if not cleaned.is_empty():
			result.append(cleaned)
	return result


func _join_pages(pages: Array) -> String:
	var values: PackedStringArray = []
	for page in pages:
		values.append(str(page))
	return PAGE_DIVIDER.join(values)


func _csv(text: String, upper := false) -> Array[String]:
	var result: Array[String] = []
	for token in text.split(",", false):
		var value := token.strip_edges()
		if upper:
			value = value.to_upper()
		if not value.is_empty() and value not in result:
			result.append(value)
	return result


func _parse_region(text: String) -> Array[int]:
	var result: Array[int] = []
	for token in text.split(",", false):
		result.append(int(token.strip_edges()))
	while result.size() < 4:
		result.append(0 if result.size() < 2 else 32)
	result.resize(4)
	return result


func _region_to_text(region: Array) -> String:
	var values: PackedStringArray = []
	for value in region:
		values.append(str(int(value)))
	return ",".join(values)


func _icon_from_form() -> Dictionary:
	var icon := {"path": %BookIconPath.text.strip_edges()}
	if not %BookIconRegion.text.strip_edges().is_empty():
		icon["region"] = _parse_region(%BookIconRegion.text)
	return icon


func _selected_trigger_mode() -> String:
	if %TriggerMode.selected < 0:
		return "MANUAL"
	return str(%TriggerMode.get_item_metadata(%TriggerMode.selected))


func _select_trigger_mode(mode: String) -> void:
	for index in range(%TriggerMode.item_count):
		if str(%TriggerMode.get_item_metadata(index)) == mode:
			%TriggerMode.select(index)
			return
	%TriggerMode.select(0)


func _trigger_mode_label(mode: String) -> String:
	match mode:
		"SPACE_ENTERED": return Locale.pick("进入区域", "Enter Space")
		"ENTER_MARKER": return Locale.pick("进入地图挂点", "Enter Map Marker")
		"WORLD_STATE_CHANGED": return Locale.pick("世界状态变化", "World State Changed")
		"REGION_RANDOM": return Locale.pick("区域随机（进入地点）", "Region Random (on entering space)")
		_: return Locale.pick("手动/由场景调用", "Manual / Scene Call")


func _update_trigger_field_visibility() -> void:
	var mode := _selected_trigger_mode()
	var is_marker := mode == "ENTER_MARKER"
	var is_random := mode == "REGION_RANDOM"
	var is_space := mode in ["SPACE_ENTERED", "ENTER_MARKER", "REGION_RANDOM"]
	%EventSpaceIdLabel.visible = is_space
	%EventSpaceId.visible = is_space
	%EventMarkerIdLabel.visible = is_marker
	%EventMarkerId.visible = is_marker
	%EventTriggerRegionLabel.visible = is_random
	%EventTriggerRegionId.visible = is_random
	%EventChanceLabel.visible = is_random
	%EventChance.visible = is_random
	if is_random and %EventTriggerRegionId.text.strip_edges().is_empty() and current_chain_index >= 0:
		var chain := _chain_at(current_chain_index)
		%EventTriggerRegionId.text = str(chain.get("region", ""))


func _set_status(message: String, is_error: bool) -> void:
	_status_source = message
	_status_is_error = is_error
	%StatusLabel.text = Locale.message(message)
	%StatusLabel.modulate = Color("e08585") if is_error else Color("a9c58c")


func _mark_dirty() -> void:
	dirty = true
	_update_dirty_label()


func _mark_item_catalog_dirty() -> void:
	_item_catalog_dirty = true
	_update_dirty_label()


func _on_child_dirtiness_changed() -> void:
	_tune_dirty = _tune_panel.is_dirty()
	_rules_dirty = _rules_panel.is_dirty()
	_region_dirty = _region_panel.is_dirty()
	_character_dirty = _character_panel.is_dirty()
	_update_dirty_label()


func _has_unsaved_changes() -> bool:
	return dirty or _item_catalog_dirty or _tune_dirty or _rules_dirty or _region_dirty or _character_dirty


func _update_dirty_label() -> void:
	var parts: PackedStringArray = []
	if dirty:
		parts.append(Locale.pick("剧情内容", "story content"))
	if _item_catalog_dirty:
		parts.append(Locale.pick("物件目录", "object catalog"))
	if _tune_dirty:
		parts.append(Locale.pick("数值", "tuning"))
	if _rules_dirty:
		parts.append(Locale.pick("规则", "rules"))
	if _region_dirty:
		parts.append(Locale.pick("区域", "regions"))
	if _character_dirty:
		parts.append(Locale.pick("角色", "characters"))
	if parts.is_empty():
		%DirtyLabel.text = Locale.pick("已同步", "Synchronized")
		%DirtyLabel.modulate = Color("8ca982")
	else:
		%DirtyLabel.text = Locale.pick("● 未保存：%s", "● Unsaved: %s") % ", ".join(parts)
		%DirtyLabel.modulate = Color("d8a65d")


func _scan_filesystem() -> void:
	# Looked up at runtime: a literal EditorInterface reference fails to parse in
	# exported (non-editor) builds of this standalone app.
	if Engine.is_editor_hint() and Engine.has_singleton("EditorInterface"):
		var filesystem = Engine.get_singleton("EditorInterface").get_resource_filesystem()
		if filesystem != null:
			filesystem.scan_sources()


func _has_errors(issues: Array[Dictionary]) -> bool:
	for issue in issues:
		if str(issue.get("severity", "")) == "ERROR":
			return true
	return false


func _book_at(index: int) -> Dictionary:
	if index < 0 or index >= archive_entries.size():
		return {}
	var source := _archive_source_at(index)
	var source_index := _archive_source_index_at(index)
	var records: Array = content.get("books", []) if source == "BOOK" else item_catalog.get("items", [])
	return records[source_index] if source_index >= 0 and source_index < records.size() and records[source_index] is Dictionary else {}


func _rebuild_archive_entries() -> void:
	archive_entries.clear()
	var authored_ids: Dictionary = {}
	var books: Array = content.get("books", [])
	for index in range(books.size()):
		if books[index] is Dictionary:
			authored_ids[str(books[index].get("book_id", ""))] = true
			archive_entries.append({"source": "BOOK", "index": index})
	var items: Array = item_catalog.get("items", [])
	for index in range(items.size()):
		if not items[index] is Dictionary:
			continue
		# Authored books override their legacy item-catalog definition at runtime.
		if authored_ids.has(str(items[index].get("item_id", ""))):
			continue
		archive_entries.append({"source": "ITEM", "index": index})
	archive_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return _archive_ref_id(a).naturalnocasecmp_to(_archive_ref_id(b)) < 0
	)


func _archive_ref_id(ref: Dictionary) -> String:
	var source := str(ref.get("source", ""))
	var source_index := int(ref.get("index", -1))
	var records: Array = content.get("books", []) if source == "BOOK" else item_catalog.get("items", [])
	if source_index < 0 or source_index >= records.size() or not records[source_index] is Dictionary:
		return ""
	return str(records[source_index].get("book_id", "")) if source == "BOOK" else str(records[source_index].get("item_id", ""))


func _archive_source_at(index: int) -> String:
	return str(archive_entries[index].get("source", "")) if index >= 0 and index < archive_entries.size() else ""


func _archive_source_index_at(index: int) -> int:
	return int(archive_entries[index].get("index", -1)) if index >= 0 and index < archive_entries.size() else -1


func _archive_record_id(record: Dictionary, archive_index: int) -> String:
	return str(record.get("book_id", "")) if _archive_source_at(archive_index) == "BOOK" else str(record.get("item_id", ""))


func _archive_record_title(record: Dictionary, archive_index: int, locale: String) -> String:
	if _archive_source_at(archive_index) == "BOOK":
		return _localized(record.get("title", {}), locale)
	return str(record.get("display_name_en", "")) if locale == "en" else str(record.get("display_name", ""))


func _archive_record_description(record: Dictionary, archive_index: int, locale: String) -> String:
	if _archive_source_at(archive_index) == "BOOK":
		return _localized(record.get("description", {}), locale)
	return str(record.get("description_en", "")) if locale == "en" else str(record.get("description", ""))


func _archive_record_type(record: Dictionary, archive_index: int) -> String:
	return "BOOK" if _archive_source_at(archive_index) == "BOOK" else str(record.get("item_type", "ITEM"))


func _archive_index_for_id(record_id: String) -> int:
	for index in range(archive_entries.size()):
		if _archive_ref_id(archive_entries[index]) == record_id:
			return index
	return -1


func _scanned_spawn_spaces(item_id: String) -> Array[String]:
	var result: Array[String] = []
	for raw_pickup in world_index.get("scene_pickups", []):
		if raw_pickup is Dictionary and str(raw_pickup.get("item_id", "")) == item_id:
			var space_id := str(raw_pickup.get("space_id", ""))
			if not space_id.is_empty() and space_id not in result:
				result.append(space_id)
	result.sort()
	return result


func _scan_archive_placements() -> void:
	_ensure_world_scan()
	_load_book_form()


func _on_main_tab_changed(tab_index: int) -> void:
	var scan_tabs := [
		%MainTabs.get_tab_idx_from_control(_region_panel),
		%MainTabs.get_tab_idx_from_control(_character_panel),
		%MainTabs.get_tab_idx_from_control(_roster_panel),
		%MainTabs.get_tab_idx_from_control(_space_panel),
	]
	if tab_index in scan_tabs:
		_ensure_world_scan()


func _ensure_world_scan() -> void:
	if _world_scan_loaded:
		return
	_world_scan_loaded = true
	_refresh_reference_index()
	_refresh_world_panels()
	WorldIndex.clear_scene_text_cache()
	_set_status("地图出生地点与角色挂点已按需扫描；大型场景文本缓存已释放。", false)


func _set_reading_fields_visible(visible: bool) -> void:
	%BookPagesZhLabel.visible = visible
	%BookPagesZh.visible = visible
	%BookPagesEnLabel.visible = visible
	%BookPagesEn.visible = visible


func _chain_at(index: int) -> Dictionary:
	var chains: Array = content.get("story_chains", [])
	return chains[index] if index >= 0 and index < chains.size() and chains[index] is Dictionary else {}


func _event_at(chain_index: int, event_index: int) -> Dictionary:
	var chain := _chain_at(chain_index)
	var events: Array = chain.get("events", [])
	return events[event_index] if event_index >= 0 and event_index < events.size() and events[event_index] is Dictionary else {}


func _current_book_id() -> String:
	var record := _book_at(current_book_index)
	return _archive_record_id(record, current_book_index) if not record.is_empty() else ""


func _current_story_id() -> String:
	var event := _event_at(current_chain_index, current_event_index)
	return str(event.get("event_id", "")) if not event.is_empty() else str(_chain_at(current_chain_index).get("chain_id", ""))


func _book_ids() -> Dictionary:
	var result := {}
	for book in content.get("books", []):
		if book is Dictionary:
			result[str(book.get("book_id", ""))] = true
	for item in item_catalog.get("items", []):
		if item is Dictionary:
			result[str(item.get("item_id", ""))] = true
	return result


func _chain_ids() -> Dictionary:
	var result := {}
	for chain in content.get("story_chains", []):
		if chain is Dictionary:
			result[str(chain.get("chain_id", ""))] = true
	return result


func _event_ids() -> Dictionary:
	var result := {}
	for chain in content.get("story_chains", []):
		if chain is Dictionary:
			for event in chain.get("events", []):
				if event is Dictionary:
					result[str(event.get("event_id", ""))] = true
	return result


func _unique_id(prefix: String, existing: Dictionary) -> String:
	var index := 1
	var candidate := "%s%03d" % [prefix, index]
	while existing.has(candidate):
		index += 1
		candidate = "%s%03d" % [prefix, index]
	return candidate


func _select_book_index(book_index: int) -> void:
	for list_index in range(book_visible_indices.size()):
		if book_visible_indices[list_index] == book_index:
			%BookList.select(list_index)
			return


func _select_story_index(chain_index: int, event_index: int) -> void:
	var was_loading := loading_form
	loading_form = true
	_select_story_row(chain_index, event_index)
	loading_form = was_loading


func _select_story_row(chain_index: int, event_index: int) -> void:
	var item: TreeItem = %StoryTree.get_root().get_first_child() if %StoryTree.get_root() != null else null
	while item != null:
		var meta = item.get_metadata(0)
		if meta is Dictionary and int(meta.get("chain", -1)) == chain_index and int(meta.get("event", -1)) == event_index:
			item.select(0)
			return
		var child: TreeItem = item.get_first_child()
		while child != null:
			var child_meta = child.get_metadata(0)
			if child_meta is Dictionary and int(child_meta.get("chain", -1)) == chain_index and int(child_meta.get("event", -1)) == event_index:
				child.select(0)
				return
			child = child.get_next()
		item = item.get_next()


func _localized(value, locale: String) -> String:
	if value is Dictionary:
		return str(value.get(locale, value.get("zh", value.get("en", ""))))
	return str(value)


func _part(parts: PackedStringArray, index: int) -> String:
	return str(parts[index]).strip_edges() if index >= 0 and index < parts.size() else ""


func _parse_scalar(text: String):
	var value := text.strip_edges()
	if value.to_lower() == "true":
		return true
	if value.to_lower() == "false":
		return false
	if value.is_valid_int():
		return int(value)
	if value.is_valid_float():
		return float(value)
	return value


func _bb(text: String) -> String:
	return text.replace("[", "[lb]")


func _process(_delta: float) -> void:
	# Skip while the plugin's main-screen tab is hidden: no need to poll file times every editor frame.
	if not Engine.is_editor_hint() or _ignore_external_change or not is_visible_in_tree():
		return
	var changed_files := _external_changed_files()
	if changed_files.is_empty():
		return
	if _has_unsaved_changes():
		%FileSyncBanner.visible = true
		%FileSyncLabel.text = Locale.pick("磁盘上的源文件已更新：%s。当前面板仍有未保存修改。", "Source files changed on disk: %s. This panel still has unsaved edits.") % _short_file_list(changed_files)
		return
	_reload_from_disk()
	_set_status("检测到源文件在外部被修改，已自动重新载入。", false)


func _external_changed_files() -> Array[String]:
	var changed: Array[String] = []
	var disk_mtime := Store.get_authoring_modified_time()
	if disk_mtime > 0 and disk_mtime != _loaded_mtime:
		changed.append(Store.AUTHORING_PATH)
	var item_catalog_mtime := Store.get_item_catalog_modified_time()
	if item_catalog_mtime > 0 and item_catalog_mtime != _loaded_item_catalog_mtime:
		changed.append(Store.ITEM_CATALOG_PATH)
	for file_path in _tune_panel.check_external_changes():
		if file_path not in changed:
			changed.append(file_path)
	if _rules_panel.check_external_change():
		var rules_path: String = _rules_panel.get_current_path()
		if not rules_path.is_empty() and rules_path not in changed:
			changed.append(rules_path)
	return changed


func _short_file_list(paths: Array[String]) -> String:
	var names: PackedStringArray = []
	for path in paths:
		names.append(path.get_file())
	return ", ".join(names)


func _collect_all_issues() -> Array[Dictionary]:
	var issues := Store.validate(content, item_catalog)
	for issue in _tune_panel.validate():
		issues.append(issue)
	for issue in _rules_panel.validate():
		issues.append(issue)
	return issues


func _save_all_sources() -> bool:
	if dirty or _region_dirty or _character_dirty:
		var authoring_result := Store.save_authoring(content)
		if not bool(authoring_result.get("ok", false)):
			_set_status("剧情保存失败：" + str(authoring_result.get("error", "未知错误")), true)
			return false
	if _item_catalog_dirty:
		var item_result := Store.save_item_catalog(item_catalog)
		if not bool(item_result.get("ok", false)):
			_set_status("物件目录保存失败：" + str(item_result.get("error", "未知错误")), true)
			return false
	if _tune_dirty:
		for result in _tune_panel.save_all():
			if not bool(result.get("ok", false)):
				_set_status("数值保存失败（%s）：%s" % [str(result.get("path", "")), str(result.get("error", "未知错误"))], true)
				return false
	if _rules_dirty:
		for result in _rules_panel.save_all():
			if not bool(result.get("ok", false)):
				_set_status("规则保存失败（%s）：%s" % [str(result.get("path", "")), str(result.get("error", "未知错误"))], true)
				return false
	return true


func _request_reload() -> void:
	if _has_unsaved_changes():
		_pending_reload = true
		%ReloadConfirm.popup_centered()
		return
	_reload_from_disk()


func _reload_from_disk() -> void:
	_pending_reload = false
	_load_content()
	_tune_panel.reload_all()
	_rules_panel.reload_all()
	_tune_dirty = false
	_rules_dirty = false
	_item_catalog_dirty = false
	_region_dirty = false
	_character_dirty = false
	_region_dirty = false
	_character_dirty = false
	_update_dirty_label()


func _dismiss_external_change() -> void:
	_ignore_external_change = true
	_loaded_mtime = Store.get_authoring_modified_time()
	_loaded_item_catalog_mtime = Store.get_item_catalog_modified_time()
	for file_path in _tune_panel.get_loaded_mtimes():
		# Keep ignored state until manual reload.
		pass
	%FileSyncBanner.visible = false
	_set_status("已暂时忽略磁盘更新；若要重新同步，请点“重新载入”。", false)


func _refresh_reference_index() -> void:
	reference_index = Store.build_reference_index(content, item_catalog, _world_scan_loaded)


func _refresh_world_panels() -> void:
	world_index = WorldIndex.build(content, item_catalog, _world_scan_loaded)
	_region_panel.bind_content(content, world_index)
	_character_panel.bind_content(content, world_index)
	_roster_panel.bind_world_index(world_index)
	_space_panel.bind_world_index(world_index)


func _on_region_navigate_requested(action: String, payload: Dictionary) -> void:
	match action:
		"event":
			navigate_to_event(str(payload.get("event_id", "")))
		"character":
			navigate_to_character(str(payload.get("entry_id", "")))
		"space":
			navigate_to_space(str(payload.get("space_id", "")))
		"region_characters":
			navigate_to_region_characters(str(payload.get("region_id", "")))


func _on_region_event_requested(kind: String, region_id: String) -> void:
	if region_id.is_empty():
		return
	_commit_forms()
	var created: Dictionary = RegionEvents.create_region_event(content, region_id, kind)
	if created.is_empty():
		_set_status("无法创建区域事件。", true)
		return
	current_chain_index = int(created.get("chain_index", -1))
	current_event_index = int(created.get("event_index", -1))
	_mark_dirty()
	_refresh_reference_index()
	_refresh_world_panels()
	# Switch by page node instead of relying on a fragile hard-coded tab index.
	# A stale search can hide the event that has just been created, which makes
	# the button appear to do nothing even though the data was appended.
	_open_story_editor()
	%StorySearch.clear()
	_refresh_story_tree()
	_load_story_form()
	_select_story_index(current_chain_index, current_event_index)
	_set_status("已创建%s，请填写标题、挂点或概率后保存。" % ("地点事件" if kind == RegionEvents.CHAIN_KIND_LOCATION else "随机事件"), false)


func _open_story_editor() -> void:
	var story_page: Control = %剧情链与事件
	var tab_index: int = %MainTabs.get_tab_idx_from_control(story_page)
	if tab_index >= 0:
		%MainTabs.current_tab = tab_index
	story_page.show()


func navigate_to_event(event_id: String) -> void:
	if event_id.is_empty():
		return
	_commit_forms()
	%MainTabs.current_tab = 1
	for chain_index in range(content.get("story_chains", []).size()):
		var chain: Dictionary = content.get("story_chains", [])[chain_index]
		for event_index in range(chain.get("events", []).size()):
			var event: Dictionary = chain.get("events", [])[event_index]
			if str(event.get("event_id", "")) == event_id:
				loading_form = true
				current_chain_index = chain_index
				current_event_index = event_index
				_refresh_story_tree()
				loading_form = false
				_load_story_form()
				_select_story_index(chain_index, event_index)
				return


func navigate_to_character(entry_id: String) -> void:
	if entry_id.is_empty():
		return
	_commit_forms()
	%MainTabs.current_tab = 6
	_character_panel.select_entry(entry_id)


func navigate_to_space(space_id: String) -> void:
	if space_id.is_empty():
		return
	%MainTabs.current_tab = 8
	_space_panel.focus_space(space_id)


func navigate_to_region_characters(region_id: String) -> void:
	if region_id.is_empty():
		return
	%MainTabs.current_tab = 7
	_roster_panel.set_region_filter(region_id)


func _open_scene_in_editor(scene_path: String) -> void:
	if scene_path.is_empty() or not Engine.is_editor_hint() or not Engine.has_singleton("EditorInterface"):
		return
	Engine.get_singleton("EditorInterface").open_scene_from_path(scene_path)


func _open_flag_picker() -> void:
	var flags: Array = []
	for flag in reference_index.get("known_flags", []):
		flags.append(str(flag))
	_open_picker("flag", flags, func(value: String) -> void: _insert_action_line("SET_FLAG | %s | true" % value))


func _open_item_picker() -> void:
	_open_picker("item", reference_index.get("items", []), func(value: String) -> void: _insert_action_line("GIVE_ITEM | %s | 1" % value))


func _open_combat_picker() -> void:
	_open_picker("combat", reference_index.get("combat_targets", []), func(value: String) -> void: _insert_action_line("REQUEST | START_COMBAT | %s" % value))


func _insert_action_line(line: String) -> void:
	var current: String = %EventActions.text.strip_edges()
	%EventActions.text = current + ("\n" if not current.is_empty() else "") + line


func _on_region_selected_for_characters(region_id: String) -> void:
	_character_panel.set_region_filter(region_id)


func _open_book_region_picker() -> void:
	_open_picker("region", reference_index.get("regions", []), func(value: String) -> void: %BookRegionId.text = value, %PickBookRegionButton)


func _open_book_space_picker() -> void:
	var region_id: String = %BookRegionId.text.strip_edges()
	var items: Array = []
	for space_entry in reference_index.get("spaces", []):
		if not space_entry is Dictionary:
			continue
		if region_id.is_empty() or str(space_entry.get("region", "")) == region_id:
			items.append(space_entry)
	_open_picker("space", items, func(value: String) -> void:
		var current: Array[String] = _csv(%BookSpaceIds.text)
		if value not in current:
			current.append(value)
		%BookSpaceIds.text = ", ".join(PackedStringArray(current))
	, %PickBookSpaceButton)


func _refresh_catalog_tree() -> void:
	%CatalogTree.clear()
	var root: TreeItem = %CatalogTree.create_item()
	var query: String = %CatalogSearch.text.strip_edges().to_lower()
	_add_catalog_group(root, Locale.pick("剧情链", "Story Chains"), reference_index.get("chains", []), query, "chain")
	_add_catalog_group(root, Locale.pick("事件", "Events"), reference_index.get("events", []), query, "event")
	_add_catalog_group(root, Locale.pick("书籍", "Books"), reference_index.get("books", []), query, "book")
	_add_catalog_group(root, Locale.pick("地点", "Spaces"), reference_index.get("spaces", []), query, "space")
	_add_catalog_group(root, Locale.pick("地图挂点", "Map Markers"), reference_index.get("markers", []), query, "marker")
	_add_catalog_group(root, Locale.pick("物品", "Items"), reference_index.get("items", []), query, "item")
	_add_catalog_group(root, Locale.pick("区域代号", "Region IDs"), _region_catalog_entries(), query, "region")


func _region_catalog_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for region in reference_index.get("regions", []):
		entries.append({"region": str(region)})
	return entries


func _add_catalog_group(root: TreeItem, title: String, entries: Array, query: String, kind: String) -> void:
	var visible: Array[Dictionary] = []
	for raw_entry in entries:
		if not raw_entry is Dictionary:
			continue
		var entry: Dictionary = raw_entry
		if not query.is_empty() and query not in _catalog_haystack(entry, kind).to_lower():
			continue
		visible.append(entry)
	if visible.is_empty():
		return
	var group: TreeItem = %CatalogTree.create_item(root)
	group.set_text(0, Locale.pick("%s（%d）", "%s (%d)") % [title, visible.size()])
	group.set_metadata(0, {"kind": "GROUP", "title": title})
	for entry in visible:
		var item: TreeItem = %CatalogTree.create_item(group)
		item.set_text(0, _catalog_label(entry, kind))
		item.set_metadata(0, {"kind": kind, "entry": entry})
	group.set_collapsed(false)


func _catalog_haystack(entry: Dictionary, kind: String) -> String:
	match kind:
		"chain": return "%s %s %s" % [entry.get("chain_id", ""), entry.get("title", ""), entry.get("region", "")]
		"event": return "%s %s %s %s %s" % [entry.get("event_id", ""), entry.get("title", ""), entry.get("chain_id", ""), entry.get("space_id", ""), entry.get("marker_id", "")]
		"book": return "%s %s" % [entry.get("book_id", ""), entry.get("title", "")]
		"space": return "%s %s %s %s" % [entry.get("space_id", ""), entry.get("title", ""), entry.get("region", ""), entry.get("kind", "")]
		"marker": return "%s %s %s" % [entry.get("marker_id", ""), entry.get("space_id", ""), entry.get("scene", "")]
		"item": return "%s %s" % [entry.get("item_id", ""), entry.get("name", "")]
		"region": return str(entry.get("region", ""))
		_: return JSON.stringify(entry)


func _catalog_label(entry: Dictionary, kind: String) -> String:
	match kind:
		"chain": return "%s · %s" % [entry.get("chain_id", ""), entry.get("title", "")]
		"event": return "%s · %s" % [entry.get("event_id", ""), entry.get("title", "")]
		"book": return "%s · %s" % [entry.get("book_id", ""), entry.get("title", "")]
		"space": return "%s · %s" % [entry.get("space_id", ""), entry.get("title", "")]
		"marker": return "%s @ %s" % [entry.get("marker_id", ""), entry.get("space_id", "")]
		"item": return "%s · %s" % [entry.get("item_id", ""), entry.get("name", "")]
		"region": return str(entry.get("region", ""))
		_: return str(entry)


func _on_catalog_selected() -> void:
	var selected: TreeItem = %CatalogTree.get_selected()
	if selected == null:
		return
	var meta = selected.get_metadata(0)
	if not meta is Dictionary:
		return
	if str(meta.get("kind", "")) == "GROUP":
		%CatalogDetail.text = Locale.pick("展开分组查看条目。双击条目可复制 ID。", "Expand a group to inspect entries. Double-click an entry to copy its ID.")
		return
	%CatalogDetail.text = _catalog_detail_text(meta)


func _on_catalog_activated() -> void:
	var selected: TreeItem = %CatalogTree.get_selected()
	if selected == null:
		return
	var meta = selected.get_metadata(0)
	if not meta is Dictionary or str(meta.get("kind", "")) == "GROUP":
		return
	var copy_id: String = _catalog_copy_id(meta)
	if copy_id.is_empty():
		return
	DisplayServer.clipboard_set(copy_id)
	_set_status("已复制 ID：%s" % copy_id, false)


func _catalog_detail_text(meta: Dictionary) -> String:
	var kind := str(meta.get("kind", ""))
	var entry: Dictionary = meta.get("entry", {})
	match kind:
		"chain":
			return Locale.pick("[b]剧情链[/b]\nID：%s\n标题：%s\n区域：%s\n事件数：%s\n\n双击复制 chain_id。", "[b]Story Chain[/b]\nID: %s\nTitle: %s\nRegion: %s\nEvents: %s\n\nDouble-click to copy chain_id.") % [
				_bb(str(entry.get("chain_id", ""))),
				_bb(str(entry.get("title", ""))),
				_bb(str(entry.get("region", ""))),
				str(entry.get("event_count", 0)),
			]
		"event":
			return Locale.pick("[b]事件[/b]\nID：%s\n标题：%s\n剧情链：%s\n地点：%s\n挂点：%s\n触发：%s\n启用：%s\n\n双击复制 event_id。", "[b]Event[/b]\nID: %s\nTitle: %s\nStory chain: %s\nSpace: %s\nMarker: %s\nTrigger: %s\nEnabled: %s\n\nDouble-click to copy event_id.") % [
				_bb(str(entry.get("event_id", ""))),
				_bb(str(entry.get("title", ""))),
				_bb(str(entry.get("chain_id", ""))),
				_bb(str(entry.get("space_id", ""))),
				_bb(str(entry.get("marker_id", ""))),
				_bb(_trigger_mode_label(str(entry.get("mode", "")))),
				Locale.pick("是", "Yes") if bool(entry.get("enabled", true)) else Locale.pick("否", "No"),
			]
		"book":
			return Locale.pick("[b]书籍[/b]\nID：%s\n标题：%s\n\n双击复制 book_id。", "[b]Book[/b]\nID: %s\nTitle: %s\n\nDouble-click to copy book_id.") % [_bb(str(entry.get("book_id", ""))), _bb(str(entry.get("title", "")))]
		"space":
			return Locale.pick("[b]地点[/b]\nspace_id：%s\n标题：%s\n区域：%s\n类型：%s\n场景：%s\n\n双击复制 space_id。", "[b]Space[/b]\nspace_id: %s\nTitle: %s\nRegion: %s\nKind: %s\nScene: %s\n\nDouble-click to copy space_id.") % [
				_bb(str(entry.get("space_id", ""))),
				_bb(str(entry.get("title", ""))),
				_bb(str(entry.get("region", ""))),
				_bb(str(entry.get("kind", ""))),
				_bb(str(entry.get("scene", ""))),
			]
		"marker":
			return Locale.pick("[b]地图挂点[/b]\nmarker_id：%s\n地点：%s\n来源：%s\n\n双击复制 marker_id。", "[b]Map Marker[/b]\nmarker_id: %s\nSpace: %s\nSource: %s\n\nDouble-click to copy marker_id.") % [
				_bb(str(entry.get("marker_id", ""))),
				_bb(str(entry.get("space_id", ""))),
				_bb(Locale.message(str(entry.get("scene", "")))),
			]
		"item":
			return Locale.pick("[b]物品[/b]\nitem_id：%s\n名称：%s\n\n双击复制 item_id。", "[b]Item[/b]\nitem_id: %s\nName: %s\n\nDouble-click to copy item_id.") % [_bb(str(entry.get("item_id", ""))), _bb(str(entry.get("name", "")))]
		"region":
			return Locale.pick("[b]区域代号[/b]\n%s\n\n用于剧情链「所属区域」字段。双击复制。", "[b]Region ID[/b]\n%s\n\nUsed by the story chain Region field. Double-click to copy.") % _bb(str(entry.get("region", "")))
		_:
			return ""


func _catalog_copy_id(meta: Dictionary) -> String:
	var entry: Dictionary = meta.get("entry", {})
	match str(meta.get("kind", "")):
		"chain": return str(entry.get("chain_id", ""))
		"event": return str(entry.get("event_id", ""))
		"book": return str(entry.get("book_id", ""))
		"space": return str(entry.get("space_id", ""))
		"marker": return str(entry.get("marker_id", ""))
		"item": return str(entry.get("item_id", ""))
		"region": return str(entry.get("region", ""))
		_: return ""


func _refresh_id_hints() -> void:
	var book_conflict := _archive_id_owner(%BookId.text.strip_edges(), current_book_index)
	%BookIdHint.text = "⚠ %s" % Locale.message(book_conflict) if not book_conflict.is_empty() else ""
	var chain_conflict := Store.find_chain_id_owner(content, %ChainId.text.strip_edges(), current_chain_index)
	%ChainIdHint.text = "⚠ %s" % Locale.message(chain_conflict) if not chain_conflict.is_empty() else ""
	var event_conflict := Store.find_event_id_owner(content, %EventId.text.strip_edges(), current_chain_index, current_event_index)
	%EventIdHint.text = "⚠ %s" % Locale.message(event_conflict) if not event_conflict.is_empty() else ""
	var next_id: String = %EventNextId.text.strip_edges()
	if next_id.is_empty():
		%EventNextIdHint.text = ""
	elif not _event_id_exists(next_id):
		%EventNextIdHint.text = Locale.pick("⚠ 后续事件 ID 不存在", "⚠ Next event ID does not exist")
	else:
		%EventNextIdHint.text = Locale.pick("✓ 已引用：%s", "✓ Linked: %s") % next_id
	var book_region: String = %BookRegionId.text.strip_edges()
	if book_region.is_empty():
		_set_field_warning(%BookRegionId, false)
	elif not _region_id_exists(book_region):
		_set_field_warning(%BookRegionId, true)
	else:
		_set_field_warning(%BookRegionId, false)
	var space_id: String = %EventSpaceId.text.strip_edges()
	if space_id.is_empty():
		_set_field_warning(%EventSpaceId, false)
	elif not _space_id_exists(space_id):
		_set_field_warning(%EventSpaceId, true)
	else:
		_set_field_warning(%EventSpaceId, false)


func _set_field_warning(field: LineEdit, warning: bool) -> void:
	field.modulate = Color("ffb0b0") if warning else Color.WHITE


func _event_id_exists(event_id: String) -> bool:
	for event_entry in reference_index.get("events", []):
		if event_entry is Dictionary and str(event_entry.get("event_id", "")) == event_id:
			return true
	return false


func _region_id_exists(region_id: String) -> bool:
	for region_entry in reference_index.get("regions", []):
		if str(region_entry) == region_id:
			return true
	return false


func _space_id_exists(space_id: String) -> bool:
	for space_entry in reference_index.get("spaces", []):
		if space_entry is Dictionary and str(space_entry.get("space_id", "")) == space_id:
			return true
	return false


func _archive_id_owner(record_id: String, except_archive_index: int) -> String:
	if record_id.is_empty():
		return ""
	for archive_index in range(archive_entries.size()):
		if archive_index == except_archive_index:
			continue
		if _archive_ref_id(archive_entries[archive_index]) == record_id:
			return Locale.pick("与已有%s重复", "Duplicates an existing %s") % (Locale.pick("书籍", "book") if _archive_source_at(archive_index) == "BOOK" else Locale.pick("物件", "object"))
	return ""


func _open_region_picker() -> void:
	_open_picker("region", reference_index.get("regions", []), func(value: String) -> void: %ChainRegion.text = value)


func _open_space_picker() -> void:
	var items: Array = reference_index.get("spaces", [])
	_open_picker("space", items, func(value: String) -> void: %EventSpaceId.text = value)


func _open_marker_picker() -> void:
	var space_filter: String = %EventSpaceId.text.strip_edges()
	var items: Array = []
	for raw_marker in reference_index.get("markers", []):
		if not raw_marker is Dictionary:
			continue
		var marker: Dictionary = raw_marker
		if space_filter.is_empty() or str(marker.get("space_id", "")) == space_filter:
			items.append(marker)
	_open_picker("marker", items, func(value: String) -> void: %EventMarkerId.text = value)


func _open_next_event_picker() -> void:
	_open_picker("event", reference_index.get("events", []), func(value: String) -> void: %EventNextId.text = value)


func _open_picker(kind: String, entries: Array, apply_callable: Callable, anchor_button: Control = null) -> void:
	_picker_menu.clear()
	_picker_menu.set_meta("apply", apply_callable)
	if entries.is_empty():
		_set_status("没有可选择的 %s。" % kind, true)
		return
	for index in range(entries.size()):
		var entry = entries[index]
		var label := ""
		var value := ""
		if kind == "region" or kind == "flag":
			label = str(entry)
			value = str(entry)
		elif kind == "combat" and entry is Dictionary:
			label = "%s · %s" % [entry.get("id", ""), entry.get("name", "")]
			value = str(entry.get("id", ""))
		elif entry is Dictionary:
			label = _catalog_label(entry, kind)
			value = _catalog_copy_id({"kind": kind, "entry": entry})
		else:
			continue
		_picker_menu.add_item(label)
		# Use the menu row, not the source index: skipped entries shifted them.
		_picker_menu.set_item_metadata(_picker_menu.item_count - 1, value)
	var button: Control = anchor_button
	if button == null:
		match kind:
			"region": button = %PickRegionButton
			"space": button = %PickSpaceButton
			"marker": button = %PickMarkerButton
			"event": button = %PickNextEventButton
			"flag": button = %PickFlagButton
			"item": button = %PickItemButton
			"combat": button = %PickCombatButton
	if button != null:
		_picker_menu.position = button.get_global_position() + Vector2(0, button.size.y)
	_picker_menu.popup()


func _on_picker_selected(id: int) -> void:
	var apply_callable: Callable = _picker_menu.get_meta("apply", Callable())
	var value := str(_picker_menu.get_item_metadata(_picker_menu.get_item_index(id)))
	if apply_callable.is_valid():
		apply_callable.call(value)
