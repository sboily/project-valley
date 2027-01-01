class_name PhotoAlbum
extends RefCounted
## The pictures taken on the way to the chalet, as files on the player's disk. They are theirs: the game never removes any.

const FOLDER := "user://journey_photos"
const HEIGHT := 900  ## of a picture (px)
const ASPECT := 1.5
const QUALITY := 0.9

## Tests do not touch the player's: they give another folder, or none.
static var folder := "" if OS.has_environment("GAME_TEST") else FOLDER


## Keeps the middle of what the screen shows. Returns the name of the file, or an empty one if it could not be written.
static func file(screen: Image, stop: String) -> String:
	if folder == "" or screen == null or screen.is_empty():
		return ""
	DirAccess.make_dir_recursive_absolute(folder)
	var moment := Time.get_datetime_string_from_system(false, true).replace(":", "-")
	var name := "%s %s.jpg" % [moment, stop.validate_filename()]
	return name if trimmed(screen).save_jpg(folder.path_join(name), QUALITY) == OK else ""


static func trimmed(screen: Image) -> Image:
	var all := Vector2(screen.get_size())
	var kept := Vector2(minf(all.x, all.y * ASPECT), minf(all.y, all.x / ASPECT))
	var picture := screen.get_region(Rect2i((all - kept) / 2.0, kept))
	if picture.get_height() > HEIGHT:
		picture.resize(roundi(HEIGHT * ASPECT), HEIGHT, Image.INTERPOLATE_LANCZOS)
	return picture


## Nothing if the player has removed the file. width: enough for where it is shown (px); 0: all of it.
static func picture(name: String, width := 0) -> Texture2D:
	if name == "" or folder == "" or not FileAccess.file_exists(folder.path_join(name)):
		return null
	var image := Image.load_from_file(folder.path_join(name))
	if image == null or image.is_empty():
		return null
	if width > 0 and image.get_width() > width:
		image.resize(width, roundi(width / ASPECT), Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(image)


static func exists() -> bool:
	return folder != "" and DirAccess.dir_exists_absolute(folder)


## In the file manager of the player's system.
static func open() -> void:
	if folder != "":
		OS.shell_show_in_file_manager(ProjectSettings.globalize_path(folder), true)
