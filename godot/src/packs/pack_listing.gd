class_name PackListing
## Table of contents of a Godot pack (.pck), read without giving the pack to the game.

const MAGIC := 0x43504447  ## "GDPC", at the beginning of the file
const OLDEST := 3  ## since this version of the format, the header says where the table is
const FLAGS_AT := 20  ## places in the header (bytes)
const TABLE_AT := 32
const ENCRYPTED := 1
const LONGEST_PATH := 1024
const AFTER_PATH := 36  ## place, size, fingerprint and flags of each file (bytes)
const SCENERY: Array[String] = ["assets/", ".godot/imported/", "packs/"]  ## the only folders that a pack may fill


## True if the pack only brings scenery. Godot would take anything from it, even another version of a script of the game.
static func only_scenery(file: String) -> bool:
	var f := FileAccess.open(file, FileAccess.READ)
	if f == null or f.get_32() != MAGIC or f.get_32() < OLDEST:
		return false
	f.seek(FLAGS_AT)
	if f.get_32() & ENCRYPTED:
		return false
	f.seek(TABLE_AT)
	f.seek(f.get_64())
	var count := f.get_32()
	for i in count:
		var length := f.get_32()
		if length > LONGEST_PATH or f.eof_reached() or not _is_scenery(f.get_buffer(length)):
			return false
		f.seek(f.get_position() + AFTER_PATH)
	return count > 0


## raw: a path, filled up with zeros.
static func _is_scenery(raw: PackedByteArray) -> bool:
	var end := raw.find(0)
	if end >= 0 and raw.count(0) != raw.size() - end:
		return false
	var path := raw.get_string_from_utf8().trim_prefix("res://")
	return not ".." in path and SCENERY.any(func(folder: String) -> bool: return path.begins_with(folder))
