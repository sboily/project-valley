extends "res://tests/support/game_test.gd"
## Downloading the scenery, from a small web server held by this test: list, redirection, interrupted connection, resumed
## download, damaged file, pack that holds more than scenery, new version, mounting. Nothing goes out on the network.
## GAME_TEST=1 Godot --headless --audio-driver Dummy --path godot --script res://tests/packs.gd

const WebServer := preload("res://tests/support/web_server.gd")
const PORT := 8765
const FIRST_VERSION := "0123456789ab"
const SECOND_VERSION := "ba9876543210"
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
	await _update()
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
	content["res://packs/%s-%s.json" % [key, version]] = JSON.stringify(description).to_utf8_buffer()
	var pack := _pack(content)
	var release := "scenery-%s" % version.left(2)
	var file := "%s-%s.pvp" % [key, version]
	server.files["/%s/%s" % [release, file]] = pack.bytes
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(pack.bytes)
	return {key = key, title = key, release = release, version = version, file = file, size = pack.bytes.size(), unpacked = pack.unpacked_size,
		sha256 = hashing.finish().hex_encode()}


func _publish_list(lines: Array, base := "") -> void:
	server.files["/list.json"] = JSON.stringify({format = 2, program = program, base = base, packs = lines}).to_utf8_buffer()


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
	_publish_list([core.merged({file = "../core.pvp"}, true)])
	verify("not playable without scenery", not packs.playable() and not packs.local)
	await _until_list_read()
	verify("a list with a suspicious file name is refused: %s" % packs.error, packs.list.is_empty() and packs.error != "")
	_publish_list([core.merged({release = "../scenery-1"}, true)])
	packs.retry()
	await _until_list_read()
	verify("a suspicious release name, too", packs.list.is_empty() and packs.error != "")


func _path(pack: Dictionary) -> String:
	return "/%s/%s" % [pack.release, pack.file]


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
	verify("closed halfway, %d bytes kept" % kept, kept >= 200000 and kept < int(second_stretch.size))
	_start_game()
	verify("playable at once at the next start", packs.playable() and packs.has_tile("1_1"))
	var arrived := await _until(func() -> bool: return packs.has_tile("2_1"))
	verify("the download goes on by itself", arrived and packs.missing().is_empty() and server.asked.has("%s %d" % [_path(second_stretch), kept]))


## A new version is used only once every pack in use has its own.
func _update() -> void:
	var new_map := _publish("map", SECOND_VERSION, {"res://assets/packs_test/map.bin": large})
	var new_stretch := _publish("km-000-010", SECOND_VERSION, {"res://assets/packs_test/a.bin": large}, {tiles = ["1_1", "1_3"]})
	_publish_list([core, new_map, new_stretch, second_stretch])
	_start_game()
	await _until_list_read()
	verify("two packs to update: %s" % [packs.missing()],
		packs.missing() == ["map", "km-000-010"] and packs.outdated() == packs.missing() and packs.playable())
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
		_version_in_use("map") == SECOND_VERSION and packs.has_tile("1_3") and _outdated_files().is_empty() and packs.missing().is_empty())


func _version_in_use(key: String) -> String:
	return packs._in_use[key].version


## What is left of the packs that have a second version.
func _outdated_files() -> Array:
	return Array(DirAccess.get_files_at(folder.path_join("packs"))).filter(func(file: String) -> bool:
		return FIRST_VERSION in file and ("map" in file or "km-000" in file))


func _do_without_network() -> void:
	server.stop()
	_start_game()
	await _until_list_read()
	verify("without a network, what is installed serves", packs.playable() and packs.error == "")


## The list kept on the disk is damaged: what is installed still serves, tiles included.
func _do_without_the_list() -> void:
	var file := FileAccess.open(folder.path_join("packs/manifest.json"), FileAccess.WRITE)
	file.store_string("{\"packs\": [")
	file.close()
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
