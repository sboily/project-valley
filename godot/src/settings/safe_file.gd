class_name SafeFile
## Writes small files whole or not at all: if the game stops in the middle, or if the disk is full, the previous version
## stays in place.
##
## On Windows, a file that another program reads can be neither replaced nor removed, and an antivirus reads every new
## file: moving and removing try again for a while before giving up.

const PATIENCE := 300  ## longest time given to another program to release a file (ms)
const PAUSE := 20


static func write(path: String, text: String) -> bool:
	var temporary := path + ".tmp"
	var content := text.to_utf8_buffer()
	var f := FileAccess.open(temporary, FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(content)
	f.close()
	if FileAccess.get_file_as_bytes(temporary) != content:
		remove(temporary)
		return false
	return move(temporary, path)


## Gives a file another name, in place of the one that had it.
static func move(from: String, to: String, patience := PATIENCE) -> bool:
	return _insist(func() -> bool: return DirAccess.rename_absolute(from, to) == OK, patience)


static func remove(path: String, patience := PATIENCE) -> bool:
	return not FileAccess.file_exists(path) or _insist(func() -> bool: return DirAccess.remove_absolute(path) == OK, patience)


static func _insist(action: Callable, patience: int) -> bool:
	var end := Time.get_ticks_msec() + patience
	while not action.call():
		if Time.get_ticks_msec() > end:
			return false
		OS.delay_msec(PAUSE)
	return true
