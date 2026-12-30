class_name SnowGroomers
extends Node3D
## In the evening, once the skiers have gone, the snow groomers go up and down the runs with all their lamps on: from the
## road, one sees points of light climbing in the dark.

const NUMBER := 9
const EVENING := Vector2(17.5, 23.0)  ## hours
const MORNING := Vector2(4.5, 8.0)
const SPEED := 2.6  ## m/s
const LEAST := 900.0  ## a route worth its machine (m)
const STRETCH := 1500.0  ## they work on the end of the route, which one sees best from the road (m)
const APART := 700.0  ## between two machines (m)
const ROAD_STEP := 30  ## points of the road, 180 m
const LANE := 0.32  ## share of the width of the run, from the middle to where they go
const TURNING := 5.0  ## time to turn round at both ends (s)
const SEEN := 6000.0  ## from this far (m)
const BEAM := 45.0  ## how far their lamps light the snow (m)
const LIT_FROM := 2500.0  ## and from how far one sees it (m)
const FLASH := 1.3  ## of the orange lamp (s)
const WHITE := Color(1.0, 0.95, 0.84)
const ORANGE := Color(1.0, 0.42, 0.06)
const RED := Color(0.55, 0.03, 0.03)

var machines: Array[Node3D] = []

var _world: World
var _routes: Array[SkiRoute] = []  ## one per machine
var _clocks: PackedFloat32Array = []
var _beacons: Array[MeshInstance3D] = []


func install(world: World, routes: Array[SkiRoute]) -> void:
	_world = world
	var lamps := LampGlow.halos([
		[Vector3(-0.8, 2.75, 1.5), Vector3(0, -0.1, 1).normalized(), Color(WHITE * 2.4, 0.0), 2.0, 0.7],
		[Vector3(0.8, 2.75, 1.5), Vector3(0, -0.1, 1).normalized(), Color(WHITE * 2.4, 0.0), 2.0, 0.7],
		[Vector3(0.0, 2.75, -1.2), Vector3(0, -0.1, -1).normalized(), Color(WHITE * 1.8, 0.0), 1.7, 0.7],
	])
	var beacon := LampGlow.halos([[Vector3(0.5, 3.1, 0.2), Vector3.ZERO, Color(ORANGE * 2.6, 0.0), 1.5, 0.0]])
	var body := _machine()
	for route in _chosen(routes):
		var machine := Node3D.new()
		machine.add_child(_part(body, null))
		machine.add_child(_part(lamps, LampGlow.halo()))
		_beacons.append(_part(beacon, LampGlow.halo()))
		machine.add_child(_beacons[-1])
		machine.add_child(_beam())
		add_child(machine)
		machines.append(machine)
		_routes.append(route)
		_clocks.append(machines.size() * 137.0)


static func at_work(hour: float) -> bool:
	return hour > EVENING.x and hour < EVENING.y or hour > MORNING.x and hour < MORNING.y


## The long groomed routes that are nearest to the road, never two next to each other.
func _chosen(routes: Array[SkiRoute]) -> Array[SkiRoute]:
	var gaps: Dictionary[SkiRoute, float] = {}
	for route in routes:
		if route.kind != SkiRoute.NORDIC and route.length() > LEAST and route.groomed.count(0) == 0:
			gaps[route] = _from_the_road(route)
	var nearest := gaps.keys()
	nearest.sort_custom(func(a: SkiRoute, b: SkiRoute) -> bool: return gaps[a] < gaps[b])
	var chosen: Array[SkiRoute] = []
	for route: SkiRoute in nearest:
		if chosen.size() < NUMBER and chosen.all(func(other: SkiRoute) -> bool: return _heart(other).distance_to(_heart(route)) > APART):
			chosen.append(route)
	return chosen


static func _heart(route: SkiRoute) -> Vector3:
	return route.position + route.place(route.length() - _stretch(route) / 2.0)


static func _stretch(route: SkiRoute) -> float:
	return minf(route.length(), STRETCH)


func _from_the_road(route: SkiRoute) -> float:
	var heart := _heart(route)
	var nearest := INF
	for k in range(0, _world.points.size(), ROAD_STEP):
		nearest = minf(nearest, _world.points[k].distance_to(heart))
	return nearest


func _process(delta: float) -> void:
	visible = _world.season.winter and at_work(_world.day_cycle.hour)
	if not visible:
		return
	var lit := _world.day_cycle.lamps_on
	for k in machines.size():
		_clocks[k] += delta
		_move(machines[k], _routes[k], _clocks[k])
		machines[k].get_child(1).set_instance_shader_parameter("lit", lit)
		_beacons[k].set_instance_shader_parameter("lit", 1.0 if fposmod(_clocks[k], FLASH) < FLASH * 0.35 else 0.0)
		machines[k].get_child(3).visible = lit > 0.0


## Up on one side of the run, down on the other.
func _move(machine: Node3D, route: SkiRoute, clock: float) -> void:
	var ride := _stretch(route) / SPEED
	var time := fposmod(clock, 2.0 * (ride + TURNING))
	var down := time < ride + TURNING
	time = time if down else time - ride - TURNING
	var along := minf(time, ride) * SPEED
	# across the run while it turns round
	var side := lerpf(LANE, -LANE, smoothstep(0.0, 1.0, (time - ride) / TURNING)) * (1.0 if down else -1.0)
	var turned := PI * smoothstep(0.0, 1.0, (time - ride) / TURNING)
	along = route.length() - (_stretch(route) - along if down else along)
	var here := route.place(along, 0.5 + side)
	var ahead := route.place(along + 3.0, 0.5 + side) - route.place(along - 3.0, 0.5 + side)
	ahead = ahead if down else -ahead
	machine.transform = Transform3D(Basis.looking_at(ahead, Vector3.UP, true) * Basis(Vector3.UP, turned), route.position + here)


static func _part(mesh: Mesh, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.visibility_range_end = SEEN
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


static func _beam() -> SpotLight3D:
	var light := SpotLight3D.new()
	light.position = Vector3(0, 2.8, 1.6)
	light.rotation = Vector3(-0.22, PI, 0)
	light.light_color = WHITE
	light.light_energy = 26.0
	light.spot_range = BEAM
	light.spot_angle = 52.0
	light.spot_attenuation = 0.8
	light.distance_fade_enabled = true
	light.distance_fade_begin = LIT_FROM
	light.distance_fade_length = 400.0
	return light


## Tracks, cabin, blade in front and tiller at the back, looking towards +z.
static func _machine() -> ArrayMesh:
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/lift.gdshader")
	var shapes := PaintedShapes.new()
	for side: float in [-1.0, 1.0]:
		shapes.use(PaintedShapes.RUBBER, 0.0, 0.9).box(Vector3(side * 1.45, 0.45, 0), Vector3(1.0, 0.8, 4.4))
		shapes.steel().rod([Vector3(side * 0.6, 0.7, 2.0), Vector3(side * 0.6, 0.6, 3.1)], 0.07)
	shapes.use(RED, 0.0, 0.35).box(Vector3(0, 1.15, -0.1), Vector3(2.5, 0.9, 4.0))
	shapes.box(Vector3(0, 1.75, -1.1), Vector3(2.2, 0.5, 1.7))
	shapes.glass().box(Vector3(0, 2.15, 0.75), Vector3(1.9, 1.1, 1.5))
	shapes.use(RED, 0.0, 0.35).box(Vector3(0, 2.72, 0.75), Vector3(2.0, 0.12, 1.65))
	shapes.box(Vector3(0, 0.6, 3.2), Vector3(4.6, 1.0, 0.14), Basis(Vector3.RIGHT, -0.15))
	shapes.use(PaintedShapes.DARK).box(Vector3(0, 0.35, -3.0), Vector3(4.6, 0.45, 0.9))
	shapes.steel().rod([Vector3(0, 0.9, -2.0), Vector3(0, 0.5, -2.9)], 0.09)
	return shapes.mesh(material)
