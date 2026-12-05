@tool
class_name StudioStudioWorkspace
extends RefCounted

const PROJECT_ROOT_ENV := "CONTENT_STUDIO_PROJECT_ROOT"


static func project_root() -> String:
	var configured := OS.get_environment(PROJECT_ROOT_ENV).strip_edges()
	return configured.replace("\\", "/").trim_suffix("/")


static func resolve_project_path(path: String) -> String:
	if not path.begins_with("res://"):
		return path
	var root := project_root()
	if root.is_empty():
		return path
	return root.path_join(path.trim_prefix("res://"))


static func file_exists(path: String) -> bool:
	if FileAccess.file_exists(path):
		return true
	return FileAccess.file_exists(resolve_project_path(path))


static func read_text(path: String) -> String:
	var resolved := path if FileAccess.file_exists(path) else resolve_project_path(path)
	return FileAccess.get_file_as_string(resolved) if FileAccess.file_exists(resolved) else ""


static func modified_time(path: String) -> int:
	var resolved := path if FileAccess.file_exists(path) else resolve_project_path(path)
	return int(FileAccess.get_modified_time(resolved)) if FileAccess.file_exists(resolved) else 0


static func load_texture(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	var resolved := resolve_project_path(path)
	if not FileAccess.file_exists(resolved):
		return null
	var image := Image.load_from_file(resolved)
	return ImageTexture.create_from_image(image) if not image.is_empty() else null
