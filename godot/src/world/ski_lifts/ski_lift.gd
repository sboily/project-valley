class_name SkiLift
extends Node3D
## One ski lift: its pylons, its stations, its cable, and what it carries, which the graphics card moves (see
## lift_carrier.gdshader). ski_lifts.gd tells it when to run.

const SEEN := 6000.0  ## pylons, stations and cable, from this far (m)
const CARRIERS_SEEN: Dictionary[String, float] = {
	LiftCarriers.GONDOLA: 5000.0,
	LiftCarriers.CABLE_CAR: 6000.0,
	LiftCarriers.CHAIRLIFT: 3500.0,
	LiftCarriers.DRAG_LIFT: 1200.0,
}
const RIDERS_SEEN := 1800.0  ## those who sit on the chairs (m)
const HANGING := 12.0  ## room under the cable for what it carries, which is drawn larger from afar (m)
const GONDOLA_FROM_AFAR := Vector2(4.0, 4.0)  ## one looks for its cabins from the bottom of the valley: see lift_motion.gdshaderinc
const STARTING := 12.0  ## time to reach full speed (s)
const WAITING := 60.0  ## of a cable car at each end (s)
const FAST := 3.0  ## from this speed, chairs and cabins let go of the cable in the stations, and spend the night there (m/s)
const PAINTS: Array[Color] = [Color("9aa3a8"), Color("b9bdbd"), Color("7d2622"), Color("2c4a66"), Color("56616a"), Color("c4c0b2")]

var kind := ""
var summer := false  ## it also runs in summer
var speed := 0.0  ## at full speed (m/s)
var running := 0.0  ## share of the full speed
var travelled := 0.0  ## by the cable (m)
var points: PackedVector3Array  ## of the cable, once around, from the origin of the lift (m)
var carriers: MultiMeshInstance3D
var riders: MultiMeshInstance3D  ## on a chairlift: the skiers who go up

var _length := 0.0  ## of the loop (m)
var _clock := 0.0  ## of the cable car (s)


func build(lift: Dictionary, first: int, pace: float, materials: Dictionary[StringName, ShaderMaterial], rank: int) -> void:
	name = String(lift.name).validate_node_name()
	kind = lift.kind
	summer = lift.summer
	speed = lift.speed
	position = Vector3(lift.origin[0], lift.origin[1], lift.origin[2])
	_length = points.size() * pace
	var bounds := AABB(points[0], Vector3.ZERO)
	for point in points:
		bounds = bounds.expand(point)
	_add_pylons(lift, materials)
	var ends := PaintedShapes.new()
	for station: Dictionary in lift.stations:
		LiftStations.add(ends, station, lift.gauge, kind == LiftCarriers.DRAG_LIFT)
	if not ends.is_empty():
		var node := MeshInstance3D.new()
		node.mesh = ends.mesh(materials.station)
		_show(node, SEEN, bounds)
	_add_cable(materials.cable, bounds)
	carriers = _hung(LiftCarriers.mesh(kind, lift.seats, materials.carried), lift.carriers, first)
	carriers.set_instance_shader_parameter("paint", _colour(lift.paint) if lift.has("paint") else PAINTS[rank % PAINTS.size()])
	if kind == LiftCarriers.GONDOLA:
		carriers.set_instance_shader_parameter("from_afar", GONDOLA_FROM_AFAR)
	_show(carriers, CARRIERS_SEEN[kind], bounds.grow(HANGING))
	if kind == LiftCarriers.CHAIRLIFT:
		riders = _hung(LiftCarriers.riders(lift.seats, materials.riders), lift.carriers, first)
		_show(riders, RIDERS_SEEN, bounds.grow(HANGING))


## open: whether it should be running. garage: whether its cabins or chairs are taken off the cable while it is closed.
func operate(delta: float, open: bool, garage: bool) -> void:
	running = move_toward(running, 1.0 if open else 0.0, delta / STARTING)
	carriers.visible = running > 0.0 or not garage
	if running <= 0.0:
		return
	if kind == LiftCarriers.CABLE_CAR:
		_go_back_and_forth(delta * running)
	else:
		travelled = fposmod(travelled + speed * smoothstep(0.0, 1.0, running) * delta, _length)
	carriers.set_instance_shader_parameter("travelled", travelled)
	if riders:
		riders.set_instance_shader_parameter("travelled", travelled)


## Whether its cabins or chairs can be taken off the cable.
func detaches() -> bool:
	return kind == LiftCarriers.DRAG_LIFT or kind != LiftCarriers.CABLE_CAR and speed > FAST


## Places of what it carries, in the world, as the graphics card computes them.
func carrier_place(index: int) -> Vector3:
	var pace := _length / points.size()
	var along := fposmod(carriers.multimesh.get_instance_custom_data(index).r * points.size() + travelled / pace, points.size())
	return global_transform * points[int(along)].lerp(points[(int(along) + 1) % points.size()], fmod(along, 1.0))


## One cabin goes up while the other comes down, then both wait.
func _go_back_and_forth(delta: float) -> void:
	var ride := _length / 2 / speed
	_clock = fposmod(_clock + delta, 2 * (ride + WAITING))
	var way_back := _clock > ride + WAITING
	var share := clampf((_clock - (ride + WAITING if way_back else 0.0)) / ride, 0.0, 1.0)
	share = clampf(share + sin(share * TAU) / TAU * -0.35, 0.0, 1.0)  # slower near the stations
	travelled = (1.0 - share if way_back else share) * _length * 0.49


func _add_pylons(lift: Dictionary, materials: Dictionary[StringName, ShaderMaterial]) -> void:
	var shafts: Array[Transform3D] = []
	var heads: Array[Transform3D] = []
	for pylon: Array in lift.pylons:
		shafts.append(LiftPylons.shaft_place(pylon, kind))
		heads.append(LiftPylons.head_place(pylon))
	var painted := lift.has("pylon_paint")
	for part: Array in [[LiftPylons.shaft(materials.shaft, painted), shafts], [LiftPylons.head(kind, lift.gauge, materials.head, painted), heads]]:
		var node := _repeated(part[0], part[1].size())
		if painted:
			node.set_instance_shader_parameter("paint", _colour(lift.pylon_paint))
		for k: int in part[1].size():
			node.multimesh.set_instance_transform(k, part[1][k])
		_show(node, SEEN, node.multimesh.get_aabb())


func _add_cable(material: ShaderMaterial, bounds: AABB) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for k in points.size() + 1:
		var here := points[k % points.size()]
		surface.set_normal((points[(k + 1) % points.size()] - points[(k - 1 + points.size()) % points.size()]).normalized())
		for side: float in [-1.0, 1.0]:
			surface.set_uv(Vector2(side, 0))
			surface.add_vertex(here)
	var node := MeshInstance3D.new()
	node.mesh = surface.commit()
	node.mesh.surface_set_material(0, material)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_show(node, SEEN, bounds.grow(1.0))


## What the cable carries, evenly spread along it; first: rank of its first point in the picture of all the cables.
func _hung(mesh: Mesh, count: int, first: int) -> MultiMeshInstance3D:
	var node := _repeated(mesh, count, true)
	for k in count:
		node.multimesh.set_instance_transform(k, Transform3D())
		node.multimesh.set_instance_custom_data(k, Color(float(k) / count, 0, 0, 0))
	node.set_instance_shader_parameter("first", first)
	node.set_instance_shader_parameter("points", points.size())
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


static func _repeated(mesh: Mesh, count: int, with_data := false) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.multimesh = MultiMesh.new()
	node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	node.multimesh.use_custom_data = with_data
	node.multimesh.mesh = mesh
	node.multimesh.instance_count = count
	return node


## The workshop writes colours as the lighting counts them, the shader reads them as they are chosen on a screen.
static func _colour(linear: Array) -> Color:
	return Color(linear[0], linear[1], linear[2]).linear_to_srgb()


## Godot measures the distance to the middle of a part, which may be far from its nearest end.
func _show(node: GeometryInstance3D, distance: float, bounds: AABB) -> void:
	node.custom_aabb = bounds
	node.visibility_range_end = distance + bounds.size.length() / 2
	add_child(node)
