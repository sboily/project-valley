extends "res://tests/support/game_test.gd"
## The waterfalls: they lie on the rock, one sees them from the road, one hears them, and they freeze in winter.
## GAME_TEST=1 TRAFFIC=0 Godot --headless --audio-driver Dummy --path godot --fixed-fps 60 --script res://tests/waterfalls.gd

const PLACES := [[67.80, "Le Voile de la Mariée"], [75.55, "Le Saut de la Pucelle"]]  ## seen from there (km)
const QUIET := 71.5  ## far from both (km)
const DEEPEST := 0.4  ## of the water in the rock (m)
const FURTHEST := 40.0  ## from the rock, where it falls freely (m)
const EYES := 1.3  ## above the road (m)
const TALLEST := 300.0
const WINTER := 2

var falls: Node3D


func run() -> void:
	open_world(PLACES[0][0])
	world.car.keyboard = false
	falls = world.waterfalls
	verify("there are two waterfalls", falls.count() == PLACES.size())
	for i in PLACES.size():
		world.placement.go_to(PLACES[i][0])
		await wait_for_scenery()
		var waterfall: Node3D = falls.get_child(i)
		_check_the_sheets(PLACES[i][1], waterfall)
		await frames(3)
		verify("%s: one hears it from the road" % PLACES[i][1], falls.is_heard())
	await _freeze()
	world.placement.go_to(QUIET)
	await wait_for_scenery()
	await frames(3)
	verify("nothing more is heard at km %.1f" % QUIET, not falls.is_heard())


func _check_the_sheets(title: String, waterfall: Node3D) -> void:
	var lowest := INF
	var highest := -INF
	var seen := 0
	var points := 0
	for sheet: MeshInstance3D in waterfall.find_children("*", "MeshInstance3D", false, false):
		var vertices: PackedVector3Array = sheet.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for k in range(0, vertices.size(), 7):
			var p: Vector3 = sheet.global_transform * vertices[k]
			var ground := _hit(p + Vector3.UP * 60.0, p + Vector3.DOWN * TALLEST)
			points += 1
			if ground:
				var above: float = p.y - ground.position.y
				lowest = minf(lowest, above)
				highest = maxf(highest, above)
			var eye: Vector3 = world.car.global_position + Vector3.UP * EYES
			seen += int(_hit(eye, p.lerp(eye, 0.01)).is_empty())
	verify("%s: the water is %.1f to %.1f m above the rock" % [title, lowest, highest], lowest > -DEEPEST and highest < FURTHEST)
	verify("%s: nothing but trees hides %d %% of it from the road" % [title, 100 * seen / points], seen > points / 5)


func _freeze() -> void:
	settings.adjust("season", WINTER)
	await frames(4)
	var mists := falls.find_children("*", "GPUParticles3D", true, false)
	verify("no more mist in winter", mists.all(func(mist: GPUParticles3D) -> bool: return not mist.emitting))
	settings.adjust("season", 0)
	await frames(4)
	verify("it comes back in summer", mists.all(func(mist: GPUParticles3D) -> bool: return mist.emitting))


func _hit(from: Vector3, to: Vector3) -> Dictionary:
	return world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 0xFFFFFFFF, [world.car.get_rid()]))
