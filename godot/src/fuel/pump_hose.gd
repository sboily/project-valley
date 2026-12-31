class_name PumpHose
extends Node3D
## The hose that hangs from a pump to the filler flap of a car, and its nozzle.

const COLORS := {"SP98": Color("2f8f3a"), "SP95-E10": Color("4fb04a"), "Diesel": Color("f2c500")}  ## of the nozzle, for each fuel
const RADIUS := 0.016  ## (m)
const SIDES := 8
const LENGTHS := 28
const GRIP_END := Vector3(0, -0.098, 0.245)  ## where the hose begins, from the end of the filler neck (m)

var _hose := MeshInstance3D.new()
var _nozzle := MeshInstance3D.new()
var _flap: FuelFlap  ## of the car being refuelled


func _init() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	visible = false
	_hose.material_override = rubber()
	add_child(_hose)
	add_child(_nozzle)


static func rubber() -> StandardMaterial3D:
	var surface := StandardMaterial3D.new()
	surface.albedo_color = Color(0.012, 0.012, 0.013)
	surface.roughness = 0.5
	surface.cull_mode = BaseMaterial3D.CULL_DISABLED
	return surface


## The flap on the pump's side opens. offset: see World.offset.
func connect_to(car: Car, pump: FuelStations.Pump, offset: Vector3) -> void:
	_flap = car.fuel_flap()
	_flap.open(pump.side)
	var neck := car.global_transform * _flap.mouth(pump.side)
	_nozzle.mesh = _nozzle_mesh(COLORS[car.spec.fuel_type])
	_nozzle.transform = Transform3D(neck.basis, neck.origin + offset)
	_hose.position = pump.spot
	_hose.mesh = tube(_curve(_nozzle.transform * GRIP_END - pump.spot, neck.basis.z), RADIUS)
	visible = true


## The nozzle goes back to the pump.
func put_away() -> void:
	visible = false
	if is_instance_valid(_flap):
		_flap.shut()
	_flap = null


## From the end of the neck, where its spout goes in, to the handle outside; z is the way out.
static func _nozzle_mesh(colour: Color) -> ArrayMesh:
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://shaders/lift.gdshader")
	var shapes := PaintedShapes.new()
	shapes.steel().tube(Vector3(0, 0, -0.04), Vector3(0, 0, 0.05), 0.011, 0.012, 10)
	shapes.use(colour.srgb_to_linear(), 0.0, 0.45)
	var lean := Basis(Vector3.RIGHT, 0.35)
	shapes.box(Vector3(0, -0.012, 0.10), Vector3(0.042, 0.06, 0.12), lean)
	shapes.box(Vector3(0, -0.058, 0.195), Vector3(0.036, 0.042, 0.13), Basis(Vector3.RIGHT, 0.75))
	shapes.use(PaintedShapes.DARK).rod([Vector3(0, -0.05, 0.085), Vector3(0, -0.11, 0.12), Vector3(0, -0.135, 0.20), GRIP_END], 0.006)
	return shapes.mesh(paint)


## Line of the hose, from the foot of the pump to the nozzle.
static func _curve(tip: Vector3, outside: Vector3) -> Array[Vector3]:
	var toward := (tip * Vector3(1, 0, 1)).normalized()
	var start := toward * 0.30 + Vector3.UP * 1.55
	var end := tip
	var points: Array[Vector3] = []
	for i in LENGTHS + 1:
		points.append(start.bezier_interpolate(start + toward * 0.30 + Vector3.DOWN * 1.25, end + outside * 0.45 + Vector3.DOWN * 0.55, end, float(i) / LENGTHS))
	return points


static func tube(axis: Array[Vector3], radius: float) -> Mesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in axis.size():
		var along := (axis[mini(i + 1, axis.size() - 1)] - axis[maxi(i - 1, 0)]).normalized()
		var x := along.cross(Vector3.UP if absf(along.y) < 0.95 else Vector3.RIGHT).normalized()
		var y := x.cross(along)
		for k in SIDES + 1:
			var normal := x * cos(k * TAU / SIDES) + y * sin(k * TAU / SIDES)
			surface.set_normal(normal)
			surface.add_vertex(axis[i] + normal * radius)
	for i in axis.size() - 1:
		for k in SIDES:
			for corner: int in [0, SIDES + 1, 1, 1, SIDES + 1, SIDES + 2]:
				surface.add_index(i * (SIDES + 1) + k + corner)
	return surface.commit()
