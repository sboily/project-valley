class_name Opponents
extends RefCounted
## The opponents of a race: who they are, the car and the skill they get, and how they stay in the race.
##
## Near the players, an opponent has a real car, with the same physics as theirs; further away, where nobody can see the
## difference or touch it, the car glides along the road (driver.gd). In a crowd, only the nearest ones have a real car.

## Inhabitants of these mountains. Their colour, on screen and on their bodywork.
const RIVALS: Array[Array] = [
	["Chamois", Color("e07b00")], ["Marmotte", Color("e8c400")], ["Bouquetin", Color("2e8b3d")], ["Hermine", Color("e9ebe6")],
	["Tétras", Color("7a3fa0")], ["Gypaète", Color("17191c")], ["Truite", Color("1fa3a8")],
	["Renard", Color("c2410c")], ["Loup", Color("6b7280")], ["Lynx", Color("b08d57")], ["Aigle", Color("5b3a1e")],
	["Mouflon", Color("8c6a4a")], ["Cerf", Color("8b1e2d")], ["Chevreuil", Color("d08c60")], ["Sanglier", Color("3f3a36")],
	["Blaireau", Color("aeb4ba")], ["Martre", Color("6f4e7c")], ["Lièvre", Color("cdb99a")], ["Écureuil", Color("a63a12")],
	["Loutre", Color("2f5d73")], ["Castor", Color("4b6b2f")], ["Faucon", Color("27408b")], ["Chocard", Color("b3a100")],
]
const MOST := 7  ## of them in a usual race; the others only come when more cars are needed
## grip: share of it used in bends; throttle: share of it, compared with the player's car; top_speed in m/s.
const LEVELS: Array[Dictionary] = [
	{name = "Easy", grip = 0.34, throttle = 0.45, top_speed = 25.0},
	{name = "Moderate", grip = 0.50, throttle = 0.70, top_speed = 34.0},
	{name = "Hard", grip = 0.68, throttle = 0.90, top_speed = 45.0},
	{name = "Expert", grip = 0.84, throttle = 1.0, top_speed = 75.0},
]
const NEAR := 260.0  ## an opponent closer than this to a player has a real car; it keeps it up to FAR (m)
const FAR := 340.0
const REAL := 7  ## in a crowd, so many opponents have a real car, the nearest ones; one that has it keeps it up to KEPT
const KEPT := 9
const REAL_FOR_TWO := 3  ## more of them with two players, who may be far apart
const SLOWING := 1.5  ## a gliding car that slows down by more than this has its brake lights on (m/s²)
const WEDGED := 1.2  ## stopped for so long among others, the first of them slips out (s)
const WEDGE := 12.0  ## others closer than this are in the way (m)
const IN_SIGHT := 150.0  ## the wheels of a gliding car turn when a player is closer than this (m)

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
	var names := RIVALS.slice(0, maxi(how_many, MOST))
	names.shuffle()
	var hired: Array[Racer] = []
	for k in how_many:
		var racer := Racer.new()
		racer.name = names[k][0]
		racer.tint = names[k][1]
		racer.car = _build_car(k, models[k % models.size()], racer.tint)
		racer.alone = true
		racer.number = k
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
	var grip := float(strongest.spec.grip) / float(racer.car.spec.grip)  # that of the player's car, compared with this one's
	var power := _power_to_weight(strongest) / _power_to_weight(racer.car)
	var fastest := float(strongest.spec.measures[0]) / 3.6
	racer.level = PaceSetter.Limits.new(level.grip * racer.skill * minf(1.0, grip), clampf(level.throttle * racer.skill * power, 0.1, 1.0),
		minf(level.top_speed * lerpf(1.03, 0.94, weakness), fastest * 0.95))
	racer.best = PaceSetter.Limits.new(minf(PaceSetter.BEST_GRIP * grip, PaceSetter.TYRES * RunningGear.steadiness(racer.car.spec)),
		PaceSetter.BEST_POWER * power, fastest)
	PaceSetter.drive_at(racer, 0.0)


## Rolled over, off the road or stuck: put back on the road, a little further on if in the way. When several of them are
## wedged together, in a hairpin, the first one slips out of the crowd, then the next. Not when a car of the traffic is what
## holds them up: they would drive into it.
func rescue(racer: Racer, racers: Array[Racer], delta: float, racing: bool) -> void:
	racer.ghostly = maxf(racer.ghostly - delta, 0.0)
	var car := racer.car
	if racer.ghostly == 0.0 and not racer.gliding and car.collision_mask != Car.GROUND_LAYER | Car.CARS_LAYER and _has_room(racer, racers):
		car.collision_mask = Car.GROUND_LAYER | Car.CARS_LAYER
		car.collision_layer = Car.CARS_LAYER
	if racer.gliding or car.retained or racer.is_done() or not racing:
		racer.stuck = 0.0
		return
	var lost := _is_lost(racer)
	racer.stuck = racer.stuck + delta if lost or racer.driver.v < 1.2 else 0.0
	if racer.stuck > (1.6 if lost else 3.5):
		restored += 1
		_pass_through(racer)
		racer.driver.start_again(7.0)
	elif not lost and racer.stuck > WEDGED and _leads_a_crowd(racer, racers) and not _meets_traffic(racer):
		_pass_through(racer)


## They pass through the others for as long as it takes to set off again.
func _pass_through(racer: Racer) -> void:
	racer.stuck = 0.0
	racer.ghostly = 2.5
	racer.car.collision_mask = Car.GROUND_LAYER
	racer.car.collision_layer = 0


## Someone is right behind or beside this racer, and nobody right in front.
static func _leads_a_crowd(racer: Racer, racers: Array[Racer]) -> bool:
	var close := racers.filter(func(other: Racer) -> bool: return other != racer and not other.gone and absf(other.s - racer.s) < WEDGE)
	return not close.is_empty() and close.all(func(other: Racer) -> bool: return other.s <= racer.s)


func _meets_traffic(racer: Racer) -> bool:
	var here := racer.car.global_position
	return _world.traffic.traffic_cars.any(func(car: TrafficCar) -> bool: return car.global_position.distance_to(here) < WEDGE)


func _is_lost(racer: Racer) -> bool:
	var driver := racer.driver
	var road := _world.road_path
	var car := racer.car
	var off_road := absf(driver.n) > road.half_width(driver.u) + 1.8
	var on_its_side := car.global_basis.y.y < 0.5
	return off_road or on_its_side or car.global_position.y + _world.offset.y < road.point_at(driver.u, 0.0).y - 3.0


## How far each opponent is from the players, and how many are nearer.
func look_around(racers: Array[Racer]) -> void:
	var there := racers.filter(func(x: Racer) -> bool: return x.is_opponent() and not x.gone)
	for one: Racer in there:
		one.distance = INF
		for player in _world.players:
			one.distance = minf(one.distance, player.car.global_position.distance_to(one.car.global_position))
	there.sort_custom(func(a: Racer, b: Racer) -> bool: return a.distance < b.distance)
	for k in there.size():
		there[k].nearer = k


## A real car near the players, a car gliding along the road further away.
func choose_physics(racer: Racer, racers: Array[Racer]) -> void:
	var car := racer.car
	var distance := racer.distance
	var nearer := racer.nearer - REAL_FOR_TWO * (_world.players.size() - 1)
	if racer.gliding and distance < NEAR and nearer < REAL and _has_room(racer, racers) \
			and _world.scenery.ground_ready(car.global_position + _world.offset):
		racer.gliding = false
		if racer.ghostly == 0.0 and not racer.out:
			car.collision_layer = Car.CARS_LAYER
		car.set_physics_process(true)
		racer.driver.let_go()
	elif not racer.gliding and (distance > FAR or nearer >= KEPT):
		racer.driver.locate()
		_let_glide(racer)
	var in_tunnel := distance < 400.0 and _world.tunnels.depth(car.global_position + _world.offset) > -25.0
	var day := _world.day_cycle
	car.adapt_to_light(day.lamps_on > 0.3 or _world.weather.is_dim() or in_tunnel, day.night, maxf(day.lamps_on, float(in_tunnel)))


func _let_glide(racer: Racer) -> void:
	racer.gliding = true
	racer.car.collision_layer = 0  # nobody can push it: it would be a wall for the others
	racer.car.freeze = true
	racer.car.set_physics_process(false)


## Moves one of them further along the road, at this place (point of the road): it glides until its ground is there.
func carry(racer: Racer, u: float, v: float) -> void:
	_let_glide(racer)
	racer.stuck = 0.0
	racer.driver.u = u
	racer.driver.v = v
	racer.driver.n = racer.driver.target_gap(u)
	racer.driver.set_down()
	racer.car.reset_physics_interpolation()


## No real car where this one would land.
static func _has_room(racer: Racer, racers: Array[Racer]) -> bool:
	for other in racers:
		if other == racer or other.gliding or other.gone:
			continue
		var size := racer.car.half_size + other.car.half_size
		if absf(other.s - racer.s) < size.y + 0.5 and absf(other.driver.n - racer.driver.n) < size.x + 0.2:
			return false
	return true


## One step along the road for a gliding car.
func glide(racer: Racer, delta: float) -> void:
	var before := racer.driver.v
	racer.driver.slide(delta)
	if racer.distance < IN_SIGHT:
		racer.car.roll_along(delta, racer.driver.v, before - racer.driver.v > SLOWING * delta)


## Out of the race: they pull over without touching anyone, and are gone once the players are far.
func retire(racer: Racer) -> void:
	var car := racer.car
	car.collision_mask = Car.GROUND_LAYER
	car.collision_layer = 0
	if racer.gliding and racer.distance > FAR:  # in a crowd, one can be gliding close to a player
		racer.gone = true
		car.hide()
		car.process_mode = Node.PROCESS_MODE_DISABLED
