class_name TexturedShapes
extends RefCounted
## Draws the parts of a building with the photographed materials of the villages (materials.gd): flat faces and boxes,
## gathered in one mesh with one surface per material. The photos are laid in metres, tinted by the vertex colours.
## Outlines are given counterclockwise, as seen from outside.

const WALL := 0.4  ## a face whose normal rises less than this is a wall

var upright := false  ## the boards of what follows stand, instead of lying
var _surfaces: Dictionary[String, SurfaceTool] = {}


## A flat, convex outline. On a wall the photo follows the ground; on a roof, the slope.
func face(material: String, outline: PackedVector3Array, colour: Color) -> void:
	var normal := (outline[1] - outline[0]).cross(outline[2] - outline[0]).normalized()
	var across := Vector3.RIGHT if absf(normal.y) > 0.999 else Vector3.UP.cross(normal).normalized()
	var up := normal.cross(across)
	if upright:
		lay(material, outline, colour, up)
		return
	var on_wall := absf(normal.y) < WALL
	var surface := _surface(material)
	for k in range(1, outline.size() - 1):
		for corner: int in [0, k + 1, k]:
			var p := outline[corner]
			surface.set_normal(normal)
			surface.set_color(colour)
			surface.set_uv(Vector2(p.dot(across), 1.0 - (p.y if on_wall else p.dot(up))))
			surface.add_vertex(p)


## The same, with the photo laid along this direction: the grain of a beam follows it.
func lay(material: String, outline: PackedVector3Array, colour: Color, along: Vector3) -> void:
	var normal := (outline[1] - outline[0]).cross(outline[2] - outline[0]).normalized()
	var aside := normal.cross(along)
	var surface := _surface(material)
	for k in range(1, outline.size() - 1):
		for corner: int in [0, k + 1, k]:
			var p := outline[corner]
			surface.set_normal(normal)
			surface.set_color(colour)
			surface.set_uv(Vector2(p.dot(along), p.dot(aside)))
			surface.add_vertex(p)


## A beam between the middles of its two ends; size: its width, across and level, then its height (m).
func beam(material: String, from: Vector3, to: Vector3, size: Vector2, colour: Color) -> void:
	var along := (to - from).normalized()
	var across := (Vector3.UP.cross(along) if absf(along.y) < 0.99 else Vector3.RIGHT).normalized() * size.x / 2.0
	var up := along.cross(across).normalized() * size.y / 2.0
	var outline: Array[Vector3] = [-across - up, across - up, across + up, -across + up]
	for k in 4:
		var a := outline[k]
		var b := outline[(k + 1) % 4]
		lay(material, [from + a, from + b, to + b, to + a], colour, along)
	lay(material, [to + outline[0], to + outline[1], to + outline[2], to + outline[3]], colour, across.normalized())
	lay(material, [from + outline[3], from + outline[2], from + outline[1], from + outline[0]], colour, across.normalized())


## Seen from the front (from +z): between these two corners, at this depth.
func front(material: String, low: Vector2, high: Vector2, z: float, colour: Color) -> void:
	face(material, [Vector3(low.x, low.y, z), Vector3(high.x, low.y, z), Vector3(high.x, high.y, z), Vector3(low.x, high.y, z)], colour)


func box(material: String, low: Vector3, high: Vector3, colour: Color) -> void:
	var corner := func(x: int, y: int, z: int) -> Vector3:
		return Vector3(high.x if x else low.x, high.y if y else low.y, high.z if z else low.z)
	for side: Array in [
		[[0, 0, 1], [1, 0, 1], [1, 1, 1], [0, 1, 1]], [[1, 0, 0], [0, 0, 0], [0, 1, 0], [1, 1, 0]],
		[[1, 0, 1], [1, 0, 0], [1, 1, 0], [1, 1, 1]], [[0, 0, 0], [0, 0, 1], [0, 1, 1], [0, 1, 0]],
		[[0, 1, 1], [1, 1, 1], [1, 1, 0], [0, 1, 0]], [[0, 0, 0], [1, 0, 0], [1, 0, 1], [0, 0, 1]],
	]:
		face(material, side.map(func(c: Array) -> Vector3: return corner.call(c[0], c[1], c[2])), colour)


func mesh() -> ArrayMesh:
	var made := ArrayMesh.new()
	for material in _surfaces:
		_surfaces[material].index()
		_surfaces[material].commit(made)
		made.surface_set_material(made.get_surface_count() - 1, Materials.named(material))
	return made


func _surface(material: String) -> SurfaceTool:
	if not _surfaces.has(material):
		_surfaces[material] = SurfaceTool.new()
		_surfaces[material].begin(Mesh.PRIMITIVE_TRIANGLES)
	return _surfaces[material]
