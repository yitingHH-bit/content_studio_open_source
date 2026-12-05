extends RefCounted

const SETTINGS_PATH := "user://public_studio_ui.cfg"
const META_TEXT := &"godot_content_studio_i18n_text"
const META_PLACEHOLDER := &"godot_content_studio_i18n_placeholder"
const META_TOOLTIP := &"godot_content_studio_i18n_tooltip"

static var language := "en"

const ENGLISH := {
	"挂点": "Marker",
	"区域事件（独立于主线剧情链）": "Region Events (Independent of Main Story Chains)",
	"Godot 内容创作软件": "Godot Content Authoring Studio",
	"界面语言": "Interface",
	"已同步": "Synchronized",
	"重新载入": "Reload",
	"恢复上次剧情备份": "Restore Story Backup",
	"恢复 content_authoring.json 最近一次保存前的版本；恢复前也会备份当前版本。": "Restore the version before the latest content_authoring.json save. The current version is backed up first.",
	"校验内容": "Validate",
	"保存源数据": "Save Sources",
	"保存并同步到游戏": "Save & Sync to Game",
	"磁盘上的源文件已更新。": "Source files changed on disk.",
	"重新载入磁盘版本": "Reload Disk Version",
	"保留我的编辑": "Keep My Edits",
	"正在载入……": "Loading...",
	"搜索物件、书籍名称或 ID": "Search objects, books, or ID",
	"新增书籍": "New Book",
	"新增物件": "New Object",
	"复制": "Duplicate",
	"删除": "Delete",
	"扫描地图出生地点（按需）": "Scan Map Spawn Points (On Demand)",
	"仅在需要核对 GroundLoot 时扫描大型地图场景；扫描结束后释放文本缓存。": "Scan large map scenes only when checking GroundLoot. Text caches are released afterwards.",
	"稳定 ID": "Stable ID",
	"来源区域 ID": "Source Region ID",
	"出生地点 ID（逗号分隔）": "Spawn Space IDs (comma-separated)",
	"选择区域": "Choose Region",
	"选择出生地点": "Choose Spawn Space",
	"与场景 GroundLoot 中的 item_id 对应；可填多个出生地点。": "Matches item_id in scene GroundLoot nodes. Multiple spawn spaces are allowed.",
	"物件类型": "Object Type",
	"中文名称": "Chinese Name",
	"英文名称": "English Name",
	"标签（逗号分隔）": "Tags (comma-separated)",
	"重量": "Weight",
	"图标资源路径": "Icon Resource Path",
	"图标区域 x,y,w,h": "Icon Region x,y,w,h",
	"背包说明 · 中文": "Inventory Description · Chinese",
	"背包说明 · English": "Inventory Description · English",
	"正文 · 中文（分页处单独写 --- PAGE ---）": "Body · Chinese (put --- PAGE --- on its own line)",
	"正文 · English（分页处单独写 --- PAGE ---）": "Body · English (put --- PAGE --- on its own line)",
	"制作备注": "Authoring Notes",
	"物件说明 / 书籍阅读预览": "Object Description / Book Preview",
	"搜索剧情链、事件或地点": "Search story chains, events, or spaces",
	"新增剧情链": "New Story Chain",
	"新增事件": "New Event",
	"剧情链 ID": "Story Chain ID",
	"中文标题": "Chinese Title",
	"英文标题": "English Title",
	"区域": "Region",
	"设计摘要": "Design Summary",
	"事件 ID": "Event ID",
	"启用": "Enabled",
	"只触发一次": "Trigger Once",
	"顺序 / 优先级": "Order / Priority",
	"触发方式": "Trigger Mode",
	"地点 space_id": "Space space_id",
	"地图挂点 ID": "Map Marker ID",
	"区域 ID（随机）": "Region ID (random)",
	"触发概率（%）": "Trigger Chance (%)",
	"阶段（逗号分隔）": "Phases (comma-separated)",
	"开始分钟（0—1439）": "Start Minute (0-1439)",
	"结束分钟（0—1439）": "End Minute (0-1439)",
	"必须已有的旗标（逗号分隔）": "Required Flags (comma-separated)",
	"必须不存在的旗标（逗号分隔）": "Absent Flags (comma-separated)",
	"需要物品（格式：物品ID:数量, 物品ID:数量）": "Required Items (item_id:amount, item_id:amount)",
	"默认后续事件 ID": "Default Next Event ID",
	"从区域地点选择": "Choose from Region Spaces",
	"从场景扫描选择锚点": "Choose Scanned Marker",
	"从已有事件选择后续 ID": "Choose Existing Next Event",
	"插入旗标": "Insert Flag",
	"插入物品": "Insert Item",
	"插入战斗目标": "Insert Combat Target",
	"说话者（留空即环境叙述）": "Speaker (blank for environmental narration)",
	"剧情文本 · 中文（段落处单独写 --- PAGE ---）": "Story Text · Chinese (put --- PAGE --- on its own line)",
	"剧情文本 · English（段落处单独写 --- PAGE ---）": "Story Text · English (put --- PAGE --- on its own line)",
	"选择（每行：ID | 中文 | English | 后续事件ID | 可选设置旗标）": "Choices (one per line: ID | Chinese | English | next event ID | optional flag)",
	"完成结果（每行：SET_FLAG | flag | true，或 GIVE_ITEM | item_id | 1）": "Results (one per line: SET_FLAG | flag | true, or GIVE_ITEM | item_id | 1)",
	"触发与演出预览": "Trigger & Presentation Preview",
	"搜索 ID、标题、区域、挂点": "Search ID, title, region, or marker",
	"浏览已有 ID。单击条目查看详情，双击复制 ID 到剪贴板。": "Browse existing IDs. Select to inspect; double-click to copy an ID.",
	"选择左侧条目查看详情。": "Select an entry on the left to view details.",
	"全部区域": "All Regions",
	"请先在上方选择区域，或填写所属区域 ID。": "Choose a region above or enter a region ID.",
	"填写地点与 entity_id 后，可与场景锚点对照。": "Enter a space and entity_id to compare against scene markers.",
	"未找到可打开的场景路径。": "No scene path is available to open.",
	"展开分组查看条目。双击条目可复制 ID。": "Expand a group to inspect entries. Double-click an entry to copy its ID.",
	"常用数值调参。修改会写入 numerical_config、action_cost_rules、exploration_world_rules。": "Tune common values. Changes write to numerical_config, action_cost_rules, and exploration_world_rules.",
	"选择左侧分组开始调参。": "Select a group on the left to begin tuning.",
	"搜索规则文件名、领域或状态": "Search rule file, domain, or status",
	"浏览 rules_manifest 中的规则文件。支持 JSON 编辑、格式化与外部修改同步。": "Browse rule files from rules_manifest. Supports JSON editing, formatting, and external-change syncing.",
	"可直接编辑 JSON。": "JSON can be edited directly.",
	"格式化 JSON": "Format JSON",
	"浏览各区域。左侧数据来自场景目录与扫描；右侧可编辑区域说明。": "Browse regions. The left side comes from the scene catalog and scan; descriptions are editable on the right.",
	"搜索区域 ID 或名称": "Search region ID or name",
	"区域说明（写入 content_authoring.json）": "Region Description (writes to content_authoring.json)",
	"添加地点事件": "Add Space Event",
	"添加随机事件": "Add Random Event",
	"按区域管理角色条目。entity_id 应与场景 resident_anchor 一致。": "Manage character records by region. entity_id should match the scene resident_anchor.",
	"搜索角色名或 entity_id": "Search character name or entity_id",
	"新增": "New",
	"复制所选": "Duplicate Selected",
	"删除所选": "Delete Selected",
	"条目 ID": "Record ID",
	"entity_id（与场景锚点一致）": "entity_id (matches scene marker)",
	"binding_id（已接入实体时填写）": "binding_id (for integrated entities)",
	"中文名": "Chinese Name",
	"英文名": "English Name",
	"类型": "Type",
	"所属区域 ID": "Region ID",
	"所在地点 space_id": "Space space_id",
	"出现时段": "Active Period",
	"预览图 portrait_path（res://）": "Portrait portrait_path (res://)",
	"地图精灵 map_sprite_path（可选）": "Map Sprite map_sprite_path (optional)",
	"场景锚点节点名": "Scene Marker Node Name",
	"中文说明": "Chinese Description",
	"英文说明": "English Description",
	"从目录快速填入：": "Fill from catalog:",
	"按区域预览角色立绘/肖像。图片路径来自角色页 portrait_path 或 entity_binding。": "Preview character art and portraits by region. Paths come from portrait_path or entity_binding.",
	"所属区域": "Region",
	"浏览全部地点。数据来自场景目录与扫描。": "Browse all spaces from the scene catalog and scan.",
	"搜索地点或区域": "Search space or region",
	"地点": "Space",
	"剧情链": "Story Chain",
	"所选事件": "Selected Event",
	"在编辑器中打开场景": "Open Scene in Editor",
	"校验会检查重复 ID、空文本、不存在的场景/物品/后续事件，以及非法触发条件。": "Validation checks duplicate IDs, empty text, missing scenes/items/next events, and invalid trigger conditions.",
	"进入区域": "Enter Space",
	"进入地图挂点": "Enter Map Marker",
	"世界状态变化": "World State Changed",
	"区域随机（进入地点）": "Region Random (on entering space)",
	"手动/由场景调用": "Manual / Scene Call",
	"删除后需要重新保存并同步。是否继续？": "You must save and sync after deletion. Continue?",
	"重新载入会丢失当前未保存的编辑。是否继续？": "Reloading discards unsaved edits. Continue?",
	"将恢复最近一次保存前的剧情源数据。当前磁盘版本会先另存一份补救备份。是否继续？": "Restore the story source before its most recent save. The current disk version will be backed up first. Continue?",
	"恢复": "Restore",
	"取消": "Cancel",
}

const MESSAGE_REPLACEMENTS := [
	["已绑定 · 场景有锚点", "Bound · scene marker found"],
	["已绑定 · 场景未找到锚点", "Bound · no scene marker"],
	["场景有空槽 · 未写入 binding", "Scene slot only · not in binding"],
	["仅后台登记", "Authoring only"],
	["设计占位", "Design placeholder"],
	["JSON 语法错误：", "JSON syntax error: "],
	["根节点必须是 JSON 对象。", "The root must be a JSON object."],
	["JSON 无效", "Invalid JSON"],
	["无法解析", "cannot parse"],
	["已创建地点事件，请填写标题、挂点或概率后保存。", "Created a space event. Fill in the title, marker, or chance, then save."],
	["已创建随机事件，请填写标题、挂点或概率后保存。", "Created a random event. Fill in the title, marker, or chance, then save."],
	["没有可选择的 ", "Nothing to choose: "],
	["已复制 ID：", "Copied ID: "],
	["存在阻止同步的错误。", "Blocking errors prevent syncing."],
	["剧情保存失败：", "Story save failed: "],
	["物件目录保存失败：", "Object catalog save failed: "],
	["数值保存失败（", "Tuning save failed ("],
	["规则保存失败（", "Rules save failed ("],
	["）：", "): "],
	["(仅后台事件引用)", "(referenced by authoring only)"],
	["保存前备份失败，已停止写入：", "Backup before saving failed; nothing was written: "],
	["无法写入 ", "Cannot write "],
	["备份不存在：", "Backup does not exist: "],
	["备份文件已损坏：", "Backup file is corrupted: "],
	["恢复前无法备份当前版本：", "Cannot back up the current version before restoring: "],
	["已载入 ", "Loaded "],
	[" 个物件与书籍、", " objects and books, "],
	[" 条剧情链、", " story chains, "],
	[" 个事件、", " events, "],
	[" 个区域、", " regions, "],
	[" 个角色。", " characters."],
	["没有可恢复的剧情源数据备份。先保存一次修改后才会产生备份。", "No story source backup is available. Save once to create a backup."],
	["恢复失败：没有可用备份。", "Restore failed: no backup is available."],
	["恢复失败：", "Restore failed: "],
	["未知错误", "unknown error"],
	["已恢复剧情备份；恢复前的当前版本也已另存，可再次补救。", "Story backup restored. The pre-restore version was also backed up for recovery."],
	["保存已停止：请先处理校验报告中的错误。", "Save stopped: resolve the errors in the validation report first."],
	["全部源数据已保存，并在用户数据目录创建了时间戳备份。", "All source data was saved and a timestamped backup was created in user data."],
	["同步已停止：请先处理校验报告中的错误。", "Sync stopped: resolve the errors in the validation report first."],
	["剧情同步失败：", "Story sync failed: "],
	["同步完成：剧情、数值与规则已写回磁盘；剧情运行数据已生成。重新运行游戏后加载新数值与规则。", "Sync complete: story, tuning, and rules were written to disk; runtime story data was generated. Restart the game to load new tuning and rules."],
	["校验完成：发现阻止同步的错误。", "Validation complete: blocking errors were found."],
	["校验通过；可以同步到游戏。", "Validation passed; content can be synced to the game."],
	["地图出生地点与角色挂点已按需扫描；大型场景文本缓存已释放。", "Map spawn points and character markers were scanned on demand; large-scene text caches were released."],
	["检测到源文件在外部被修改，已自动重新载入。", "External source-file changes detected; content was reloaded automatically."],
	["已暂时忽略磁盘更新；若要重新同步，请点“重新载入”。", "Disk changes are temporarily ignored. Click Reload to synchronize again."],
	["无法创建区域事件。", "Could not create region event."],
	["已同步", "Synchronized"],
	["● 未保存：", "● Unsaved: "],
	["（未命名剧情链）", "(untitled story chain)"],
	["（未命名）", "(untitled)"],
	["（停用）", " (disabled)"],
	["书籍数据不是对象。", "Book data is not an object."],
	["书籍 ID 重复：", "Duplicate book ID: "],
	["中文书名不能为空。", "Chinese book title cannot be empty."],
	["至少需要一页中文正文。", "At least one Chinese body page is required."],
	["剧情链数据不是对象。", "Story chain data is not an object."],
	["剧情链 ID 重复：", "Duplicate story chain ID: "],
	["事件数据不是对象。", "Event data is not an object."],
	["事件 ID 重复：", "Duplicate event ID: "],
	["物件数据不是对象。", "Object data is not an object."],
	["物件 ID 重复：", "Duplicate object ID: "],
	["物件中文名称不能为空。", "Chinese object name cannot be empty."],
	["物件尚未填写拾取与背包说明。", "The object has no pickup or inventory description."],
	["区域 ID 不存在：", "Region ID does not exist: "],
	["来源区域 ID 不存在：", "Source region ID does not exist: "],
	["地点 ID 不存在：", "Space ID does not exist: "],
	["出生地点 ID 不存在：", "Spawn space ID does not exist: "],
	["图标资源不存在：", "Icon resource does not exist: "],
	["未知触发方式：", "Unknown trigger mode: "],
	["进入挂点触发必须填写挂点 ID。", "A marker-enter trigger requires a marker ID."],
	["区域随机事件必须填写区域 ID。", "A region-random event requires a region ID."],
	["随机概率 chance 必须在 0—1 之间（后台用百分比填写）。", "Random chance must be between 0 and 1 (enter it as a percentage in the studio)."],
	["未知世界阶段：", "Unknown world phase: "],
	["时间必须位于 0—1439 分钟。", "Time must be between 0 and 1439 minutes."],
	["前置物品不存在：", "Required item does not exist: "],
	["后续事件不存在：", "Next event does not exist: "],
	["选项必须是对象。", "Choice must be an object."],
	["结果动作必须是对象。", "Result action must be an object."],
	["未知结果动作：", "Unknown result action: "],
	["ID 不能为空。", "ID cannot be empty."],
	["ID 只能使用英文字母、数字、下划线、点、冒号和短横线，并以字母开头。", "ID may contain letters, digits, underscores, dots, colons, and hyphens, and must start with a letter."],
]


static func load_preference() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) == OK:
		var saved := str(config.get_value("interface", "language", "en"))
		language = saved if saved in ["zh", "en"] else "en"


static func set_language(value: String) -> void:
	language = value if value in ["zh", "en"] else "zh"
	var config := ConfigFile.new()
	config.set_value("interface", "language", language)
	config.save(SETTINGS_PATH)


static func is_english() -> bool:
	return language == "en"


static func pick(chinese: String, english: String) -> String:
	return english if is_english() else chinese


static func text(source: String) -> String:
	if not is_english():
		return source
	return str(ENGLISH.get(source, source))


static func message(source: String) -> String:
	if not is_english():
		return source
	return _english_message(source)


static func _english_message(source: String) -> String:
	var translated := str(ENGLISH.get(source, source))
	if translated != source:
		return translated
	for pair in MESSAGE_REPLACEMENTS:
		translated = translated.replace(str(pair[0]), str(pair[1]))
	return translated


static func apply_to_tree(root: Node) -> void:
	_apply_node(root)
	for child in root.get_children():
		apply_to_tree(child)


static func _apply_node(node: Node) -> void:
	# OptionButton text mirrors its selected item and is owned by code.
	if (node is Label or node is BaseButton) and not node is OptionButton:
		_apply_property(node, &"text", META_TEXT, true)
	if node is LineEdit:
		_apply_property(node, &"placeholder_text", META_PLACEHOLDER, false)
	if node is Control:
		_apply_property(node, &"tooltip_text", META_TOOLTIP, false)
	if node is ConfirmationDialog:
		_apply_property(node, &"dialog_text", &"godot_content_studio_i18n_dialog", false)


static func _apply_property(node: Object, property: StringName, metadata: StringName, dynamic: bool) -> void:
	var current := str(node.get(property))
	if current.is_empty():
		return
	var source := ""
	if node.has_meta(metadata):
		source = str(node.get_meta(metadata))
		# Code replaced the static text since it was cached (status, hints, counts).
		# Restoring the cached source would show stale data, so let the code own it.
		if current != source and current != str(ENGLISH.get(source, source)) and current != _english_message(source):
			node.remove_meta(metadata)
			return
	else:
		# Only static scene labels with a known translation are managed here.
		# Dynamic text is localized by the code that writes it.
		if not ENGLISH.has(current):
			return
		source = current
		node.set_meta(metadata, source)
	node.set(property, message(source) if dynamic else text(source))
