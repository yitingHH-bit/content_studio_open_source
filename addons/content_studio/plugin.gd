@tool
extends EditorPlugin

## Adds Content Studio as an editor main-screen tab (next to 2D / 3D / Script / AssetLib).

const StudioScene := preload("res://addons/content_studio/content_studio_dock.tscn")
const DataTemplates := preload("res://addons/content_studio/studio_data_templates.gd")

var _studio: Control


func _enter_tree() -> void:
	var created := DataTemplates.ensure_workspace()
	if not created.is_empty():
		print("Content Studio: created empty data files: %s" % ", ".join(created))
		EditorInterface.get_resource_filesystem().scan()
	_studio = StudioScene.instantiate()
	_studio.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_studio.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	EditorInterface.get_editor_main_screen().add_child(_studio)
	_make_visible(false)


func _exit_tree() -> void:
	if is_instance_valid(_studio):
		_studio.queue_free()
	_studio = null


func _has_main_screen() -> bool:
	return true


func _make_visible(visible: bool) -> void:
	if is_instance_valid(_studio):
		_studio.visible = visible


func _get_plugin_name() -> String:
	return "Content Studio"


func _get_plugin_icon() -> Texture2D:
	return EditorInterface.get_editor_theme().get_icon("Script", "EditorIcons")
