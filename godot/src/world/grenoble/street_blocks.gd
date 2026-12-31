class_name StreetBlocks
extends RefCounted
## Reuse the game's materials and plants. A tile task only writes transforms and colours, grouped by block
## so that a single balcony in view does not draw the whole street.

const CELL := 96.0
const IRON := Color("293437")
const STONE := Color("d7c6a9")
const IVORY := Color("ede3cd")
const KERB := Color("b9b3a5")
const FLAGSTONE := Color("a99f91")

var frame := Transform3D.IDENTITY  ## x along the frontage, y up, z towards the street
var _root: Node3D
var _meshes: Dictionary
var _groups := {}


## Level cross section, with the X axis towards Briançon and Z towards the right shoulder.
static func road_frame(axis: PackedVector3Array, i: int, corner := Vector3.ZERO) -> Transform3D:
	var along := (axis[i + 1] - axis[i - 1]).slide(Vector3.UP).normalized()
	return Transform3D(Basis(along, Vector3.UP, along.cross(Vector3.UP)), axis[i] - corner)


func _init(tile: Node3D, meshes: Dictionary) -> void:
	_root = tile
	_meshes = meshes


func box(x: float, y: float, z: float, width: float, height: float, depth: float, colour: Color, kind := "trim", tilt := 0.0) -> void:
	var basis := Basis(Vector3.RIGHT, tilt).scaled_local(Vector3(width, height, depth))
	place(kind, Transform3D(basis, Vector3(x, y, z)), colour.srgb_to_linear())


func post(x: float, y: float, z: float, width: float, height: float, colour: Color) -> void:
	box(x, y, z, width, height, width, colour, "post")


func sign(text: String, x: float, y: float, z: float, width: float, height: float, dark := false) -> void:
	var letters: TextMesh = _meshes[text]
	var size := letters.get_aabb().size
	var scale := minf(width / size.x, height / size.y)
	var instance := MeshInstance3D.new()
	instance.mesh = letters
	if dark:
		instance.material_override = Materials.named("dark")
	instance.transform = frame * Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * scale), Vector3(x, y, z))
	instance.visibility_range_end = 105.0 if text in Grenoble.SHOPS else 240.0
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root.add_child(instance)


func bollard(x: float, z: float) -> void:
	post(x, 0.49, z, 0.094, 1.04, IRON)
	post(x, 0.92, z, 0.102, 0.07, IVORY)
	post(x, 1.02, z, 0.127, 0.055, IRON)
	post(x, 0.155, z, 0.16, 0.16, IRON)


func board(number: String, destination: String, z: float, direction: int) -> void:
	var road := frame
	frame *= Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(0, 0, z))
	for x in [-1, 1]:
		post(x, 1.15, 0, 0.116, 4.1, Color("878684"))
	var enamel := Color("244a75") if number == "A 480" else Color("24604e")
	box(0, 2.64, 0.08, 3.84, 0.96, 0.11, IVORY, "coping")
	box(0, 2.64, 0.141, 3.75, 0.87, 0.046, enamel)
	var side := 1.0 if direction == 1 else -1.0
	self.sign(destination, -side * 0.29, 2.64, 0.176, 2.72, 0.39)
	var plaque := Color("b23628") if number != "D 1091" else Color("f6c746")
	box(0, 3.36, 0.10, 1.46, 0.45, 0.092, plaque)
	self.sign(number, 0, 3.36, 0.156, 1.23, 0.27, number == "D 1091")
	var turn := Transform3D(Basis(Vector3.BACK, -0.78 * direction), Vector3(side * 1.39, 2.64, 0.178))
	frame *= turn
	box(0, 0, 0, 0.077, 0.53, 0.02, IVORY)
	var arrow := frame
	for wing in [-1, 1]:
		frame = arrow * Transform3D(Basis(Vector3.BACK, wing * 0.78), Vector3(wing * 0.095, 0.15, 0))
		box(0, 0, 0, 0.08, 0.33, 0.02, IVORY)
	frame = road


func place(kind: String, local: Transform3D, tint: Color) -> void:
	var t := frame * local
	var p := t.origin
	var key := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
	var cell: Dictionary = _groups.get_or_add(key, {})
	var buffer: PackedFloat32Array = cell.get_or_add(kind, PackedFloat32Array())
	var b := t.basis
	buffer.append_array(PackedFloat32Array([
		b.x.x, b.y.x, b.z.x, p.x, b.x.y, b.y.y, b.z.y, p.y, b.x.z, b.y.z, b.z.z, p.z,
		tint.r, tint.g, tint.b, tint.a]))


func solid(centre: Vector3, size: Vector3, slope := 0.0) -> void:
	var body := StaticBody3D.new()
	body.transform = frame.translated_local(centre)
	var shape := CollisionShape3D.new()
	if slope == 0:
		var obstacle := BoxShape3D.new()
		obstacle.size = size
		shape.shape = obstacle
	else:
		var wedge := ConvexPolygonShape3D.new()
		var points := PackedVector3Array()
		for x: float in [-size.x / 2, size.x / 2]:
			for z: float in [-size.z / 2, size.z / 2]:
				points.append(Vector3(x, -size.y / 2, z))
				points.append(Vector3(x, size.y / 2 + slope * x, z))
		wedge.points = points
		shape.shape = wedge
	body.add_child(shape)
	_root.add_child(body)


func finish() -> void:
	for cell: Dictionary in _groups.values():
		for kind: String in cell:
			var data: PackedFloat32Array = cell[kind]
			var batch := MultiMesh.new()
			batch.transform_format = MultiMesh.TRANSFORM_3D
			batch.use_colors = true
			batch.mesh = _meshes[kind]
			batch.instance_count = data.size() / 16
			batch.buffer = data
			var group := MultiMeshInstance3D.new()
			group.multimesh = batch
			match kind:
				"drum", "cap":
					group.visibility_range_end = 650.0
				"tree", "stone", "post":
					group.visibility_range_end = 480.0
				_:
					group.visibility_range_end = 220.0
			group.visibility_range_end_margin = 12.0
			_root.add_child(group)
