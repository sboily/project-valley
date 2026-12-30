extends "res://tests/support/game_test.gd"
## What the game leaves behind: once a tile is out of reach, its file and its pictures must leave the memory; going back
## and forth, racing and playing with two players must not add anything up.
## GAME_TEST=1 Godot --headless --audio-driver Dummy --path godot --fixed-fps 60 --script res://tests/memory.gd

const FILES_OF_TILE: Array[String] = [
	"res://assets/tiles/%s.gltf", "res://assets/textures/ground/%s.jpg", "res://assets/textures/relief/%s.png", "res://assets/textures/control/%s.png"]


func run() -> void:
	open_world(60.0)
	await _settle()
	await _leave_the_first_tiles()
	await _go_there_and_back()
	await _race_and_split_the_screen()


## Leaves the game time to forget what it no longer needs.
func _settle() -> void:
	await steps(1)
	await wait_for_scenery()
	await frames(200)


func _go_to(km: float) -> void:
	world.placement.go_to(km)
	await _settle()


func _leave_the_first_tiles() -> void:
	var files: Array[String] = []
	for cell: Vector2i in world.scenery.tiles:
		for file in FILES_OF_TILE:
			files.append(file % world.scenery.installed[cell].name)
	await _go_to(30.0)
	var left := files.filter(func(file: String) -> bool: return ResourceLoader.has_cached(file))
	verify("30 km further on, %d of the %d files of the first tiles are still in memory" % [left.size(), files.size()],
		left.is_empty() and files.size() > 1000)


func _megabytes() -> float:
	return Performance.get_monitor(Performance.MEMORY_STATIC) / 1e6


func _go_there_and_back() -> void:
	var before := _megabytes()
	for km: float in [60.0, 90.0, 30.0]:
		await _go_to(km)
	verify("there and back: %.0f MB, then %.0f MB" % [before, _megabytes()], _megabytes() < before + 40.0)


func _race_and_split_the_screen() -> void:
	await _race_then_split()  # the first time, what the game keeps for good is created
	var before := Performance.get_monitor(Performance.OBJECT_COUNT)
	for i in 2:
		await _race_then_split()
	var more := int(Performance.get_monitor(Performance.OBJECT_COUNT) - before)
	verify("two more races and split screens: %d more objects" % more, more < 60)


func _race_then_split() -> void:
	world.race.start("commeres")
	await _settle()
	world.race.put_away()
	world.play_together(true)
	await _settle()
	world.play_together(false)
	await _go_to(30.0)
