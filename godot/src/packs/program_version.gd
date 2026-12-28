class_name ProgramVersion
## The version of the program, and what to do when a newer one is out: the game says so and opens the page to download
## it from. It never installs anything by itself.

const PAGE := "https://github.com/sboily/project-valley/releases/latest"  ## never taken from the list of the packs


static func current() -> String:
	return ProjectSettings.get_setting("application/config/version")


## Whether this version comes after the one that runs. Anything but three numbers does not count.
static func is_newer(version: String, than := current()) -> bool:
	var a := _numbers(version)
	var b := _numbers(than)
	return a.size() == 3 and b.size() == 3 and a > b


static func _numbers(version: String) -> Array:
	if RegEx.create_from_string("^\\d{1,4}\\.\\d{1,4}\\.\\d{1,4}$").search(version) == null:
		return []
	return Array(version.split(".")).map(func(part: String) -> int: return part.to_int())


static func open_page() -> void:
	OS.shell_open(PAGE)
