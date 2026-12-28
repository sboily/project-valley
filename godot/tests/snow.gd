extends "res://tests/support/game_test.gd"
## Winter: snow comes with altitude, spares the road up to La Grave, then covers it more and more; it lengthens
## braking; everything goes away with summer.
## GAME_TEST=1 SEASON=2 TRAFFIC=0 Godot --headless --audio-driver Dummy --fixed-fps 60 --path godot --script
## res://tests/snow.gd

const PASS := 88.2  ## near the Col du Lautaret (km)
const BELOW_LA_GRAVE := 70.2  ## (km)
const PLACES: Array[float] = [0, 20, 50, 62, 70, 74, 77, 78.4, 79.7, 80.5, 82, 84, 86, 88, 89.5, 90.5, 93, 96, 98, 101, 104, 108, 112, 115.5]  ## (km)
const BRAKING_FROM := 60.0 / 3.6  ## (m/s)

var season: Node
var plants: GDScript


func run() -> void:
	plants = load("res://src/world/plants.gd")
	open_world(PASS)
	season = world.season
	await _arrive()
	_print_the_coat()
	_check_the_valley()
	_check_the_pass()
	var winter := [await _stop_from_60(PASS), await _stop_from_60(BELOW_LA_GRAVE)]
	settings.adjust("season", 0)
	await _arrive()
	var bare: bool = season.snow_coat(2000.0) == 0.0 and _on_road(88.0) == 0.0
	verify("summer clears everything", bare and _snow_banks() == 0 and not plants._winter)
	var summer := [await _stop_from_60(PASS), await _stop_from_60(BELOW_LA_GRAVE)]
	verify("stopping from 60 km/h at the pass: %.0f m on snow, %.0f m in summer" % [winter[0], summer[0]],
		winter[0] > summer[0] * 1.6 and winter[0] < summer[0] * 3.0)
	verify("below La Grave, braking unchanged: %.1f m in winter, %.1f m in summer" % [winter[1], summer[1]], absf(winter[1] - summer[1]) < 0.6)


func _arrive() -> void:
	await wait_for_scenery()
	await steps(60)


# ------------------------------------------------------------------ the coat, from 0 to 1

func _place(km: float) -> Vector3:
	return world.points[point_at(km)] - world.offset


func _on_road(km: float) -> float:
	return season.road_snow(_place(km))


func _on_ground(km: float) -> float:
	return season.snow_coat(_place(km).y)


func _snow_banks() -> int:
	return world.find_children("snowdrifts", "MeshInstance3D", true, false).size()


func _print_the_coat() -> void:
	for km in PLACES:
		print("  km %s: %.2f on the ground, %.2f on the road" % [km, _on_ground(km), _on_road(km)])


func _check_the_valley() -> void:
	verify("no snow on the road from Grenoble to La Grave", range(0, 770).all(func(tenth: int) -> bool: return _on_road(tenth / 10.0) == 0.0))
	verify("the snow on the ground starts around Le Bourg-d'Oisans", _on_ground(48.0) < 0.1 and _on_ground(70.0) > 0.2 and _on_ground(77.0) > 0.9)


func _check_the_pass() -> void:
	var climb: Array = [78.6, 79.7, 80.5, 81.5, 82.5, 84.0, 85.5].map(_on_road)
	var more_and_more := range(1, climb.size()).all(func(i: int) -> bool: return climb[i] > climb[i - 1] or climb[i] == 1.0)
	var text := ", ".join(climb.map(func(share: float) -> String: return "%.2f" % share))
	verify("more and more on the road after La Grave (%s)" % text, more_and_more and climb[0] < 0.15 and climb[-1] > 0.85)
	verify("white road at the pass and at Le Monêtier", _on_road(88.0) > 0.95 and _on_road(95.0) > 0.9 and _on_road(101.0) > 0.6)
	var way_down := [101.0, 106.0, 110.0, 115.5].map(_on_road)
	verify("less and less down to Briançon (%.2f, %.2f, %.2f, %.2f)" % way_down, range(1, 4).all(func(i: int) -> bool: return way_down[i] < way_down[i - 1]))
	verify("dry road under the gallery of the pass (%.2f)" % _on_road(89.5), _on_road(89.5) < 0.05)
	verify("snow banks at the roadside", _snow_banks() > 3)
	var bare_cells := Vector2(16, 10)  # the sheet of leafless trees is not cut like the one of summer
	verify("leafless trees", plants._winter and plants._sheets.trees[0].get_shader_parameter("cells") == bare_cells)


# ------------------------------------------------------------------ braking

## Stopping distance, in a straight line (m).
func _stop_from_60(km: float) -> float:
	world.placement.go_to(km)
	await _arrive()
	var car: RigidBody3D = world.car
	car.keyboard = false
	car.launch_at(BRAKING_FROM)
	car.brake = 1.0
	var start: Vector3 = world.world_position()
	await happens_within(10.0, func() -> bool: return car.linear_velocity.length() < 0.6)
	car.brake = 0.0
	return start.distance_to(world.world_position())
