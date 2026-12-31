extends "res://tests/support/game_test.gd"
## What makes the valley of Serre Chevalier look like itself: garden trees and flowers, roundabouts, electronic boards.
## GAME_TEST=1 TRAFFIC=0 SEASON=0 Godot --headless --audio-driver Dummy --path godot --fixed-fps 60 --script res://tests/gardens.gd

const FLOATS := 16  ## per plant in the files, see tile_dresser.gd
const HERE := 101.2  ## km, in Le Monêtier-les-Bains
const ROUNDABOUT := 109.75  ## km, Chantemerle
const WINTER := 2  ## in Settings.SEASONS
const FOLDER := "res://assets/gardens"
const LONGEST := 15  ## letters in a line of an electronic board


func run() -> void:
	open_world(HERE)
	_check_the_files()
	await wait_for_scenery()
	_check_the_road(&"trees")
	_check_the_road(&"flowers")
	_check_the_boards("")
	world.placement.go_to(ROUNDABOUT)
	await wait_for_scenery()
	_check_the_road(&"trees")
	_check_the_road(&"flowers")
	settings.adjust("season", WINTER)
	await frames(5)
	await wait_for_scenery()
	verify("no flower is left in winter", _groups(&"flowers").is_empty())
	verify("the garden trees are still there", _groups(&"trees").size() > 0)
	_check_the_boards("EQUIPEMENTS")


## The trees that a file replaces are among those of the forests, in order.
func _check_the_files() -> void:
	var files := Array(DirAccess.get_files_at(FOLDER)).filter(func(file: String) -> bool: return file.ends_with(".gardens"))
	var replaced := 0
	var good := true
	for file: String in files:
		var raw := FileAccess.get_file_as_bytes(FOLDER.path_join(file))
		var count := raw.decode_s32(0)
		var trees := FileAccess.get_file_as_bytes("res://assets/trees/" + file.replace(".gardens", ".trees")).size() / (FLOATS * 4)
		var ranks := raw.slice(8, 8 + raw.decode_s32(4) * 4).to_int32_array()
		replaced += ranks.size()
		for k in ranks.size():
			good = good and ranks[k] < count and (k == 0 or ranks[k] > ranks[k - 1])
		good = good and count == trees and (raw.size() - 8 - ranks.size() * 4) % (FLOATS * 4) == 0
	verify("%d tiles have gardens, which replace %d trees of their .trees files" % [files.size(), replaced], good and files.size() > 80)


func _groups(kind: StringName) -> Array:
	return get_nodes_in_group(kind).filter(func(plants: MultiMeshInstance3D) -> bool: return plants.is_visible_in_tree())


## Nothing grows on the asphalt of the route.
func _check_the_road(kind: StringName) -> void:
	var near: int = world.players[0].index
	var on_road := 0
	var count := 0
	for plants: MultiMeshInstance3D in _groups(kind):
		for k in plants.multimesh.instance_count:
			var place: Vector3 = plants.global_transform * plants.multimesh.get_instance_transform(k).origin + world.offset
			count += 1
			for i in range(near - 60, near + 60):
				var point: Vector3 = world.points[i]
				if Vector2(place.x - point.x, place.z - point.z).length() < float(world.route.width[i]) / 2.0 - 0.1 and absf(place.y - point.y) < 2.0:
					on_road += 1
					break
	verify("%d %s at km %.1f, none on the road (%d)" % [count, kind, near * float(world.route.step) / 1000.0, on_road], count > 50 and on_road == 0)


## said: a word that they must show, or nothing.
func _check_the_boards(said: String) -> void:
	var messages: Array = world.message_boards.messages_of_the_day()
	var lines: Array = messages.reduce(func(all: Array, message: PackedStringArray) -> Array: return all + Array(message), [])
	verify("there is an electronic board (%s)" % " / ".join(lines), world.message_boards.get_child_count() > 0)
	verify("its lines fit in", lines.all(func(line: String) -> bool: return line.length() <= LONGEST))
	verify("every letter is known", lines.all(func(line: String) -> bool:
		return Array(line.split("")).all(func(letter: String) -> bool: return letter in ["", " "] or DotLetters.LETTERS.has(letter))))
	verify("it tells the season", (said == "") == (not lines.has("EQUIPEMENTS")))
