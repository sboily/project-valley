class_name TrafficBus
extends TrafficCar
## A bus of the traffic: it calls at the stops of its run, pulls over there as far as the road allows, and shows its line and
## where it goes. Its shape and its livery come from "workshop garage" (tools/workshop/cars/bus_models.py).

const FOLDER := "res://assets/garage/"
## Same entries as in traffic_models.gd, and: windows, their lower and upper edges (m); board, height and distance from the
## front of the sign above the windscreen, and how far it leans back (m, m, degrees); rear_sign: its height (m).
const MODELS: Dictionary[String, Dictionary] = {
	city_bus = {
		number = 15, length = 10.7, half_width = 1.25, height = 3.24, axles = Vector2(2.65, 7.95), track = 1.2, wheel = 0.48, wheel_design = 2, mass = 13000.0,
		lamps = Vector2(0.72, 1.0), plates = [Vector3(0.5, 5.33, 0), Vector3(0.62, 5.36, 0)], paint = [Color.WHITE], voice = 0.58, horn = 0.56,
		windows = Vector2(1.28, 2.68), board = Vector3(2.70, 0.255, 14.0), rear_sign = 2.35,
	},
	coach = {
		number = 16, length = 12.2, half_width = 1.26, height = 3.62, axles = Vector2(2.8, 8.9), track = 1.21, wheel = 0.5, wheel_design = 2, mass = 14500.0,
		lamps = Vector2(0.78, 1.1), plates = [Vector3(0.52, 6.08, 0), Vector3(0.66, 6.11, 0)], paint = [Color.WHITE], voice = 0.56, horn = 0.54,
		windows = Vector2(1.72, 3.08), board = Vector3(2.80, 0.435, 18.0), rear_sign = 2.75,
	},
}
const SEEN := 90.0  ## a driver begins to think of the next stop this far from it (m)
const HALT := 8.0  ## at a stop (s)
const LONGEST_HALT := 25.0  ## when it is early (s)
const NEAR_ENOUGH := 2.5  ## it opens its doors this close to its place (m)
const PULL_OVER := 24.0  ## it takes this long to leave its lane, and to come back (m)
const AMBER := Color(1.0, 0.42, 0.03)  ## of its signs
const LIT: Array[Color] = [Color(1.0, 0.80, 0.52, 0.30), Color(1.0, 0.90, 0.70, 0.75)]  ## its windows at night: lower edge, upper edge
const LEGIBLE_SIGN := 220.0  ## (m)

static var _bodies: Dictionary[String, Mesh] = {}
static var _lit_windows: StandardMaterial3D

var run: BusLines.Run
var _service: BusService
var _next := 0  ## rank of the next stop in the run
var _waited := 0.0  ## at this stop (s)
var _windows := MeshInstance3D.new()


func _init(its_run: BusLines.Run, service: BusService, random: RandomNumberGenerator) -> void:
	run = its_run
	_service = service
	super(MODELS[run.line.vehicle].number, random)
	turns_off = 0
	temper = random.randf_range(0.86, 0.94)
	_light_windows()
	_write_signs()


static func length_of(vehicle: String) -> float:
	return MODELS[vehicle].length


func _find_spec() -> Dictionary:
	return MODELS[run.line.vehicle]


func _body_mesh() -> Mesh:
	var vehicle: String = run.line.vehicle
	if not _bodies.has(vehicle):
		var scene: Node = (load(FOLDER + vehicle + ".glb") as PackedScene).instantiate()
		var mesh: Mesh = (scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		scene.free()
		var material := ShaderMaterial.new()
		material.shader = preload("res://shaders/simple_car.gdshader")
		material.set_shader_parameter("board", load(FOLDER + vehicle + "_a.png"))
		material.set_shader_parameter("properties", load(FOLDER + vehicle + "_f.png"))
		mesh.surface_set_material(0, material)
		_bodies[vehicle] = mesh
	return _bodies[vehicle]


# ------------------------------------------------------------------ signs and windows

func _write_signs() -> void:
	var board: Vector3 = spec.board
	var number: String = run.line.number
	var front := half_size.y - board.y + 0.03
	_write("%s  %s" % [number, run.destination()], 0.20, 1.9, Vector3(0, board.x, front), Vector3(-board.z, 0, 0))
	_write(number, 0.24, 0.6, Vector3(0, spec.rear_sign, -half_size.y - 0.02), Vector3(0, 180, 0))
	_write("%s  %s" % [number, run.destination()], 0.13, 1.4, Vector3(-half_size.x - 0.02, spec.windows.y - 0.16, half_size.y - 2.75), Vector3(0, -90, 0))


## height: of the letters; widest: the text shrinks to fit (m).
func _write(text: String, height: float, widest: float, place: Vector3, turned: Vector3) -> void:
	var label := Label3D.new()
	label.text = text.to_upper()
	label.font = Look.bold(700)
	label.font_size = 64
	label.outline_size = 0
	var width := label.font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size).x
	label.pixel_size = minf(height / (0.72 * label.font_size), widest / width)
	label.modulate = AMBER
	label.double_sided = false
	label.position = place
	label.rotation_degrees = turned
	label.layers = Car.CARS_VISUAL_LAYER
	label.visibility_range_end = LEGIBLE_SIGN
	_body.add_child(label)


## At night, the light inside is seen through the windows of both sides.
func _light_windows() -> void:
	if _lit_windows == null:
		_lit_windows = StandardMaterial3D.new()
		_lit_windows.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_lit_windows.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_lit_windows.vertex_color_use_as_albedo = true
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var low: float = spec.windows.x + 0.12
	var high: float = spec.windows.y - 0.32
	var x := half_size.x + 0.012
	var z := half_size.y - 2.2
	while z > -half_size.y + 1.6:
		for side: float in [1.0, -1.0]:
			var corners: Array[Vector3] = [Vector3(x, low, z), Vector3(x, low, z - 1.2), Vector3(x, high, z - 1.2), Vector3(x, high, z)]
			for k: int in ([0, 2, 1, 0, 3, 2] if side > 0.0 else [0, 1, 2, 0, 2, 3]):
				tool.set_normal(Vector3(side, 0, 0))
				tool.set_color(LIT[int(k > 1)])
				tool.add_vertex(corners[k] * Vector3(side, 1, 1))
		z -= 1.35
	_windows.mesh = tool.commit()
	_windows.material_override = _lit_windows
	_windows.layers = Car.CARS_VISUAL_LAYER
	_windows.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_windows.visibility_range_end = 700.0
	_windows.visible = false
	_body.add_child(_windows)


func set_night(dark: bool, night: bool) -> void:
	super(dark, night)
	_windows.visible = night


# ------------------------------------------------------------------ at the stops

func change_lane(new_lane: int, place: float) -> void:
	super(new_lane, place)
	turns_off = 0


## Free road before the next stop (m); INF if it is not close.
func headway() -> float:
	var nose := s + half_size.y
	while _next < run.stops.size() and (run.stops[_next].along < nose - NEAR_ENOUGH or not run.stops[_next].is_served() and run.stops[_next].along < nose + SEEN):
		_next += 1
		_waited = 0.0
	if _next == run.stops.size() or lane != run.lane:
		return INF
	var free := run.stops[_next].along - nose
	return free if free < SEEN else INF


## Whether it has called at all its stops: it then only drives out of sight.
func has_finished() -> bool:
	return _next == run.stops.size()


func animate(delta: float, acceleration: float) -> void:
	super(delta, acceleration)
	if v < 0.2 and headway() < NEAR_ENOUGH:
		_waited += delta
		if _waited > _halt():
			_next += 1
			_waited = 0.0


## How long it halts here: longer when it is early, not when time flies (s).
func _halt() -> float:
	var early := (run.minutes[_next] - _service.minute) * 60.0
	return clampf(early, HALT, LONGEST_HALT) if _service.rate == 1.0 else HALT


## It leaves its lane around the places where it halts, both axles one after the other.
func _on_lane(lanes: TrafficLanes, place: float) -> Vector3:
	var here := super(lanes, place)
	var shift := 0.0
	for k in range(maxi(_next - 1, 0), mini(_next + 1, run.stops.size())):
		var stop := run.stops[k]
		var beyond := place - stop.along  # the front axle halts a little before it, the rear one by the length of the bus
		shift = maxf(shift, stop.aside * smoothstep(-half_size.y * 2.0 - PULL_OVER, -half_size.y * 2.0, beyond) * smoothstep(PULL_OVER, 0.0, beyond))
	if shift < 0.001:
		return here
	var ahead := lanes.position_at(lane, place + TrafficLanes.SPACING) - lanes.position_at(lane, place - TrafficLanes.SPACING)
	return here + ahead.cross(Vector3.UP).normalized() * shift
