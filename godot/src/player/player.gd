class_name Player
extends Node
## A player: their car, camera, display, fuel, sounds, and where they are on the route. There is one, or two in split
## screen.
## Controls other than driving are read here: view, headlights, fuel, back on the road, next or previous village.

const Directions := preload("res://src/world/briancon/directions.gd")

var directions := Directions.new()
var seat := 0  ## 0: player 1; 1: player 2
var car: Car
var camera: Camera
var hud: Hud
var fuel: Fuel
var assistance: Assistance
var closed_road: ClosedRoadNotice
var photo_stop: PhotoPrompt  ## on the way to the chalet; nothing for player 2
var recorder: TripRecorder
var sounds: CarSounds
var sun: DirectionalLight3D  ## the sun as they see it: its shadows are tuned to their view
var ambience: Environment  ## ambient light and exposure, which change in a tunnel
var index := 0  ## point of the route's centre line nearest to their car
var gap := 0.0  ## distance from their car to the centre line (m)
var way_back := WayBack.new(self)  ## where they left the road
var tunnel := 0.0  ## their camera is deep in a tunnel (0 to 1)
var indoors := 0.0  ## how far it is from the exit (m)

var _world: World
var _held := ""  ## control being held, which will act if it stays so
var _direction := 0
var _since := 0.0
const LONG_PRESS := 0.8  ## seconds


func install(world: World) -> void:
	_world = world
	_world.placement.departed.connect(directions.clear)
	process_mode = Node.PROCESS_MODE_PAUSABLE


## "Player 1" or "Player 2", as saved; L10n.player() translates it.
func saved_name() -> String:
	return "Player %d" % (seat + 1)


func world_position() -> Vector3:
	return car.global_position + _world.offset


## True when looking from the driver's seat.
func in_cabin() -> bool:
	return camera.view == Camera.View.INTERIOR and not camera.home and not camera.drone.flying and not aloft()


## In the microlight, which carries their car along, out of sight.
func aloft() -> bool:
	return _world.microlight.holds(car)


## What they travel at (m/s).
func speed() -> float:
	return _world.microlight.model.speed if aloft() else car.linear_velocity.length()


## The dashboard already gives the speed, the time and the place: nothing to write on top.
func reads_dials() -> bool:
	return in_cabin() and not Settings.value("on_screen_texts")


## There is a navigation screen in this car.
func on_map() -> bool:
	return car.spec.get("map", true)


## The road they are on, or the last one: the route, or a side road.
func road() -> Stretch:
	return _world.stretch_at(index)


## Along the route; the kilometres of the side roads go on after its last one.
func km() -> float:
	return index * float(_world.route.step) / 1000.0


## Where they are along the road they are on.
func road_km() -> float:
	return (index - road().first) * float(_world.route.step) / 1000.0


## The place of the route that stands for this one: a side road has the weather of the village where it starts.
func route_km() -> float:
	return road().on_route(index) * float(_world.route.step) / 1000.0


func network() -> RoadNetwork:
	return _world.network


func radio() -> Radio:
	return _world.radio


## Where they are: road, kilometre, length of the road, altitude, next village and what is left until there, time.
func place() -> Dictionary:
	var here := km()
	var along := road()
	var total := (along.last + 1 - along.first) * float(_world.route.step) / 1000.0
	var l := {
		km = road_km(), total = total, altitude = roundi(world_position().y), road_name = "", off = gap > 45.0, hour = _world.day_cycle.text(),
		next_village = tr("Finish"), finish = true, remaining = maxf(total - road_km(), 0.0),
	}
	l.district = ""
	if l.off and _world.route.has("briancon") and not _world.race.active():
		l.district = Directions.district(world_position())
	if l.off:
		var r := _world.network.nearest(world_position(), 30.0, true)
		l.road_name = _world.network.names[r.road] if not r.is_empty() else ""
	else:
		l.altitude = roundi(_world.points[index].y)
		for r: Array in _world.route.roads:
			if r[0] <= here:
				l.road_name = " ".join([r[1], r[2]]).strip_edges()
	for v: Dictionary in _world.villages():
		if v.km > here + 0.05 and along.holds(int(v.point)):
			l.next_village = v.name
			l.finish = false
			l.remaining = v.km - here
			break
	return l


func follow_axis() -> void:
	var p := world_position()
	var shortest := INF
	for i in range(maxi(index - 20, 0), mini(index + 21, _world.points.size())):
		var d := _world.points[i].distance_squared_to(p)
		if d < shortest:
			shortest = d
			index = i
	gap = sqrt(shortest)


## Search along the whole route, after a jump or a detour by another road.
func find_axis() -> void:
	index = _world.nearest_point(world_position())
	follow_axis()


## What the scenery loads around: their car, or their free camera.
func focus() -> Vector3:
	return camera.global_position if camera.drone.flying else car.global_position


## A place of the centre line, this far ahead of their car on the way to the last kilometre (m), as the picture sees it.
func road_ahead_of(distance: float) -> Vector3:
	var u := index + distance / float(_world.route.step)
	var i := clampi(floori(u), road().first, road().last - 1)
	return _world.points[i].lerp(_world.points[i + 1], clampf(u - i, 0.0, 1.0)) - _world.offset


## Ambient light, depending on whether their camera is outside or deep in a tunnel, and automatic headlights.
func adapt_light(delta: float) -> void:
	var depth := _world.tunnels.depth(camera.global_position + _world.offset)
	indoors = maxf(depth, 0.0)
	tunnel = move_toward(tunnel, smoothstep(2.0, 34.0, depth), delta * 2.5)
	var day := _world.day_cycle
	ambience.ambient_light_energy = lerpf(day.ambience, 0.34, tunnel)
	ambience.ambient_light_sky_contribution = lerpf(1.0, 0.0, tunnel)
	ambience.tonemap_exposure = lerpf(day.exposure, 1.0, tunnel)
	ambience.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED if tunnel > 0.6 else Environment.REFLECTION_SOURCE_SKY
	car.adapt_to_light(_world.tunnels.depth(world_position()) > -25.0 or day.lamps_on > 0.3 or _world.weather.is_dim(), day.night, maxf(day.lamps_on, tunnel))


func _unhandled_input(e: InputEvent) -> void:
	if e.is_echo() or _world == null or _world.towing.busy() or _world.voyage.photos.busy():
		return
	if aloft():
		if _world.microlight.obey(e):
			get_viewport().set_input_as_handled()
		elif e.is_action_pressed("mini_map"):
			_show_mini_map()
		return
	if _is_pressed(e, "view"):
		camera.change_view()
	elif _is_pressed(e, "headlights"):
		car.headlights.toggle()
	elif _is_pressed(e, "left_signal"):
		car.signals.push(1)
		_watch_for(e, "previous_village", -1)
	elif _is_pressed(e, "right_signal"):
		car.signals.push(-1)
		_watch_for(e, "next_village", 1)
	elif _is_pressed(e, "hazard"):
		car.signals.hazard = not car.signals.hazard
	elif _is_pressed(e, "refuel"):
		if not assistance.act() and not closed_road.act() and not (photo_stop and photo_stop.act()):
			fuel.act()
	elif seat == 0 and e.is_action_pressed("mini_map"):
		_show_mini_map()
	elif _is_pressed(e, "recenter"):
		_world.placement.put_back(self)
	elif seat == 0 and _is_pressed(e, "next_village"):
		_world.placement.change_village(1)
	elif seat == 0 and _is_pressed(e, "previous_village"):
		_world.placement.change_village(-1)


func _show_mini_map() -> void:
	Settings.adjust("mini_map", not Settings.value("mini_map"))


## The d-pad has two uses: a short press switches a turn signal on, a long press changes village.
func _watch_for(e: InputEvent, action: String, direction: int) -> void:
	_held = ""
	if seat == 0 and _is_pressed(e, action):
		_held = action
		_direction = direction
		_since = 0.0


func _process(delta: float) -> void:
	if directions.active():
		if aloft() or _world.race.active():
			directions.clear()
		else:
			directions.advance(delta, world_position())
	if _held == "":
		return
	if aloft():
		_held = ""
		return
	if not Input.is_action_pressed(_held):
		_held = ""
		return
	_since += delta
	if _since > LONG_PRESS:
		_held = ""
		car.signals.lever = 0
		_world.placement.change_village(_direction)


func _is_pressed(e: InputEvent, action: String) -> bool:
	return e.is_action_pressed(Controls.action(action, seat))
