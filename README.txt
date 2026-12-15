Godot Content Authoring Studio V1.3
English | 中文

ENGLISH

A Godot 4 editor plugin for writing game content in one place: objects, books,
characters, regions, story chains/events, JSON rules and tuning values, with
every text field in both Chinese and English. It does not run your game. It
produces JSON files that your game loads.

INSTALL (as an addon)
  1. Copy addons/content_studio/ into your project (or install it from the
     Asset Library).
  2. Project > Project Settings > Plugins: enable "Content Studio".
  3. A "Content Studio" tab appears in the editor's top bar, next to
     2D / 3D / Script / AssetLib.
  On first enable, the plugin creates empty data files under res://data/ in
  your project. Existing files are never overwritten.

STANDALONE (optional)
  Clone this repository, open project.godot and run the main scene, or:
    .\launch.ps1 -GodotPath "C:\Tools\Godot.exe"
  The Asset Library download contains only the addon folder; clone the
  repository to get this demo project and tests/public_smoke.gd.

HOW THE OUTPUT IS USED
  1. Author content in the Content Studio tab. "Save" writes the authoring
     files below (they are your source data; keep them in version control).
  2. "Save & Sync" validates everything and, if there are no errors, writes
     res://data/generated/content_runtime.json. This is the file your game reads.
  3. In your game, load it once (for example from an autoload) and look things
     up by ID:

       # content_db.gd  (add as an autoload named ContentDB)
       extends Node
       var data: Dictionary = {}

       func _ready() -> void:
           var text := FileAccess.get_file_as_string("res://data/generated/content_runtime.json")
           data = JSON.parse_string(text) if not text.is_empty() else {}

       func event(event_id: String) -> Dictionary:
           return data.get("events", {}).get(event_id, {})

       func book(book_id: String) -> Dictionary:
           return data.get("books", {}).get(book_id, {})

     Then, for example: ContentDB.book("diary_01")["reading"]["pages"]["en"]

  content_runtime.json top-level keys:
    regions          region_id -> region record
    characters       entry_id  -> character record (incl. binding_status, visual)
    books            book_id   -> item record with "reading": {title, pages}
    item_definitions array of the same book items, for an inventory system
    story_chains     chain_id  -> chain record with "event_ids" in order
    events           event_id  -> event record (title, presentation, trigger
                     {space_id, marker_id, ...}, actions, next_event_id, chain_id)
    chapter_groups, content_version, generated_at, schema, schema_version
  Localized fields are {"zh": "...", "en": "..."} objects; book items also
  carry display_name / display_name_en and description / description_en.
  How events trigger, how books open and so on is up to your game: the studio
  only defines and checks the data.

DATA FILES (authoring sources)
  res://data/content/content_authoring.json: regions, characters, books, story chains
  res://data/items/item_catalog.json: objects
  res://data/world/new_world_space_catalog.json: optional scene/space catalog
  res://data/rules/rules_manifest.json: rule-file registry
  res://data/studio/tuning_profiles.json: configurable tuning groups
  If your project already uses res://data/ for something else, check these
  names do not clash before enabling the plugin.

Tuning groups use id, title, file, and fields. Each field uses path (an array
of JSON keys), label, min, max, and step. No game-specific tuning is bundled.
Backups made before each save go to user://content_studio_public/backups.

Use the Interface selector to switch between English and Chinese.
Interface language does not translate or overwrite your authored zh/en fields.

License: MIT, see LICENSE.

中文

Godot 内容创作插件：Godot 4 编辑器插件，在一个界面里编辑物品、书籍、角色、
区域、剧情链/事件、JSON 规则和数值，所有文本都可以同时填写中文和英文。
它不负责运行游戏，而是生成供游戏读取的 JSON 文件。

安装（作为插件）
  1. 把 addons/content_studio/ 复制到你的项目（或从 Asset Library 安装）。
  2. 项目 > 项目设置 > 插件：启用 “Content Studio”。
  3. 编辑器顶部（2D / 3D / Script / AssetLib 旁）会出现 “Content Studio” 页签。
  首次启用时会在项目的 res://data/ 下创建空白数据文件，已有文件不会被覆盖。

独立运行（可选）
  克隆本仓库，用 Godot 4 打开 project.godot 运行主场景，或执行上方 launch.ps1。
  Asset Library 下载包只含插件目录；演示工程和测试请克隆仓库获取。

生成结果怎么用
  1. 在 Content Studio 页签中编辑。“保存”写入上面的创作源文件（请纳入版本管理）。
  2. “保存并同步”会先校验，无错误时生成 res://data/generated/content_runtime.json，
     这是游戏要读取的文件。
  3. 游戏中读取一次（例如放在自动加载里），再按 ID 查找，示例代码见英文部分。
     顶层字段：regions、characters、books、item_definitions、story_chains、
     events 等，多语言字段格式为 {"zh": "...", "en": "..."}。
     事件如何触发、书籍如何打开由你的游戏决定，本插件只负责定义和校验数据。

如果你的项目已经在 res://data/ 放了其他内容，启用前请确认文件名不冲突。
右上角 Interface / 界面语言可切换中文和英文；切换不会翻译或覆盖你填写的 zh/en 正文。

采用 MIT 许可证，见 LICENSE。
