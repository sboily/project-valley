extends "res://tests/support/game_test.gd"
## Downloading the scenery, from a small web server held by this test: list, redirection, interrupted connection, resumed
## download, damaged file, pack that holds more than scenery, new version, mounting. Nothing goes out on the network.
## GAME_TEST=1 Godot --headless --audio-driver Dummy --path godot --script res://tests/packs.gd

const WebServer := preload("res://tests/support/web_server.gd")
const PORT := 8765
const FIRST_VERSION := "0123456789ab"
const SECOND_VERSION := "ba9876543210"
const UPDATED := "c0ffee000000"  ## version of the packs that received one more part
const INTRUDER_VERSION := "bad000000bad"
const IMAGE := "uid://b3r0jf4dbvuz"  ## identifier that the first pack brings along
const BLOCK := 100000  ## (bytes)
const LONGEST := 40.0  ## wait for a download (s); a few seconds are enough, unless the computer is very busy

var server := WebServer.new()
var packs: Node  ## the "Packs" singleton under test, not the one of the game
var large := PackedByteArray()  ## a content that does not compress
var core: Dictionary  ## the packs on the server, as the list describes them
var map: Dictionary
var first_stretch: Dictionary
var second_stretch: Dictionary
var music: Dictionary  ## an "extra": the route does without it
var program := "0.0.1"  ## the latest version of the program, according to the server


func run() -> void:
	folder = OS.get_cache_dir().path_join("project-valley-test-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder.path_join("packs"))
	verify("web server of the test", server.start(PORT))
	_publish_first_version()
	await _refuse_a_suspicious_list()
	await _read_the_list()
	await _refuse_a_redirected_list()
	await _download_through_trouble()
	_check_what_is_mounted()
	await _refuse_a_pack_with_a_script()
	await _close_halfway_and_go_on()
	await _come_from_an_older_game()
	await _update()
	await _install_a_pack_in_two_parts()
	await _install_an_extra()
	await _install_a_side_road()
	await _do_without_network()
	await _do_without_the_list()
	_refuse_unsafe_addresses()
	_compare_versions()
	_remove(folder)


## Goes on serving until the condition is met; false if it takes longer than this (s).
func _until(condition: Callable, longest := LONGEST) -> bool:
	var end := Time.get_ticks_msec() + longest * 1000.0
	while not condition.call():
		server.serve()
		await process_frame
		if Time.get_ticks_msec() > end:
			return false
	return true


func _until_list_read() -> void:
	await _until(func() -> bool: return not packs.reading)


# ------------------------------------------------------------------ on the server

## A pack holding these files (path -> content), in the format of "workshop packs".
func _pack(content: Dictionary) -> Dictionary:
	var raw_file := folder.path_join("raw.pck")
	var packer := PCKPacker.new()
	packer.pck_start(raw_file)
	for path: String in content:
		packer.add_file_from_buffer(path, content[path])
	packer.flush()
	var raw := FileAccess.get_file_as_bytes(raw_file)
	var packed := "PVP1".to_ascii_buffer()
	for start in range(0, raw.size(), BLOCK):
		var block := raw.slice(start, start + BLOCK)
		var compressed := block.compress(FileAccess.COMPRESSION_ZSTD)
		var sizes := PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0])
		sizes.encode_u32(0, block.size())
		sizes.encode_u32(4, compressed.size())
		packed.append_array(sizes)
		packed.append_array(compressed)
	return {bytes = packed, unpacked_size = raw.size()}


## Puts a pack on the server and returns its line in the list. description: what it says of itself.
func _publish(key: String, version: String, content: Dictionary, description := {}) -> Dictionary:
	return {key = key, title = key, version = version, parts = [_publish_part(key, version, content, description)]}


## The same pack after an update that only brings these files.
func _publish_update(pack: Dictionary, content: Dictionary, description := {}) -> Dictionary:
	return pack.merged({version = UPDATED, parts = pack.parts + [_publish_part(pack.key, SECOND_VERSION, content, description)]}, true)


func _publish_part(key: String, version: String, content: Dictionary, description: Dictionary) -> Dictionary:
	content["res://packs/%s-%s.json" % [key, version]] = JSON.stringify(description).to_utf8_buffer()
	var pack := _pack(content)
	var release := "scenery-%s" % version.left(2)
	var file := "%s-%s.pvp" % [key, version]
	server.files["/%s/%s" % [release, file]] = pack.bytes
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(pack.bytes)
	return {release = release, version = version, file = file, size = pack.bytes.size(), unpacked = pack.unpacked_size, sha256 = hashing.finish().hex_encode()}


func _publish_list(lines: Array, base := "", extras: Array = [], branches: Array = []) -> void:
	var content := {format = packs.FORMAT, program = program, base = base, packs = lines, extras = extras, branches = branches}
	server.files["/list.json"] = JSON.stringify(content).to_utf8_buffer()


func _publish_first_version() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 7
	var noise := PackedInt32Array()
	for i in 200000:
		noise.append(random.randi())
	large = noise.to_byte_array()
	core = _publish("core", FIRST_VERSION,
		{"res://assets/packs_test/core.txt": "core 1".to_utf8_buffer()},
		{identifiers = {IMAGE: "res://assets/packs_test/core.txt"}})
	map = _publish("map", FIRST_VERSION, {"res://assets/packs_test/map.bin": large})
	first_stretch = _publish("km-000-010", FIRST_VERSION, {"res://assets/packs_test/a.bin": large}, {tiles = ["1_1", "1_2"]})
	second_stretch = _publish("km-010-020", FIRST_VERSION, {"res://assets/packs_test/b.bin": large}, {tiles = ["2_1"]})


# ------------------------------------------------------------------ the first download

## A "Packs" singleton of its own, as the game creates one at each start; the previous one is closed.
func _start_game() -> void:
	_close_game()
	OS.set_environment("PACKS", folder.path_join("packs"))
	OS.set_environment("PACKS_ADDRESS", server.address("/list.json"))
	packs = load("res://src/packs/packs.gd").new()
	root.add_child(packs)


func _close_game() -> void:
	if is_instance_valid(packs):
		packs.free()


func _refuse_a_suspicious_list() -> void:
	_start_game()
	_publish_list([_with_part(core, {file = "../core.pvp"})])
	verify("not playable without scenery", not packs.playable() and not packs.local)
	await _until_list_read()
	verify("a list with a suspicious file name is refused: %s" % packs.error, packs.list.is_empty() and packs.error != "")
	_publish_list([_with_part(core, {release = "../scenery-1"})])
	packs.retry()
	await _until_list_read()
	verify("a suspicious release name, too", packs.list.is_empty() and packs.error != "")


## The same pack, with something else in its first part.
func _with_part(pack: Dictionary, changes: Dictionary) -> Dictionary:
	return pack.merged({parts = [pack.parts[0].merged(changes, true)]}, true)


## Address of the latest part of a pack.
func _path(pack: Dictionary) -> String:
	return "/%s/%s" % [pack.parts[-1].release, pack.parts[-1].file]


func _read_the_list() -> void:
	_publish_list([core, map, first_stretch, second_stretch], server.address(WebServer.MOVED))
	packs.retry()
	await _until_list_read()
	verify("list read: %d packs, %d stretches" % [packs.list.size(), packs.sections().size()],
		packs.list.size() == 4 and packs.sections().size() == 2 and packs.error == "")
	verify("latest version of the program known", packs.program == program and not ProgramVersion.is_newer(packs.program))


## A redirection could lead to an address that is not encrypted.
func _refuse_a_redirected_list() -> void:
	var before := server.asked.count("/list.json 0")
	packs.address = server.address(WebServer.MOVED + "list.json")
	packs.refresh()
	await _until_list_read()
	verify("a redirected list is not followed", server.asked.count("/list.json 0") == before and packs.list.size() == 4)
	packs.address = server.address("/list.json")


## One connection is cut, one file arrives damaged.
func _download_through_trouble() -> void:
	server.cut_after[_path(map)] = 300000
	var stretch_path := _path(first_stretch)
	var sound: PackedByteArray = server.files[stretch_path]
	var damaged := sound.duplicate()
	damaged[5000] ^= 0xFF
	server.files[stretch_path] = damaged
	packs.fetch([first_stretch.key])
	verify("the packs always needed come first: %s" % [packs._queue], Array(packs._queue) == ["core", "map", "km-000-010"])
	await _until(func() -> bool: return packs._in_use.has("map"))
	var resumed := server.asked.filter(func(request: String) -> bool: return request.begins_with(_path(map)) and not request.ends_with(" 0"))
	verify("cut connection resumed where it stopped: %s" % [resumed], resumed.size() == 1)
	var from_start := stretch_path + " 0"
	await _until(func() -> bool: return server.asked.count(from_start) > 0)
	server.files[stretch_path] = sound
	var playable := await _until(func() -> bool: return packs.playable())
	verify("damaged file fetched again, then playable", playable and packs.error == "" and server.asked.count(from_start) == 2)


func _check_what_is_mounted() -> void:
	verify("files of the packs readable",
		FileAccess.get_file_as_string("res://assets/packs_test/core.txt") == "core 1" and FileAccess.get_file_as_bytes("res://assets/packs_test/a.bin") == large)
	verify("identifier of an image known", ResourceUID.get_id_path(ResourceUID.text_to_id(IMAGE)) == "res://assets/packs_test/core.txt")
	verify("tiles: 1_2 there, 2_1 missing", packs.has_tile("1_2") and not packs.has_tile("2_1"))
	verify("still missing: %s" % [packs.missing()], packs.missing() == ["km-010-020"])


## Whatever Godot would accept from it, a pack may only bring scenery.
func _refuse_a_pack_with_a_script() -> void:
	var intruder := _publish(second_stretch.key, INTRUDER_VERSION,
		{"res://assets/packs_test/b.bin": large, "res://src/world/world.gd": "stolen".to_utf8_buffer()}, {tiles = ["2_1"]})
	_publish_list([core, map, first_stretch, intruder])
	packs.refresh()
	await _until_list_read()
	packs.fetch([intruder.key])
	await _until(func() -> bool: return packs.error != "")
	verify("a pack that holds a script is refused: %s" % packs.error, not packs.has_tile("2_1") and packs.state_of(intruder.key) != packs.READY)
	verify("the program is untouched", FileAccess.get_file_as_string("res://src/world/world.gd").begins_with("class_name World"))
	packs.cancel([intruder.key])
	_publish_list([core, map, first_stretch, second_stretch])
	packs.refresh()
	await _until_list_read()


# ------------------------------------------------------------------ the next ones

## Closed in the middle of a download, the game goes on by itself at the next start.
func _close_halfway_and_go_on() -> void:
	server.cut_after[_path(second_stretch)] = 200000
	packs.fetch([second_stretch.key])
	await _until(func() -> bool: return packs.job != null and packs.job.received >= 200000)
	_close_game()
	var kept := PackDownload.size_of(folder.path_join("packs/km-010-020-%s.pck.part" % FIRST_VERSION))
	verify("closed halfway, %d bytes kept" % kept, kept >= 200000 and kept < int(second_stretch.parts[0].size))
	_start_game()
	verify("playable at once at the next start", packs.playable() and packs.has_tile("1_1"))
	var arrived := await _until(func() -> bool: return packs.has_tile("2_1"))
	verify("the download goes on by itself", arrived and packs.missing().is_empty() and server.asked.has("%s %d" % [_path(second_stretch), kept]))


## Up to version 0.1.2, a pack was a single file and the list had another format.
func _come_from_an_older_game() -> void:
	_close_game()
	var lines := [core, map, first_stretch, second_stretch].map(func(pack: Dictionary) -> Dictionary:
		return {key = pack.key, title = pack.title}.merged(pack.parts[0]))
	_write("manifest.json", JSON.stringify({format = 2, program = program, base = "", packs = lines}))
	_write("in_use.json", JSON.stringify({packs = lines}))
	server.asked.clear()
	_start_game()
	verify("the packs of an older game serve at once", packs.playable() and packs.has_tile("2_1") and packs.release_in_use() == 1)
	await _until_list_read()
	verify("they are up to date for the new one",
		packs.list.size() == 4 and packs.missing().is_empty() and not packs.to_restart() and server.asked == ["/list.json 0"])


func _write(file: String, text: String) -> void:
	var writing := FileAccess.open(folder.path_join("packs").path_join(file), FileAccess.WRITE)
	writing.store_string(text)
	writing.close()


## A new version is used only once every pack in use has its own. The map gets one more part, the stretch is replaced.
func _update() -> void:
	var new_map := _publish_update(map, {"res://assets/packs_test/more.txt": "more".to_utf8_buffer()})
	var new_stretch := _publish("km-000-010", SECOND_VERSION, {"res://assets/packs_test/a.bin": large}, {tiles = ["1_1", "1_3"]})
	_publish_list([core, new_map, new_stretch, second_stretch])
	_start_game()
	await _until_list_read()
	verify("two packs to update: %s" % [packs.missing()],
		packs.missing() == ["map", "km-000-010"] and packs.outdated() == packs.missing() and packs.playable())
	var weight := int(new_map.parts[1].size)
	verify("only the new part of the map is to come: %d bytes" % weight,
		packs.remaining(["map"]) == weight and packs.size_of_update("map") == weight and weight < 5000)
	packs.fetch(["map"])
	await _until(func() -> bool: return packs.state_of("map") == packs.READY)
	verify("the game keeps the versions that go together", _version_in_use("map") == FIRST_VERSION and not packs.to_restart())
	_start_game()
	verify("half updated: the previous version still serves",
		_version_in_use("map") == FIRST_VERSION and _version_in_use("km-000-010") == FIRST_VERSION and packs.playable())
	await _until_list_read()
	packs.fetch(packs.missing())
	await _until(func() -> bool: return not packs.busy())
	verify("everything received: to be used at the next start", packs.to_restart() and _version_in_use("map") == FIRST_VERSION)
	_start_game()
	verify("new version in use, the previous one removed",
		_version_in_use("map") == UPDATED and packs.has_tile("1_3") and _outdated_files().is_empty() and packs.missing().is_empty())
	verify("the new part of the map serves", FileAccess.get_file_as_string("res://assets/packs_test/more.txt") == "more")


## Installed after an update came out: the whole pack, then the update, whose files win.
func _install_a_pack_in_two_parts() -> void:
	var c := "res://assets/packs_test/c.txt"
	var d := "res://assets/packs_test/d.txt"
	var whole := _publish("km-020-030", FIRST_VERSION, {c: "old".to_utf8_buffer(), d: "same".to_utf8_buffer()}, {tiles = ["3_1", "3_2"]})
	var updated := _publish_update(whole, {c: "new".to_utf8_buffer()}, {tiles = ["3_1", "3_3"]})
	_publish_list(packs.list + [updated])
	packs.refresh()
	await _until_list_read()
	verify("both parts are to come", packs.remaining([updated.key]) == int(whole.parts[0].size) + int(updated.parts[1].size))
	packs.fetch([updated.key])
	var arrived := await _until(func() -> bool: return packs.has_tile("3_3"))
	verify("a pack in two parts joins the game", arrived and packs.missing().is_empty() and not packs.to_restart())
	verify("the update wins, the rest stays", FileAccess.get_file_as_string(c) == "new" and FileAccess.get_file_as_string(d) == "same")
	verify("the tiles are those of the update", packs.has_tile("3_1") and not packs.has_tile("3_2"))


## The music of the radio: offered with the rest, but neither a stretch of the route nor an update.
func _install_an_extra() -> void:
	music = _publish("music", FIRST_VERSION, {"res://assets/packs_test/music.txt": "tune".to_utf8_buffer()}, {identifiers = {}})
	var sections: int = packs.sections().size()
	_publish_list(packs.list, "", [_with_part(music, {file = "../music.pvp"})])
	packs.refresh()
	await _until_list_read()
	verify("a suspicious extra: the list is refused", packs.extras().is_empty())
	_publish_list(packs.list, "", [music])
	packs.refresh()
	await _until_list_read()
	verify("an extra is offered, apart from the stretches", packs.missing() == ["music"] and packs.outdated().is_empty()
		and packs.sections().size() == sections and packs.extras().size() == 1 and packs.playable() and not packs.to_restart())
	var scenery: Array = packs.list.slice(0, -1)
	_publish_list([_publish_update(core, {"res://assets/packs_test/late.txt": "late".to_utf8_buffer()})] + scenery.slice(1), "", [music])
	packs.refresh()
	await _until_list_read()
	var arrived := {}
	packs.mounted.connect(func(key: String) -> void: arrived[key] = true)
	packs.fetch(["music"])
	await _until(func() -> bool: return arrived.has("music") or not packs.busy())
	verify("it joins the game at once, an update of the scenery being out or not",
		FileAccess.get_file_as_string("res://assets/packs_test/music.txt") == "tune" and packs.outdated() == ["core"])
	_start_game()
	verify("it is still there at the next start", _version_in_use("music") == FIRST_VERSION and packs.playable())
	await _until_list_read()
	_publish_list(scenery, "", [music])
	packs.refresh()
	await _until_list_read()
	verify("nothing is missing any more", packs.missing().is_empty() and not packs.to_restart())


## A side road is an extra that brings along the stretch of the route it leaves from.
func _install_a_side_road() -> void:
	var stretch := _publish("km-030-040", FIRST_VERSION, {"res://assets/packs_test/e.txt": "e".to_utf8_buffer()}, {tiles = ["4_1"]})
	var climb := _publish("climb", FIRST_VERSION, {"res://assets/packs_test/f.txt": "f".to_utf8_buffer()})
	var scenery: Array = packs.list.slice(0, -1) + [stretch]
	_publish_list(scenery, "", [music], [climb.merged({needs = ["../km"]})])
	packs.refresh()
	await _until_list_read()
	verify("a side road that needs something suspicious: the list is refused", packs.find("climb").is_empty())
	climb.merge({needs = [stretch.key], length = 9})
	_publish_list(scenery, "", [music], [climb])
	packs.refresh()
	await _until_list_read()
	var sections: Array = packs.sections().map(func(p: Dictionary) -> String: return p.key)
	verify("a side road is offered with the extras", "climb" not in sections and packs.extras().size() == 2 and not packs.in_use("climb"))
	packs.fetch(["climb"])
	await _until(func() -> bool: return packs.in_use("climb") or not packs.busy())
	verify("it brings along the stretch it leaves from", packs.in_use("climb") and packs.has_tile("4_1") and packs.missing().is_empty())
	_start_game()
	verify("both are still there at the next start", packs.in_use("climb") and packs.has_tile("4_1"))


func _version_in_use(key: String) -> String:
	return packs._in_use[key].version if packs._in_use.has(key) else ""


## What is left of the stretch that was replaced.
func _outdated_files() -> Array:
	return Array(DirAccess.get_files_at(folder.path_join("packs"))).filter(func(file: String) -> bool:
		return FIRST_VERSION in file and "km-000" in file)


func _do_without_network() -> void:
	server.stop()
	_start_game()
	await _until_list_read()
	verify("without a network, what is installed serves", packs.playable() and packs.error == "")


## The list kept on the disk is damaged: what is installed still serves, tiles included.
func _do_without_the_list() -> void:
	_write("manifest.json", "{\"packs\": [")
	_start_game()
	await _until_list_read()
	verify("with a damaged list, too", packs.playable() and packs.has_tile("1_3") and packs.has_tile("2_1"))
	_close_game()


func _refuse_unsafe_addresses() -> void:
	var refused: Array[String] = ["http://example.org/a", "http://127.0.0.1.example.org/a", "file:///etc/passwd"]
	verify("only encrypted connections", PackDownload.safe("https://example.org/a") and not refused.any(PackDownload.safe))


func _compare_versions() -> void:
	var newer: Array[String] = ["1.2.4", "1.10.0", "2.0.0"]
	var not_newer: Array[String] = ["1.2.3", "1.2.2", "1.1.9", "0.9.9", "", "2", "2.0", "2.0.0-beta", "9.9.9 ", "a.b.c"]
	verify("a newer version is recognised", newer.all(func(v: String) -> bool: return ProgramVersion.is_newer(v, "1.2.3")))
	verify("the same, an older or a strange one is not", not not_newer.any(func(v: String) -> bool: return ProgramVersion.is_newer(v, "1.2.3")))
	verify("the version of this program has three numbers", ProgramVersion.is_newer(ProgramVersion.current(), "0.0.0"))


func _remove(place: String) -> void:
	for file in DirAccess.get_files_at(place):
		DirAccess.remove_absolute(place.path_join(file))
	for inner in DirAccess.get_directories_at(place):
		_remove(place.path_join(inner))
	DirAccess.remove_absolute(place)
