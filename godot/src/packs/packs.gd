extends Node
## The scenery, kept apart from the program: packs downloaded once, then read as if they were part of the game.
## Loaded automatically at start-up, before everything else, under the name "Packs".
##
## A manifest on GitHub lists the packs, each with the release it is in; "workshop packs" makes both. "core" and "map"
## are always needed; each of the others holds the tiles around a stretch of the route, and the road is closed where they
## are missing (closures.gd). The manifest also names the latest version of the program (program_version.gd).
## The name of a pack carries the fingerprint of its content: a new version is downloaded next to the old one, and
## replaces it at the next start, once every pack in use has its new version.
## In a copy of the project where the scenery was built with tools/build.sh, no pack is used: "local" is true.

signal change  ## the list, the queue or the state of a pack
signal mounted(key: String)  ## a pack has just joined the game

const FORMAT := 2  ## to be raised when the game can no longer read older packs, or they can no longer read it
const ADDRESS := "https://raw.githubusercontent.com/sboily/project-valley/main/packs/%d.json" % FORMAT
const BASE: Array[String] = ["core", "map"]
const MARGIN := 300 << 20  ## disk space left free (bytes)
## What the fields of a pack must look like: they become file names and addresses.
const SHAPES := {
	key = "^[a-z0-9-]{1,40}$", release = "^[a-z0-9][a-z0-9.-]{0,39}$", version = "^[0-9a-f]{12}$", sha256 = "^[0-9a-f]{64}$", file = "^[A-Za-z0-9_-]+\\.pvp$",
}
enum {ABSENT, OUTDATED, WAITING, BUSY, READY}

var local := FileAccess.file_exists("res://assets/route.json") and not OS.has_environment("PACKS")
var folder := OS.get_environment("PACKS").path_join("") if OS.has_environment("PACKS") else "user://packs/"  ## PACKS and PACKS_ADDRESS: for the tests
var address := OS.get_environment("PACKS_ADDRESS") if OS.has_environment("PACKS_ADDRESS") else ADDRESS
var list: Array = []  ## the packs of the latest manifest known
var program := ""  ## the latest version of the program, according to it
var error := ""  ## why the last download, or the reading of the list, failed
var reading := false  ## the list is on its way
var job: PackDownload
var _job_version := ""
var _base_address := ""
var _in_use := {}  ## key -> line of the list, for the packs mounted
var _tiles := {}  ## names of the tiles of the mounted packs
var _queue: Array[String] = []
var _request: HTTPRequest


func _init() -> void:
	if local:
		return
	DirAccess.make_dir_recursive_absolute(folder)
	_read_list(FileAccess.get_file_as_string(folder + "manifest.json"))
	if not list.is_empty() and _complete():
		_mount_all(list)
		_clean_up()
		_note_in_use()
	else:  # a new version is only half there: the previous one goes on
		_mount_all(_read(FileAccess.get_file_as_string(folder + "in_use.json")).get("packs", []))


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if local:
		set_process(false)
		return
	for key: Variant in _read(FileAccess.get_file_as_string(folder + "queue.json")).get("keys", []):
		if key is String and find(key) and state_of(key) in [ABSENT, OUTDATED]:
			_queue.append(key)
	refresh()


func _exit_tree() -> void:
	if job:
		job.close(true)


# ------------------------------------------------------------- what the game asks

## There is enough to drive.
func playable() -> bool:
	return local or (BASE.all(func(k: String) -> bool: return _in_use.has(k)) and _in_use.size() > BASE.size())


func has_tile(tile_name: String) -> bool:
	return local or _tiles.has(tile_name)


## The packs that hold stretches of the route.
func sections() -> Array:
	return list.filter(func(p: Dictionary) -> bool: return not p.key in BASE)


func find(key: String) -> Dictionary:
	for p: Dictionary in list:
		if p.key == key:
			return p
	return {}


func state_of(key: String) -> int:
	if key in _queue:
		return BUSY if job and _queue[0] == key else WAITING
	var p := find(key)
	if p and FileAccess.file_exists(_path(p)):
		return READY
	return OUTDATED if _any_version(key) else ABSENT


## Everything on the disk is up to date, but the game still uses the previous version.
func to_restart() -> bool:
	return _queue.is_empty() and _complete() and list.any(func(p: Dictionary) -> bool:
		return FileAccess.file_exists(_path(p)) and _version_in_use(p.key) != p.version)


func _version_in_use(key: String) -> String:
	return _in_use[key].version if _in_use.has(key) else ""


## The number of the latest scenery release among the packs in use: 12 for "scenery-12"; 0 without any.
func release_in_use() -> int:
	var latest := 0
	for p: Dictionary in _in_use.values():
		latest = maxi(latest, str(p.get("release", "")).get_slice("-", 1).to_int())
	return latest


## Bytes still to download for these packs.
func remaining(keys: Array) -> int:
	var total := 0
	for key: String in keys:
		var p := find(key)
		if p and not FileAccess.file_exists(_path(p)):
			total += int(p.size) - (job.received if job and _queue[0] == key else PackDownload.size_of(_path(p) + ".part"))
	return total


func busy() -> bool:
	return not _queue.is_empty() and error == ""


## The packs of which a newer version is out.
func outdated() -> Array:
	return missing().filter(func(k: String) -> bool: return state_of(k) == OUTDATED)


## All the packs that are missing or out of date.
func missing() -> Array:
	return list.map(func(p: Dictionary) -> String: return p.key).filter(func(k: String) -> bool: return state_of(k) in [ABSENT, OUTDATED])


## Queues these packs, after those the game cannot do without.
func fetch(keys: Array) -> void:
	error = ""
	for key: String in BASE + keys:
		if find(key) and state_of(key) in [ABSENT, OUTDATED]:
			_queue.append(key)
	_note_queue()


## Leaves these packs for later; what has been received is kept.
func cancel(keys: Array) -> void:
	error = ""
	if job and _queue[0] in keys:
		job.close(true)
		job = null
	_queue.assign(_queue.filter(func(k: String) -> bool: return not k in keys))
	_note_queue()


## After a failure, goes on with the queue.
func retry() -> void:
	error = ""
	if list.is_empty():
		refresh()
	change.emit()


# -------------------------------------------------------------------- the list

## Asks GitHub for the current list; without a network, the last one known serves.
func refresh() -> void:
	if reading or not PackDownload.safe(address) or OS.has_environment("GAME_TEST") and address == ADDRESS:  # tests stay on this computer
		return
	reading = true
	if _request == null:
		_request = HTTPRequest.new()
		_request.timeout = 15.0
		_request.body_size_limit = 1 << 20
		_request.max_redirects = 0  # one of them could lead to an address that is not secure
		_request.request_completed.connect(_on_list)
		add_child(_request)
	if _request.request(address, ["User-Agent: project-valley"]) != OK:
		_on_list(HTTPRequest.RESULT_CANT_CONNECT, 0, [], PackedByteArray())


func _on_list(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	reading = false
	var text := body.get_string_from_utf8()
	if result == HTTPRequest.RESULT_SUCCESS and code == 200 and _read_list(text):
		_store("manifest.json", JSON.parse_string(text))
		if job and find(_queue[0]).get("version") != _job_version:
			job.close(true)
			job = null
		_queue.assign(_queue.filter(func(k: String) -> bool: return not find(k).is_empty()))
	elif list.is_empty():
		error = tr("The list of the scenery could not be read. Check the Internet connection.")
	change.emit()


## Takes this manifest if it is sound.
func _read_list(text: String) -> bool:
	var m := _read(text)
	var packs: Variant = m.get("packs")
	if int(m.get("format", 0)) != FORMAT or not packs is Array or packs.is_empty():
		return false
	if not packs.all(_is_sound):
		return false
	list = packs
	program = str(m.get("program", ""))
	_base_address = str(m.get("base", ""))
	if _base_address == "":
		_base_address = address.get_base_dir()
	return true


## Whether a line of the list describes a pack.
static func _is_sound(p: Variant) -> bool:
	if not p is Dictionary or float(p.get("size", 0)) <= 0.0 or float(p.get("unpacked", 0)) <= 0.0:
		return false
	return SHAPES.keys().all(func(field: String) -> bool: return RegEx.create_from_string(SHAPES[field]).search(str(p.get(field))) != null)


static func _read(text: String) -> Dictionary:
	var j := JSON.new()
	return j.data if text != "" and j.parse(text) == OK and j.data is Dictionary else {}


func _store(file: String, content: Dictionary) -> void:
	SafeFile.write(folder + file, JSON.stringify(content, " "))


func _note_queue() -> void:
	_store("queue.json", {keys = _queue})
	change.emit()


## For a start where a new version is only half there. Not the list itself, which may already name that version.
func _note_in_use() -> void:
	_store("in_use.json", {packs = _in_use.values()})


# --------------------------------------------------------------- the files

func _path(p: Dictionary) -> String:
	return "%s%s-%s.pck" % [folder, p.key, p.version]


## The files of a pack, whatever their version.
func _any_version(key: String) -> bool:
	var shape := RegEx.create_from_string("^" + key + "-[0-9a-f]{12}\\.pck$")
	return Array(DirAccess.get_files_at(folder)).any(func(f: String) -> bool: return shape.search(f) != null)


## Every pack present on the disk is there in its latest version.
func _complete() -> bool:
	return list.all(func(p: Dictionary) -> bool: return FileAccess.file_exists(_path(p)) or not _any_version(p.key))


func _mount_all(packs: Array) -> void:
	for p: Dictionary in packs:
		if FileAccess.file_exists(_path(p)):
			_mount(p)


## The files of the program always win over those of a pack.
func _mount(p: Dictionary) -> void:
	if not ProjectSettings.load_resource_pack(_path(p), false):
		push_error("Unreadable pack: " + _path(p))
		DirAccess.remove_absolute(_path(p))  # it will be downloaded again
		return
	_in_use[p.key] = p
	var listing := _read(FileAccess.get_file_as_string("res://packs/%s-%s.json" % [p.key, p.version]))
	for t: String in listing.get("tiles", []):
		_tiles[t] = true
	var identifiers: Dictionary = listing.get("identifiers", {})
	for x: String in identifiers:
		if not ResourceUID.has_id(ResourceUID.text_to_id(x)):
			ResourceUID.add_id(ResourceUID.text_to_id(x), identifiers[x])


## Removes the packs, finished or not, that the list no longer names. At start-up only: a pack in use cannot be removed.
func _clean_up() -> void:
	for f in DirAccess.get_files_at(folder):
		if f.get_extension() in ["pck", "part", "tmp"] and not list.any(func(p: Dictionary) -> bool: return f.begins_with("%s-%s." % [p.key, p.version])):
			DirAccess.remove_absolute(folder + f)


func _process(_delta: float) -> void:
	if job:
		if not job.finished():
			return
		job.close()
		var key := _queue[0]
		if job.state == PackDownload.DONE:
			_queue.pop_front()
			var p := find(key)
			# a new version waits for the next start if the game already uses the previous one
			if not _in_use.has(key) and BASE.all(func(k: String) -> bool: return not _in_use.has(k) or _version_in_use(k) == find(k).version):
				_mount(p)
				_note_in_use()
				mounted.emit(key)
		else:
			error = job.error
		job = null
		_note_queue()
	elif error == "" and not _queue.is_empty() and not list.is_empty():
		var p := find(_queue[0])
		var needed := int(p.size) - PackDownload.size_of(_path(p) + ".part") + int(p.unpacked) + MARGIN
		if DirAccess.open(folder).get_space_left() < needed:
			error = tr("The disk is full.")
			change.emit()
			return
		job = PackDownload.new()
		_job_version = p.version
		job.start(_base_address.path_join(p.release).path_join(p.file), _path(p), int(p.size), int(p.unpacked), p.sha256)
		change.emit()
