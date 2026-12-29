class_name Opponents
extends RefCounted
## The opponents of a race: who they are, the car and the skill they get, and how they stay in the race.
##
## Near the players, an opponent has a real car, with the same physics as theirs; further away, where they cannot see
## it, the car glides along the road (driver.gd).

## Inhabitants of these mountains. Their colour, on screen and on their bodywork.
const RIVALS: Array[Array] = [
	["Chamois", Color("e07b00")], ["Marmotte", Color("e8c400")], ["Bouquetin", Color("2e8b3d")], ["Hermine", Color("e9ebe6")],
	["Tétras", Color("7a3fa0")], ["Gypaète", Color("17191c")], ["Truite", Color("1fa3a8")],
]
## grip: share of it used in bends; throttle: share of it, compared with the player's car; top_speed in m/s.
const LEVELS: Array[Dictionary] = [
	{name = "Easy", grip = 0.34, throttle = 0.45, top_speed = 25.0},
	{name = "Moderate", grip = 0.50, throttle = 0.70, top_speed = 34.0},
	{name = "Hard", grip = 0.68, throttle = 0.90, top_speed = 45.0},
	{name = "Expert", grip = 0.84, throttle = 1.0, top_speed = 75.0},
]
const NEAR := 260.0  ## an opponent closer than this to a player has a real car; it keeps it up to FAR (m)
const FAR := 340.0

var restored := 0  ## opponents put back on the road, for the tests
var _world: World
var _random := RandomNumberGenerator.new()


func _init(world: World) -> void:
	_world = world
	_random.randomize()


## From strongest to weakest, with cars and throttle that suit the most powerful of the players' cars.
func hire(how_many: int, level: Dictionary, direction: float) -> Array[Racer]:
	var strongest := _world.players[0].car
	for player in _world.players:
		if _power_to_weight(player.car) > _power_to_weight(strongest):
			strongest = player.car
	var models := _models_against(strongest)
	var names := RIVALS.duplicate()
	names.shuffle()
	var hired: Array[Racer] = []
	for k in how_many:
		var racer := Racer.new()
		racer.name = names[k][0]
		racer.tint = names[k][1]
		racer.car = _build_car(k, models[k % models.size()], racer.tint)
		racer.alone = true
		racer.reaction = _random.randf_range(0.12, 0.6)
		_teach(racer, float(k) / maxf(how_many - 1, 1.0), level, strongest, direction)
		hired.append(racer)
	return hired


static func _power_to_weight(car: Car) -> float:
	return car.drivetrain.max_power() / car.mass


static func _models_against(strongest: Car) -> Array[int]:
	match strongest.spec.key:
		"truck":
			return [Garage.index_of("truck")]
		"offroad":
			return [Garage.index_of("offroad"), Garage.index_of("hatchback")]
	return [Garage.index_of("hatchback"), Garage.index_of("coupe"), Garage.index_of("v12"), Garage.index_of("offroad")]


func _build_car(k: int, model: int, tint: Color) -> Car:
	var car: Car = preload("res://src/car/car.tscn").instantiate()
	car.name = "Opponent%d" % (k + 1)
	car.rival = true
	car.keyboard = false
	car.model = model
	car.paint = Paint.new(tint.srgb_to_linear(), 0.4)
	car.season = _world.season
	car.weather = _world.weather
	car.process_mode = Node.PROCESS_MODE_PAUSABLE
	car.freeze = true
	_world.add_child(car)
	return car


## weakness: 0 for the strongest of them, 1 for the weakest.
func _teach(racer: Racer, weakness: float, level: Dictionary, strongest: Car, direction: float) -> void:
	var driver := Driver.new(_world, racer.car, direction)
	racer.driver = driver
	racer.car.driver = driver
	racer.skill = lerpf(1.06, 0.88, weakness)
	driver.share = level.grip * racer.skill * minf(1.0, float(strongest.spec.grip) / float(racer.car.spec.grip))
	driver.push = clampf(level.throttle * racer.skill * _power_to_weight(strongest) / _power_to_weight(racer.car), 0.1, 1.0)
	driver.top_speed = minf(level.top_speed * lerpf(1.03, 0.94, weakness), float(strongest.spec.measures[0]) / 3.6 * 0.95)


## Rolled over, off the road or stuck: put back on the road, a little further on if in the way.
func rescue(racer: Racer, delta: float, racing: bool) -> void:
	racer.ghostly = maxf(racer.ghostly - delta, 0.0)
	var car := racer.car
	if racer.ghostly == 0.0 and car.collision_mask != Car.GROUND_LAYER | Car.CARS_LAYER:
		car.collision_mask = Car.GROUND_LAYER | Car.CARS_LAYER
		car.collision_layer = Car.CARS_LAYER
	if racer.gliding or car.retained or racer.has_finished() or not racing:
		racer.stuck = 0.0
		return
	var lost := _is_lost(racer)
	racer.stuck = racer.stuck + delta if lost or racer.driver.v < 1.2 else 0.0
	if racer.stuck > (1.6 if lost else 3.5):
		restored += 1
		racer.stuck = 0.0
		racer.ghostly = 2.5  # they pass through the others for as long as it takes to set off again
		car.collision_mask = Car.GROUND_LAYER
		car.collision_layer = 0
		racer.driver.start_again(7.0)


func _is_lost(racer: Racer) -> bool:
	var driver := racer.driver
	var road := _world.road_path
	var car := racer.car
	var off_road := absf(driver.n) > road.half_width(driver.u) + 1.8
	var on_its_side := car.global_basis.y.y < 0.5
	return off_road or on_its_side or car.global_position.y + _world.offset.y < road.point_at(driver.u, 0.0).y - 3.0


## A real car near the players, a car gliding along the road further away.
func choose_physics(racer: Racer) -> void:
	var car := racer.car
	var distance := INF
	for player in _world.players:
		distance = minf(distance, player.car.global_position.distance_to(car.global_position))
	if racer.gliding and distance < NEAR and _world.scenery.ground_ready(car.global_position + _world.offset):
		racer.gliding = false
		car.set_physics_process(true)
		racer.driver.let_go()
	elif not racer.gliding and distance > FAR:
		racer.driver.locate()
		racer.gliding = true
		car.freeze = true
		car.set_physics_process(false)
	var in_tunnel := distance < 400.0 and _world.tunnels.depth(car.global_position + _world.offset) > -25.0
	var day := _world.day_cycle
	car.adapt_to_light(day.lamps_on > 0.3 or _world.weather.is_dim() or in_tunnel, day.night, maxf(day.lamps_on, float(in_tunnel)))


## "The opponents wait for me": the pace of one of them, relative to their own. Slower when ahead of the players, a
## little faster when behind.
static func patience(racer: Racer, racers: Array[Racer]) -> float:
	if racer.has_finished() or not Settings.value("opponents_wait"):
		return 1.0
	var players := racers.filter(func(x: Racer) -> bool: return not x.is_opponent()).map(func(x: Racer) -> float: return x.s)
	var ahead: float = players.max()
	var behind: float = players.min()
	if racer.s > ahead:
		return 1.0 - clampf((racer.s - ahead - 30.0) / 450.0, 0.0, 0.45)
	if racer.s < behind:
		return 1.0 + clampf((behind - racer.s - 60.0) / 1500.0, 0.0, 0.12)
	return 1.0
