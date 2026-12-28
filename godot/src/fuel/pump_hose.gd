class_name PumpHose
extends Node3D
## The hose that hangs from a pump to the filler flap of a car, and its nozzle.

const COLORS := {"SP98": Color("2f8f3a"), "SP95-E10": Color("4fb04a"), "Diesel": Color("f2c500")}  ## of the nozzle, for each fuel
const RADIUS := 0.016  ## (m)
const SIDES := 8
const LENGTHS := 28

var _hose := MeshInstance3D.new()
var _nozzle := MeshInstance3D.new()


func _init() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	visible = false
	for part: Array in [[_hose, Color(0.012, 0.012, 0.013)], [_nozzle, Color.WHITE]]:
		var surface := StandardMaterial3D.new()
		surface.albedo_color = part[1]
		surface.roughness = 0.5
		part[0].material_override = surface
		add_child(part[0])
	(_hose.material_override as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	_nozzle.mesh = BoxMesh.new()
	(_nozzle.mesh as BoxMesh).size = Vector3(0.045, 0.17, 0.10)


## The flap is on the pump's side. offset: see World.offset.
func connect_to(car: Car, pump: FuelStations.Pump, offset: Vector3) -> void:
	var flap: Vector3 = car.spec.flap
	var outside := car.global_basis.x * pump.side
	var tip := car.global_transform * Vector3(flap.x * pump.side, flap.y, flap.z) + offset
	_hose.position = pump.spot
	_hose.mesh = _tube(_curve(tip - pump.spot, outside))
	_nozzle.transform = Transform3D(Basis.looking_at(outside, Vector3.UP) * Basis(Vector3.RIGHT, 0.5), tip + outside * 0.07 + Vector3.DOWN * 0.03)
	(_nozzle.material_override as StandardMaterial3D).albedo_color = COLORS[car.spec.fuel_type]
	visible = true


## Line of the hose, from the foot of the pump to the nozzle.
static func _curve(tip: Vector3, outside: Vector3) -> Array[Vector3]:
	var toward := (tip * Vector3(1, 0, 1)).normalized()
	var start := toward * 0.30 + Vector3.UP * 1.55
	var end := tip + outside * 0.12
	var points: Array[Vector3] = []
	for i in LENGTHS + 1:
		points.append(start.bezier_interpolate(start + toward * 0.30 + Vector3.DOWN * 1.25, end + outside * 0.45 + Vector3.DOWN * 0.55, end, float(i) / LENGTHS))
	return points


static func _tube(axis: Array[Vector3]) -> Mesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in axis.size():
		var along := (axis[mini(i + 1, axis.size() - 1)] - axis[maxi(i - 1, 0)]).normalized()
		var x := along.cross(Vector3.UP if absf(along.y) < 0.95 else Vector3.RIGHT).normalized()
		var y := x.cross(along)
		for k in SIDES + 1:
			var normal := x * cos(k * TAU / SIDES) + y * sin(k * TAU / SIDES)
			surface.set_normal(normal)
			surface.add_vertex(axis[i] + normal * RADIUS)
	for i in axis.size() - 1:
		for k in SIDES:
			for corner: int in [0, SIDES + 1, 1, 1, SIDES + 1, SIDES + 2]:
				surface.add_index(i * (SIDES + 1) + k + corner)
	return surface.commit()
