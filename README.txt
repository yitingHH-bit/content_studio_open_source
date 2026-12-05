Godot Content Authoring Studio V1.2
English | 中文

ENGLISH

A standalone Godot 4 content-authoring application for objects, books,
characters, regions, story events, structured rules, and tuning data.
It is not a game runtime and is not an EditorPlugin installation package.

Open project.godot with Godot 4 and run the main scene, or run:
  .\launch.ps1 -GodotPath "C:\Tools\Godot.exe"

The public workspace starts empty. No private stories, characters, items,
game assets, authoring backups, document manuscripts, or original Git history
are included. The launcher never discovers or links a neighbouring game.
Saving modifies only this workspace's data folder. Save & Sync generates JSON
inside data/generated; another game needs its own importer/runtime integration.

Use the Interface selector to switch between English and Chinese.
Interface language does not translate or overwrite your authored zh/en fields.
Some domain-specific dynamic diagnostics inherited from the original tool may
still need additional localization; report them with the panel and exact text.

DATA
  data/content/content_authoring.json: regions, characters, books, story chains
  data/items/item_catalog.json: objects
  data/world/new_world_space_catalog.json: optional scene/space catalog
  data/rules/rules_manifest.json: rule-file registry
  data/studio/tuning_profiles.json: configurable tuning groups

Tuning groups use id, title, file, and fields. Each field uses path (an array
of JSON keys), label, min, max, and step. No game-specific tuning is bundled.
Keep private work in a separate working copy. Review ALL data files before
publishing future changes; files edited inside this workspace are not
automatically anonymized. Do not copy the original repository's .git directory.

License: MIT, see LICENSE. Godot is a separate dependency under its own license.
No engine executable is bundled.

中文

Godot 内容创作软件：独立运行的 Godot 4 内容编辑工具，可编辑物品、书籍、
角色、区域、剧情事件、JSON 规则和数值。不是游戏运行时，也不是直接安装
到游戏项目中的 EditorPlugin 插件包。

用 Godot 4 打开 project.godot 并运行主场景，或执行上方启动命令。
右上角 Interface / 界面语言可切换中文和英文；界面切换不会自动翻译或
覆盖你填写的 zh/en 正文。部分动态诊断仍可能有漏译，需按面板逐项补齐。

公开版本为空白工作区，不包含私人剧情、角色、物品、游戏美术、备份、
Word 文稿和原仓库历史；启动器不会寻找、链接或写入旁边的游戏项目。
保存只写入本副本的 data；“保存并同步”在 data/generated 生成 JSON，
其他游戏仍需要自行接入数据读取逻辑。

数值分组由 data/studio/tuning_profiles.json 配置，不携带原项目数值设计。
私人创作请放在另一份工作副本；以后发布前仍须审查整个 data 目录。
本工具不会自动匿名化后来输入的数据，也不要复制原仓库的 .git。

采用 MIT 许可证，见 LICENSE。未附带 Godot 引擎程序。
