class_name PassersBy
extends Node3D
## The people in the streets of the towns and villages: how many there are, according to the place, the hour, the season and
## the weather, and where. They exist around the players only. See passer_by.gd for what each one does.

const REACH := 190.0  ## from a player (m)
const APPEAR := 130.0  ## nobody appears closer than this, except after a jump (m)
const ROOM := 12.0  ## nor closer than this even then (m)
const MOST := 70
const BETWEEN_REVIEWS := 0.25  ## s
## People per 100 m of pavement when most of them are out, by liveliness of the place.
const DENSITY: Array[float] = [0.3, 1.5, 5.0, 8.0]
## Hour -> share of the people who are out.
const DAY: Array[Vector2] = [
	Vector2(0.0, 0.05), Vector2(1.0, 0.02), Vector2(5.5, 0.02), Vector2(7.5, 0.35), Vector2(9.0, 0.6), Vector2(10.5, 1.0), Vector2(12.0, 1.0),
	Vector2(13.0, 0.7), Vector2(14.5, 0.8), Vector2(16.5, 1.0), Vector2(18.5, 0.95), Vector2(20.0, 0.5), Vector2(22.0, 0.2), Vector2(24.0, 0.05),
]
const RAIN := 0.12  ## from this much rain on, people have an umbrella
const HASTE := 0.06  ## chance, at each review, that someone opens or closes their umbrella when the weather has changed
const STAYING := 0.3  ## share of those who stand there
const TOGETHER := 0.3  ## share of those who are with someone
const LIGHT_CLOTHES := 0.75  ## share of those who dress lightly in summer
const UMBRELLAS: Array[Color] = [
	Color(0.02, 0.02, 0.023), Color(0.02, 0.02, 0.023), Color(0.3, 0.02, 0.03), Color(0.02, 0.06, 0.2), Color(0.03, 0.1, 0.06), Color(0.55, 0.4, 0.05),
]

var people: Array[PasserBy] = []
var ways := Walkways.new()
var _figures := Figures.new()
var _world: World
var _watch: StreetWatch
var _random := RandomNumberGenerator.new()
var _wait := 0.0
var _filling := true  ## next review: people everywhere at once, even close to the players
var _frame := 0
var _season: int = Settings.value("season")
var _umbrella := _draw_umbrella()
var _covers: Array[Material] = []


func install(world: World) -> void:
	_world = world
	_watch = StreetWatch.new(world)
	process_mode = Node.PROCESS_MODE_PAUSABLE
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	process_priority = 1  # after the cars and the cameras
	_random.randomize()
	ways.read()
	ways.cours_lafontaine(world.points)
	_figures.read()
	for colour in UMBRELLAS:
		var cover := ShaderMaterial.new()
		cover.shader = preload("res://shaders/plain_double_sided.gdshader")
		cover.set_shader_parameter("tint", colour.linear_to_srgb())
		cover.set_shader_parameter("roughness", 0.6)
		_covers.append(cover)
	world.recentred.connect(func(d: Vector3) -> void:
		for person in people:
			person.position -= d)
	Settings.change.connect(func() -> void:
		if Settings.value("season") != _season:  # nobody keeps the clothes of another season
			_season = Settings.value("season")
			restart())


func offset() -> Vector3:
	return _world.offset


## After a jump: everybody is somewhere else.
func restart() -> void:
	for person in people:
		person.queue_free()
	people.clear()
	_filling = true
	_wait = 0.0


## The zebra crossings where someone waits or walks: the traffic stops there.
func crossings_in_use() -> Array[Walkways.Way]:
	var found: Array[Walkways.Way] = []
	for person in people:
		if person.is_waiting_at_zebra() and person.waited > 1.0:
			found.append(person.next)
		elif person.is_crossing():
			found.append(person.way)
	return found


## Share of the people who are out, at this hour and in this weather.
func crowd() -> float:
	var hour := _world.day_cycle.hour
	var share := 0.0
	for k in DAY.size() - 1:
		if hour >= DAY[k].x and hour <= DAY[k + 1].x:
			share = lerpf(DAY[k].y, DAY[k + 1].y, inverse_lerp(DAY[k].x, DAY[k + 1].x, hour))
	var weather := _world.weather.now
	return share * lerpf(1.0, 0.4, smoothstep(0.05, 0.6, weather.rain)) * lerpf(1.0, 0.3, weather.storm)


func _process(delta: float) -> void:
	if ways.ways.is_empty() or _figures.all.is_empty():
		return
	_wait -= delta
	_frame += 1
	_watch.look_at_cars()
	var eyes := PackedVector3Array()
	for player in _world.players:
		eyes.append(player.camera.global_position)
	if _wait <= 0.0:
		_wait = BETWEEN_REVIEWS
		_watch.look_at_traffic()
		_review(eyes)
		_let_pass()
	for n in people.size():
		var person := people[n]
		var distance := INF
		for eye in eyes:
			distance = minf(distance, eye.distance_to(person.position))
		var every := 1 if distance < 40.0 else 2 if distance < 90.0 else 4  # from afar, nobody sees that they move in steps
		if _watch.is_near(person.position):
			every = 1
		if (_frame + n) % every == 0:
			person.live(delta * every, _world.offset, distance)


# ------------------------------------------------------------------ who is there

func _review(eyes: PackedVector3Array) -> void:
	var near := _ways_near_players()
	var total := 0.0
	var steps := PackedFloat32Array()
	for way in near:
		total += way.length * DENSITY[way.liveliness] / 100.0
		steps.append(total)
	var share: float = Settings.PASSERS_BY[Settings.value("passers_by")][1]
	var wanted := mini(roundi(total * crowd() * share), roundi(MOST * maxf(share, 1.0)))
	_send_away(eyes, wanted)
	for person in people:
		person.crosses = _road_is_open()
		var rains := _rains(person.position.y + _world.offset.y)
		if rains != person.is_covered() and _random.randf() < HASTE:
			person.carry(_new_umbrella() if rains else null)
	for trial in 200 if _filling else 4:
		if people.size() >= wanted:
			break
		var way := near[mini(steps.bsearch(_random.randf() * total), near.size() - 1)]
		_invite(way, _random.randf() * way.length, eyes)
	_filling = false


func _ways_near_players() -> Array[Walkways.Way]:
	var near: Array[Walkways.Way] = []
	for player in _world.players:
		for way in ways.around(player.world_position(), REACH):
			if way.kind == Walkways.ALONG_PAVEMENT and not near.has(way):
				near.append(way)
	return near


func _send_away(eyes: PackedVector3Array, wanted: int) -> void:
	var gone: Array[PasserBy] = []
	for person in people:
		var distance := _nearest(eyes, person.position)
		if distance > REACH + 60.0 or people.size() - gone.size() > wanted and distance > APPEAR:
			gone.append(person)
	for person in people:
		if person.friend in gone and not person in gone:
			gone.append(person)
	for person in gone:
		people.erase(person)
		person.queue_free()


static func _nearest(eyes: PackedVector3Array, p: Vector3) -> float:
	var shortest := INF
	for eye in eyes:
		shortest = minf(shortest, eye.distance_to(p))
	return shortest


func _invite(way: Walkways.Way, s: float, eyes: PackedVector3Array) -> void:
	var p := way.place(s)
	var distance := _nearest(eyes, p - _world.offset)
	if distance > REACH + 20.0 or distance < (ROOM if _filling else APPEAR) or not _world.closures.is_open(p):
		return
	var rains := _rains(p.y)
	var person := _add()
	person.set_down(way, s, 1.0 if _random.randf() < 0.5 else -1.0, _world.offset)
	if not rains and way.room_at(s) > 0.55 and _random.randf() < STAYING:
		_settle(person)
		return
	if rains:
		person.carry(_new_umbrella())
	elif _random.randf() < TOGETHER:
		var friend := _add()
		friend.set_down(way, s, person.toward, _world.offset)
		friend.friend = person


## Nobody crosses in front of a race.
func _road_is_open() -> bool:
	return not _world.race.active() or _world.race.with_traffic


func _rains(altitude: float) -> bool:
	return _world.weather.now.rain > RAIN and _world.season.frozen(altitude) < 0.5


func _add() -> PasserBy:
	var person := PasserBy.new(_pick_figure(), ways, _watch, _random)
	person.crosses = _road_is_open()
	add_child(person)
	people.append(person)
	return person


## The cast, for someone else who needs extras.
func figures() -> Figures:
	return _figures


## Nobody walks around in a T-shirt in winter, nor in the rain.
func dress_warmly() -> bool:
	return _world.season.winter or _world.season.autumn or _world.weather.now.rain > RAIN


func _pick_figure() -> Figures.Figure:
	var warm := dress_warmly() or _random.randf() > LIGHT_CLOTHES
	var chosen := _figures.all.filter(func(figure: Figures.Figure) -> bool: return figure.warm == warm)
	return chosen[_random.randi() % chosen.size()]


## Stands with their back to the houses, alone or talking to someone.
func _settle(person: PasserBy) -> void:
	var way := person.way
	var room := way.room_at(person.s)
	var left := Vector3.UP.cross(way.forward(person.s))
	var road := way.road_at(person.s)
	var aside := -road * (room - 0.15) if road != 0.0 else _random.randf_range(-room, room) * 0.8
	if _random.randf() > TOGETHER * 1.6 or person.s + 0.95 > way.length:
		person.stay(aside, left * (road if road != 0.0 else 1.0), _world.offset)
		return
	var friend := _add()
	friend.set_down(way, person.s + 0.95, 1.0, _world.offset)
	friend.friend = person
	person.friend = friend
	person.stay(aside, way.forward(person.s), _world.offset)
	friend.stay(aside, -way.forward(person.s), _world.offset)


# ------------------------------------------------------------------ on the pavement

## Those who are about to meet, or to run into a parked car.
func _let_pass() -> void:
	for person in people:
		if person.state != PasserBy.WALKING or person.friend != null:
			continue
		if _watch.is_blocked(person.position + person.way.forward(person.s) * person.toward * 1.3):
			person.turn_back()
			continue
		for other in people:
			if other.way != person.way or other == person or other.friend == person:
				continue
			var ahead := (other.s - person.s) * person.toward
			if ahead > 0.0 and ahead < 4.0 and absf(other.aside - person.aside) < 0.6 and not person.pass_by(other):
				person.slow_down(0.5)


# ------------------------------------------------------------------ umbrellas

func _new_umbrella() -> MeshInstance3D:
	var umbrella := MeshInstance3D.new()
	umbrella.mesh = _umbrella
	umbrella.material_override = _covers[_random.randi() % _covers.size()]
	umbrella.rotation.z = 0.16  # leaning over the head
	umbrella.visibility_range_end = 150.0
	return umbrella


## Eight ribs and a stick; the hand is at the origin.
static func _draw_umbrella() -> ArrayMesh:
	const RIBS := 8
	const RINGS: Array[Vector2] = [Vector2(0.0, 0.98), Vector2(0.22, 0.93), Vector2(0.4, 0.82), Vector2(0.53, 0.68)]  # radius, height (m)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	var corner := func(ring: int, rib: int) -> Vector3:
		var angle := TAU * rib / RIBS
		return Vector3(sin(angle) * RINGS[ring].x, RINGS[ring].y, cos(angle) * RINGS[ring].x)
	for rib in RIBS:
		for ring in RINGS.size() - 1:
			var a: Vector3 = corner.call(ring, rib)
			var b: Vector3 = corner.call(ring, rib + 1)
			var c: Vector3 = corner.call(ring + 1, rib + 1)
			var d: Vector3 = corner.call(ring + 1, rib)
			for p: Vector3 in [a, c, b, a, d, c] if ring > 0 else [a, d, c]:
				surface.add_vertex(p)
	for side in 4:
		var u := Vector3(0.008, 0.0, 0.0).rotated(Vector3.UP, side * PI / 2.0)
		var v := u.rotated(Vector3.UP, PI / 2.0)
		for p: Vector3 in [u, v, v + Vector3.UP, u, v + Vector3.UP, u + Vector3.UP]:
			surface.add_vertex(p + Vector3.DOWN * 0.06)
	surface.generate_normals()
	return surface.commit()
