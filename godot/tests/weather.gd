extends "res://tests/support/game_test.gd"
## The weather: grey sky, rain that falls outside but not in tunnels nor under canopies, wet road that dries, headlights,
## longer braking, fog in the valleys, snow, and a weather that changes along the road.
## GAME_TEST=1 TRAFFIC=0 Godot --headless --audio-driver Dummy --fixed-fps 60 --path godot --script res://tests/weather.gd

const VILLAGE := 100.6  ## a straight stretch in the open (km)
const TUNNEL := 55.36  ## the middle of the Tunnel des Commères (km)
const BRAKING_FROM := 70.0 / 3.6  ## (m/s)
const CLEAR := 0  ## in Settings.WEATHERS
const FAIR := 1
const OVERCAST := 2
const LIGHT_RAIN := 3
const HEAVY_RAIN := 4
const STORM := 5
const SNOW := 6
const FOG := 7
const CHANGING := 8
const PLAIN := 47.0  ## at the bottom of a valley (km)
const ABOVE := 57.2  ## the road has climbed out of it (km)
const VALLEY := 10.0  ## where it seldom snows (km)

var weather: Node


func run() -> void:
	settings._values.weather = CLEAR
	open_world(VILLAGE)
	weather = world.weather
	await wait_for_scenery()
	await _check_the_sky()
	await _check_the_rain()
	await _check_the_braking()
	await _check_the_puddles()
	await _check_the_fog()
	_check_along_the_road()
	await _check_the_shelters()
	await _check_the_winter()
	await _check_two_players()


## Waits for this weather, and for what it makes of the road in the long run.
func _choose(which: int) -> void:
	settings.adjust("weather", which)
	await seconds(12.0)
	weather.settle()
	await frames(2)


func _go_to(km: float) -> void:
	world.placement.go_to(km)
	await wait_for_scenery()
	await seconds(1.0)


func _here() -> Vector3:
	return world.car.global_position


# ------------------------------------------------------------------ the sky and the rain

func _check_the_sky() -> void:
	var sun: DirectionalLight3D = world.players[0].sun
	var air: Environment = world.players[0].ambience
	var clear_haze := air.fog_density
	verify("clear: sun, dry road, headlights off", sun.visible and weather.film == 0.0 and not world.car.headlights.lit)
	settings.adjust("weather", HEAVY_RAIN)
	var dry_under_blue_sky := true
	while weather.now.deck < 0.6:
		await process_frame
		dry_under_blue_sky = dry_under_blue_sky and weather.now.rain == 0.0
	verify("the sky closes before it rains", dry_under_blue_sky)
	await _choose(OVERCAST)
	verify("overcast: no more sun nor shadows, a dry road", not sun.visible and weather.now.deck == 1.0 and weather.film == 0.0)
	verify("the haze thickens a little", air.fog_density > clear_haze * 1.5)
	verify("headlights stay off as long as it is dry", not world.car.headlights.lit)


func _check_the_rain() -> void:
	var rainfall: Node3D = weather._rainfall
	verify("no drop falls in dry weather", not rainfall.visible)
	await _choose(LIGHT_RAIN)
	var some: int = rainfall._drops.multimesh.visible_instance_count
	var road: float = weather.road_water(_here())
	verify("light rain: drops, a wet road", rainfall.visible and some > 1000 and road > 0.95)
	verify("headlights come on by themselves", world.car.headlights.lit)
	verify("the road reflects what stands beside it", world.players[0].ambience.ssr_enabled)
	verify("the rain is heard", world.players[0].sounds._rolling.rain.playing)
	await _choose(HEAVY_RAIN)
	var many: int = rainfall._drops.multimesh.visible_instance_count
	verify("heavy rain: more drops (%d, %d)" % [some, many], many > some * 1.8)
	var stop: float = rainfall.floors[0].height_at(_here())
	verify("they stop on the road (%.2f m from it)" % (stop - _here().y), absf(stop - _here().y) < 0.3)


# ------------------------------------------------------------------ the tyres

func _check_the_braking() -> void:
	var wet := await _stopping_distance()
	await _choose(CLEAR)
	var dry := await _stopping_distance()
	verify("stopping from 70 km/h: %.1f m in the rain, %.1f m on a dry road" % [wet, dry], wet > dry * 1.2 and wet < dry * 1.7)
	verify("the faster, the less grip in a downpour", _grip(HEAVY_RAIN, 40.0) < _grip(HEAVY_RAIN, 15.0) - 0.1 and _grip(LIGHT_RAIN, 40.0) > 0.6)
	settings.adjust("weather", CLEAR)


func _grip(which: int, speed: float) -> float:
	settings.adjust("weather", which)
	weather.now = weather.at(VILLAGE)
	weather.settle()
	return weather.grip(_here(), speed)


## In a straight line (m).
func _stopping_distance() -> float:
	world.placement.go_to(VILLAGE)
	await wait_for_scenery()
	await steps(60)
	var car: RigidBody3D = world.car
	car.keyboard = false
	car.launch_at(BRAKING_FROM)
	car.brake = 1.0
	var start: Vector3 = world.world_position()
	await happens_within(12.0, func() -> bool: return car.linear_velocity.length() < 0.6)
	car.brake = 0.0
	return start.distance_to(world.world_position())


func _check_the_puddles() -> void:
	await _choose(CLEAR)
	settings.adjust("weather", HEAVY_RAIN)
	await happens_within(20.0, func() -> bool: return weather.now.rain == 1.0)
	verify("the puddles fill little by little (%.2f)" % weather.puddles, weather.puddles > 0.0 and weather.puddles < 0.4)
	await seconds(20.0)
	var wet: float = weather.film
	settings.adjust("weather", CLEAR)
	await happens_within(20.0, func() -> bool: return weather.now.rain == 0.0)
	await seconds(10.0)
	var road: float = weather.road_water(_here())
	verify("after the rain, the road stays wet for a while (%.2f, then %.2f)" % [wet, road], wet == 1.0 and road < 0.95 and road > 0.5)


# ------------------------------------------------------------------ fog and snow

func _check_the_fog() -> void:
	settings.adjust("weather", FOG)
	await _go_to(PLAIN)
	var sight: float = weather.air.sight(_here().y)
	verify("fog in the valley: one sees %d m ahead" % sight, sight > 80.0 and sight < 400.0)
	verify("headlights on, dry road, no rain", world.car.headlights.lit and weather.film == 0.0 and weather.now.rain == 0.0)
	await _go_to(ABOVE)
	verify("the road comes out of it higher up", weather.air.sight(_here().y) > 20000.0 and not world.car.headlights.lit)
	verify("the fog is still there, below", weather.now.fog > 0.5 and weather.now.fog_top < _here().y)
	settings.adjust("weather", HEAVY_RAIN)
	await _go_to(VILLAGE - 14.0)
	verify("in a downpour, the pass is in the clouds", weather.air.sight(_here().y) < 400.0)


# ------------------------------------------------------------------ from place to place

func _check_along_the_road() -> void:
	settings.adjust("weather", CHANGING)
	var length: float = world.points.size() * float(world.route.step) / 1000.0
	var places := range(0, int(length * 10.0)).map(func(tenth: int) -> RefCounted: return weather.at(tenth / 10.0))
	var wettest: float = places.map(func(c: RefCounted) -> float: return c.rain).max()
	verify("changing: a downpour somewhere, fine at both ends", wettest == 1.0 and places[0].deck == 0.0 and places[-1].deck == 0.0)
	verify("no sudden change on the way", range(1, places.size()).all(func(i: int) -> bool: return places[i].gap(places[i - 1]) < 0.05))
	verify("it never rains under a blue sky", places.all(func(c: RefCounted) -> bool: return c.rain == 0.0 or c.deck == 1.0))
	verify("a bank of fog somewhere", places.any(func(c: RefCounted) -> bool: return c.fog > 0.5))


func _check_the_shelters() -> void:
	settings.adjust("weather", HEAVY_RAIN)
	world.placement.go_to(TUNNEL)
	await wait_for_scenery()
	await seconds(1.0)
	verify("after a jump, the weather is there at once", weather.now.rain == 1.0)
	verify("dry road in a tunnel", weather.road_water(_here()) < 0.05 and world.car.running_gear.water < 0.05)
	verify("no rain is heard there", weather.rain_at(world.players[0]) < 0.05)
	verify("nor falls there", weather.is_covered(world.players[0]))
	var canopies: Array = load("res://src/weather/canopies.gd").ALL
	verify("a canopy for each filling station", world.route.stations.all(func(station: Dictionary) -> bool:
		var pump: Array = station.pumps[0]
		return canopies.any(func(canopy: Array) -> bool: return canopy[0].distance_to(Vector3(pump[0], pump[1] + 4.35, pump[2])) < 6.0)))
	world.placement.set_down({position = canopies[0][0] - Vector3(0, 4.0, 0), heading = Vector3(-0.41, 0, 0.91), half_width = 3.0})
	await wait_for_scenery()
	await seconds(1.0)
	verify("under a canopy, no drop falls", weather.is_covered(world.players[0]))


func _check_the_winter() -> void:
	settings.adjust("season", 2)
	await _go_to(VALLEY)
	verify("in winter, rain in the valley", weather.road_water(_here()) > 0.95 and world.season.snow_coat(_here().y) < 0.0)
	await _go_to(VILLAGE)
	verify("snow higher up: no water on the road, no drumming", weather.road_water(_here()) == 0.0 and weather.rain_at(world.players[0]) == 0.0)
	settings.adjust("weather", CLEAR)
	await _go_to(VALLEY)
	settings.adjust("weather", SNOW)
	await happens_within(20.0, func() -> bool: return weather.now.rain > 0.7)
	var first: float = world.season.snow_coat(_here().y)
	await seconds(30.0)
	verify("a snowfall whitens the valley little by little", world.season.snow_coat(_here().y) > first + 0.3)
	verify("and hides the distance", weather.air.sight(_here().y) < 2000.0)
	settings.adjust("season", 0)
	await seconds(1.0)
	verify("in summer, flakes still fall", weather.rain_at(world.players[0]) == 0.0 and weather.now.rain > 0.7)
	verify("but they melt on the ground", world.season.snow_coat(_here().y) == 0.0 and weather.road_water(_here()) > 0.5)
	settings.adjust("weather", HEAVY_RAIN)
	await _go_to(VILLAGE)


func _check_two_players() -> void:
	world.play_together(true)
	await wait_for_scenery()
	await seconds(1.5)
	var known := func(j: Node) -> bool:
		return absf(weather._rainfall.floors[j.seat].height_at(j.car.global_position) - j.car.global_position.y) < 0.3
	verify("two players: rain stops on the road for both", world.players.all(known))
	verify("both on a wet road", world.players.all(func(j: Node) -> bool: return j.car.running_gear.water > 0.95 and j.ambience.ssr_enabled))
