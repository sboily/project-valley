class_name SafeFile
## Writes small files whole or not at all: if the game stops in the middle, or if the disk is full, the previous version
## stays in place.


static func write(path: String, text: String) -> bool:
	var temporary := path + ".tmp"
	var content := text.to_utf8_buffer()
	var f := FileAccess.open(temporary, FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(content)
	f.close()
	if FileAccess.get_file_as_bytes(temporary) != content:
		DirAccess.remove_absolute(temporary)
		return false
	return DirAccess.rename_absolute(temporary, path) == OK
