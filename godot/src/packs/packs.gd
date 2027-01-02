extends Node
## The scenery, kept apart from the program: packs downloaded once, then read as if they were part of the game.
## Loaded automatically at start-up, before everything else, under the name "Packs".
##
## A manifest on GitHub lists the packs; "workshop packs" makes both. "core" and "map" are always needed; each of the
## others holds the tiles around a stretch of the route, and the road is closed where they are missing (closures.gd).
## The manifest also names the latest version of the program (program_version.gd), and "extras", which the route does
## without: the music of the radio. Games before version 0.5.0 do not look at them. The "branches" are extras too, the side
## roads (branches.gd), which games before version 0.10.0 do not know; each "needs" the pack of the route around it.
##
## A pack is made of parts: first the whole of it, then what each update has changed since. Each part is a file, in a
## release of its own, whose name carries the fingerprint of its content. An update only brings the parts that are not
## there yet, next to those in use; it serves from the next start on, once every pack in use has all its parts.
## In a copy of the project where the scenery was built with tools/build.sh, no pack is used: "local" is true.

signal change  ## the list, the queue or the state of a pack
signal mounted(key: String)  ## a pack has just joined the game

const FORMAT := 5  ## to be raised when the game can no longer read older packs, or they can no longer read it
const ADDRESS := "https://raw.githubusercontent.com/sboily/project-valley/main/packs/%d.json" % FORMAT
const BASE: Array[String] = ["core", "map"]
const MARGIN := 300 << 20  ## disk space left free (bytes)
## What the fields of a pack and of its parts must look like: they become file names and addresses.
const PACK_SHAPES := {key = "^[a-z0-9-]{1,40}$", version = "^[0-9a-f]{12}$"}
const KEY_SHAPE := {key = "^[a-z0-9-]{1,40}$"}
const PART_SHAPES := {release = "^[a-z0-9][a-z0-9.-]{0,39}$", version = "^[0-9a-f]{12}$", sha256 = "^[0-9a-f]{64}$", file = "^[A-Za-z0-9_-]+\\.pvp$"}
enum {ABSENT, OUTDATED, WAITING, BUSY, READY}

var local := FileAccess.file_exists("res://assets/route.json") and not OS.has_environment("PACKS")
var folder := OS.get_environment("PACKS").path_join("") if OS.has_environment("PACKS") else "user://packs/"  ## PACKS and PACKS_ADDRESS: for the tests
var address := OS.get_environment("PACKS_ADDRESS") if OS.has_environment("PACKS_ADDRESS") else ADDRESS
var list: Array = []  ## the packs of the latest manifest known, extras last
var program := ""  ## the latest version of the program, according to it
var error := ""  ## why the last download, or the reading of the list, failed
var reading := false  ## the list is on its way
var job: PackDownload
var _job_version := ""
var _base_address := ""
var _extras: Array = []  ## keys of the packs that the route does without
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
	return local or (BASE.all(func(k: String) -> bool: return _in_use.has(k)) and not _tiles.is_empty())


func has_tile(tile_name: String) -> bool:
	return local or _tiles.has(tile_name)


## This pack is part of the game, with those it needs.
func in_use(key: String) -> bool:
	return local or _in_use.has(key) and _needs(_in_use[key]).all(func(k: String) -> bool: return _in_use.has(k))


static func _needs(p: Dictionary) -> Array:
	return p.get("needs", [])


## The packs that hold stretches of the route.
func sections() -> Array:
	return list.filter(func(p: Dictionary) -> bool: return not p.key in BASE and not p.key in _extras)


func extras() -> Array:
	return list.filter(func(p: Dictionary) -> bool: return p.key in _extras)


func find(key: String) -> Dictionary:
	for p: Dictionary in list:
		if p.key == key:
			return p
	return {}


func state_of(key: String) -> int:
	if key in _queue:
		return BUSY if job and _queue[0] == key else WAITING
	var p := find(key)
	if p and _missing_parts(p).is_empty():
		return READY
	return OUTDATED if _any_version(key) else ABSENT


## Everything on the disk is up to date, but the game still uses the previous version: see Menu.quit.
func to_restart() -> bool:
	return _queue.is_empty() and _complete() and list.any(func(p: Dictionary) -> bool:
		return _missing_parts(p).is_empty() and _version_in_use(p.key) != p.version)


func _version_in_use(key: String) -> String:
	return _in_use[key].version if _in_use.has(key) else ""


## The number of the latest scenery release among the packs in use: 12 for "scenery-12"; 0 without any.
func release_in_use() -> int:
	var latest := 0
	for p: Dictionary in _in_use.values():
		for part: Dictionary in _parts(p):
			latest = maxi(latest, str(part.get("release", "")).get_slice("-", 1).to_int())
	return latest


## Size of what the latest version of a pack adds to the one in use: all of it if none is (bytes).
func size_of_update(key: String) -> int:
	var there := _parts(_in_use.get(key, {})).map(func(part: Dictionary) -> String: return part.get("version", ""))
	var total := 0
	for part: Dictionary in _parts(find(key)):
		if not part.get("version") in there:
			total += int(part.get("size", 0))
	return total


## Bytes still to download for these packs.
func remaining(keys: Array) -> int:
	var total := 0
	for key: String in keys:
		var p := find(key)
		for part: Dictionary in _missing_parts(p) if p else []:
			total += int(part.size) - PackDownload.size_of(_path(key, part) + ".part")
	return total


func busy() -> bool:
	return not _queue.is_empty() and error == ""


## What is still to come, in order.
func queued() -> Array:
	return _queue.duplicate()


## Those among the packs to come without which one cannot drive: the ones always needed, then the first stretch.
func awaited() -> Array:
	if playable():
		return []
	var stretches := _queue.filter(func(k: String) -> bool: return not k in BASE and not k in _extras)
	return BASE + stretches.slice(0, 1)


## Size on the disk of what is still missing of these packs (bytes).
func size_unpacked(keys: Array) -> int:
	return _parts_to_come(keys).reduce(func(sum: int, part: Dictionary) -> int: return sum + int(part.get("unpacked", 0)), 0)


## Disk space needed to install these packs: all of them once unpacked, and the largest file received (bytes).
func room_for(keys: Array) -> int:
	return MARGIN + size_unpacked(keys) + _parts_to_come(keys).reduce(func(largest: int, part: Dictionary) -> int: return maxi(largest, int(part.size)), 0)


func _parts_to_come(keys: Array) -> Array:
	var parts := []
	for key: String in keys:
		var p := find(key)
		parts.append_array(_missing_parts(p) if p else [])
	return parts


func free_space() -> int:
	return DirAccess.open(folder).get_space_left()


## The stretch without which the road is closed at this kilometre: the nearest of those that the game does not have; {} if it has them all
## around there, and the road is closed for another reason.
func missing_section(km: float) -> Dictionary:
	const REACH := 6.0  # tiles do not stop exactly at the kilometres of the list (km)
	var nearest := {}
	var shortest := REACH
	for p: Dictionary in sections():
		var apart := maxf(maxf(float(p.get("from", INF)) - km, km - float(p.get("to", -INF))), 0.0)
		if apart < shortest and not in_use(p.key):
			shortest = apart
			nearest = p
	return nearest


## The packs of which a newer version is out.
func outdated() -> Array:
	return missing().filter(func(k: String) -> bool: return state_of(k) == OUTDATED)


## All the packs that are missing or out of date.
func missing() -> Array:
	return list.map(func(p: Dictionary) -> String: return p.key).filter(func(k: String) -> bool: return state_of(k) in [ABSENT, OUTDATED])


## Queues these packs, after those they cannot do without: for an extra, only those it names.
func fetch(keys: Array) -> void:
	error = ""
	var first := []
	for key: String in keys:
		first += _needs(find(key))
	if not (keys + first).all(func(k: String) -> bool: return k in _extras):
		first = BASE + first
	for key: String in first + keys:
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
		if job and not _parts(find(_queue[0])).any(func(part: Dictionary) -> bool: return part.get("version") == _job_version):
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
	var more: Variant = m.get("extras", [])
	var side_roads: Variant = m.get("branches", [])
	if int(m.get("format", 0)) != FORMAT or not packs is Array or packs.is_empty() or not more is Array or not side_roads is Array:
		return false
	if not (packs + side_roads + more).all(_is_sound):
		return false
	more = side_roads + more
	list = packs + more
	_extras = more.map(func(p: Dictionary) -> String: return p.key)
	program = str(m.get("program", ""))
	_base_address = str(m.get("base", ""))
	if _base_address == "":
		_base_address = address.get_base_dir()
	return true


## Whether a line of the list describes a pack.
static func _is_sound(p: Variant) -> bool:
	if not p is Dictionary or not p.get("parts") is Array or p.parts.is_empty() or not _has_shapes(p, PACK_SHAPES):
		return false
	if not p.get("needs", []) is Array or not _needs(p).all(func(k: Variant) -> bool: return _has_shapes({key = k}, KEY_SHAPE)):
		return false
	return p.parts.all(func(part: Variant) -> bool:
		return part is Dictionary and float(part.get("size", 0)) > 0.0 and float(part.get("unpacked", 0)) > 0.0 and _has_shapes(part, PART_SHAPES))


static func _has_shapes(described: Dictionary, shapes: Dictionary) -> bool:
	return shapes.keys().all(func(field: String) -> bool: return RegEx.create_from_string(shapes[field]).search(str(described.get(field))) != null)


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

## The parts of a pack, the oldest first. Before version 0.1.3, a pack was a single file, described by its own line.
static func _parts(p: Dictionary) -> Array:
	return p.get("parts", [p])


func _path(key: String, part: Dictionary) -> String:
	return "%s%s-%s.pck" % [folder, key, part.version]


func _missing_parts(p: Dictionary) -> Array:
	return _parts(p).filter(func(part: Dictionary) -> bool: return not FileAccess.file_exists(_path(p.key, part)))


## Whether some file of a pack is there, whatever its version.
func _any_version(key: String) -> bool:
	var shape := RegEx.create_from_string("^" + key + "-[0-9a-f]{12}\\.pck$")
	return Array(DirAccess.get_files_at(folder)).any(func(f: String) -> bool: return shape.search(f) != null)


## Every pack present on the disk is there in its latest version.
func _complete() -> bool:
	return list.all(func(p: Dictionary) -> bool: return _missing_parts(p).is_empty() or not _any_version(p.key))


func _mount_all(packs: Array) -> void:
	for p: Dictionary in packs:
		if _missing_parts(p).is_empty():
			_mount(p)


## A file already there is never replaced: those of the program win over those of a pack and, the latest part being
## mounted first, those of an update win over the ones they replace.
func _mount(p: Dictionary) -> void:
	var parts := _parts(p).duplicate()
	parts.reverse()
	for part: Dictionary in parts:
		if not ProjectSettings.load_resource_pack(_path(p.key, part), false):
			push_error("Unreadable pack: " + _path(p.key, part))
			SafeFile.remove(_path(p.key, part))  # it will be downloaded again
			return
	_in_use[p.key] = p
	var listing := _read(FileAccess.get_file_as_string("res://packs/%s-%s.json" % [p.key, parts[0].version]))
	for t: String in listing.get("tiles", []):
		_tiles[t] = true
	var identifiers: Dictionary = listing.get("identifiers", {})
	for x: String in identifiers:
		if not ResourceUID.has_id(ResourceUID.text_to_id(x)):
			ResourceUID.add_id(ResourceUID.text_to_id(x), identifiers[x])


## Removes the files, finished or not, that the list no longer names, and what is left of a download that came to its end.
## At start-up only: a pack in use cannot be removed.
func _clean_up() -> void:
	var named := {}
	for p: Dictionary in list:
		for part: Dictionary in _parts(p):
			named["%s-%s" % [p.key, part.version]] = true
	for f in DirAccess.get_files_at(folder):
		if not f.get_extension() in ["pck", "part", "tmp"]:
			continue
		var left_over := f.get_extension() != "pck" and FileAccess.file_exists(folder + f.get_basename())
		if left_over or not named.has(f.get_slice(".", 0)):
			DirAccess.remove_absolute(folder + f)


func _process(_delta: float) -> void:
	if job:
		if not job.finished():
			return
		job.close()
		if job.state != PackDownload.DONE:
			error = job.error
		job = null
		_note_queue()
	elif error == "" and not _queue.is_empty() and not list.is_empty():
		var missing_parts := _missing_parts(find(_queue[0]))
		if missing_parts.is_empty():
			_receive(_queue.pop_front())
		else:
			_download(_queue[0], missing_parts[0])


func _download(key: String, part: Dictionary) -> void:
	var needed := int(part.size) - PackDownload.size_of(_path(key, part) + ".part") + int(part.unpacked) + MARGIN
	if free_space() < needed:
		error = tr("The disk is full.")
	else:
		job = PackDownload.new()
		_job_version = part.version
		job.start(_base_address.path_join(part.release).path_join(part.file), _path(key, part), int(part.size), int(part.unpacked), part.sha256)
	change.emit()


## All the parts of this pack are there. An update waits for the next start if the game already uses the previous version,
## and so do the stretches that go with it; an extra goes with any.
func _receive(key: String) -> void:
	var fits := key in _extras or BASE.all(func(k: String) -> bool: return not _in_use.has(k) or _version_in_use(k) == find(k).version)
	if not _in_use.has(key) and fits:
		_mount(find(key))
		_note_in_use()
		mounted.emit(key)
	_note_queue()
