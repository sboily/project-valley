class_name PaintedShapes
extends RefCounted
## Draws simple things, such as the parts of the ski lifts and the skiers: boxes, tubes and shells, gathered in one mesh
## painted by its vertices (see lift.gdshaderinc). Outlines are given counterclockwise, as seen from outside.

const STEEL := Color(0.42, 0.44, 0.45)  ## galvanised
const DARK := Color(0.035, 0.037, 0.04)
const RUBBER := Color(0.02, 0.02, 0.02)
const GLASS := Color(0.025, 0.035, 0.042)
const CONCRETE := Color(0.33, 0.32, 0.30)
const WOOD := Color(0.20, 0.11, 0.06)
const WHEEL_SIDES := 28

var _surface := SurfaceTool.new()
var _colour := Color.WHITE
var _finish := Vector2(0.0, 0.5)  ## metal, roughness
var _limb := Vector2.ZERO  ## number of the limb, height of its joint (m)
var _count := 0


func _init() -> void:
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)


## What follows has this colour (linear).
func use(colour: Color, metal := 0.0, roughness := 0.55) -> PaintedShapes:
	_colour = Color(sqrt(colour.r), sqrt(colour.g), sqrt(colour.b), 0.0)
	_finish = Vector2(metal, roughness)
	return self


func steel() -> PaintedShapes:
	return use(STEEL, 0.75, 0.5)


func glass() -> PaintedShapes:
	return use(GLASS, 0.0, 0.08)


## What follows has the paint of the lift; or one of the colours of a skier, chosen by the shader from this number.
func painted(which := 1.0, roughness := 0.35) -> PaintedShapes:
	_colour = Color(1, 1, 1, which)
	_finish = Vector2(0.0, roughness)
	return self


## What follows belongs to a limb, which the shader moves around a joint at this height.
func limb(number := 0, joint := 0.0) -> PaintedShapes:
	_limb = Vector2(number, joint)
	return self


func is_empty() -> bool:
	return _count == 0


func mesh(material: Material) -> ArrayMesh:
	_surface.index()
	var made := _surface.commit()
	made.surface_set_material(0, material)
	return made


func box(centre: Vector3, size: Vector3, turned := Basis()) -> void:
	var x := turned.x * size.x / 2
	var y := turned.y * size.y / 2
	var z := turned.z * size.z / 2
	for side: Array in [[x, y, z], [y, z, x], [z, x, y]]:
		for way: float in [1.0, -1.0]:
			var out: Vector3 = side[2] * way
			var across: Vector3 = side[0] * way
			var up: Vector3 = side[1]
			polygon([centre + out - across - up, centre + out + across - up, centre + out + across + up, centre + out - across + up])


## A flat, convex outline.
func polygon(outline: PackedVector3Array) -> void:
	var normal := Vector3.ZERO
	for k in range(1, outline.size() - 1):
		normal += (outline[k] - outline[0]).cross(outline[k + 1] - outline[0])
	if normal.length_squared() < 1e-12:
		return
	normal = normal.normalized()
	for k in range(1, outline.size() - 1):
		for corner: int in [0, k + 1, k]:
			_vertex(outline[corner], normal)


func tube(from: Vector3, to: Vector3, radius: float, end_radius := -1.0, sides := 6) -> void:
	end_radius = radius if end_radius < 0.0 else end_radius
	var along := (to - from).normalized()
	var right := along.cross(Vector3.RIGHT if absf(along.x) < 0.9 else Vector3.UP).normalized()
	var up := along.cross(right)
	for k in sides:
		var a := _around(right, up, k, sides)
		var b := _around(right, up, k + 1, sides)
		var corners: Array[Vector3] = [from + a * radius, from + b * radius, to + b * end_radius, to + a * end_radius]
		var normals: Array[Vector3] = [a, b, b, a]
		for corner: int in [0, 2, 1, 0, 3, 2]:
			_vertex(corners[corner], normals[corner])


## An egg standing upright; size: its width, height and length.
func egg(centre: Vector3, size: Vector3, sides := 8, rings := 5) -> void:
	for ring in rings:
		for k in sides:
			var corners: Array[Vector3] = []
			for step: Vector2i in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, 0)]:
				var up := PI * float(ring + step.y) / rings - PI / 2
				var around := -TAU * float(k + step.x) / sides
				corners.append(Vector3(cos(around) * cos(up), sin(up), sin(around) * cos(up)))
			for corner: int in [0, 1, 2, 0, 2, 3]:
				_vertex(centre + corners[corner] * size / 2, (corners[corner] / size).normalized())


## A path of tubes.
func rod(points: PackedVector3Array, radius: float, sides := 5) -> void:
	for k in points.size() - 1:
		tube(points[k], points[k + 1], radius, radius, sides)


## The skin between two outlines of as many points, one above the other.
func skin(below: PackedVector3Array, above: PackedVector3Array) -> void:
	for k in below.size():
		var next := (k + 1) % below.size()
		polygon([below[k], below[next], above[next], above[k]])


## A wheel lying flat, with its spokes.
func wheel(centre: Vector3, radius: float) -> void:
	for k in WHEEL_SIDES:
		var a := centre + _around(Vector3.RIGHT, Vector3.BACK, k, WHEEL_SIDES) * radius
		var b := centre + _around(Vector3.RIGHT, Vector3.BACK, k + 1, WHEEL_SIDES) * radius
		box((a + b) / 2, Vector3(0.14, 0.2, a.distance_to(b) * 1.05), Basis(Vector3.UP, atan2(b.x - a.x, b.z - a.z)))
	for k in 6:
		var out := _around(Vector3.RIGHT, Vector3.BACK, k, 6)
		box(centre + out * radius / 2, Vector3(0.1, 0.12, radius), Basis(Vector3.UP, atan2(out.x, out.z)))


## A rectangle with cut corners, seen from above.
static func rounded(width: float, length: float, y: float, cut: float) -> PackedVector3Array:
	var x := width / 2
	var z := length / 2
	return [
		Vector3(-x + cut, y, z), Vector3(x - cut, y, z), Vector3(x, y, z - cut), Vector3(x, y, -z + cut),
		Vector3(x - cut, y, -z), Vector3(-x + cut, y, -z), Vector3(-x, y, -z + cut), Vector3(-x, y, z - cut),
	]


static func _around(right: Vector3, up: Vector3, k: int, sides: int) -> Vector3:
	var angle := TAU * k / sides
	return right * cos(angle) + up * sin(angle)


func _vertex(place: Vector3, normal: Vector3) -> void:
	_surface.set_normal(normal)
	_surface.set_color(_colour)
	_surface.set_uv(_finish)
	_surface.set_uv2(_limb)
	_surface.add_vertex(place)
	_count += 1
