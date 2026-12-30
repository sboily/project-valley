class_name TexturedShapes
extends RefCounted
## Draws the parts of a building with the photographed materials of the villages (materials.gd): flat faces and boxes,
## gathered in one mesh with one surface per material. The photos are laid in metres, tinted by the vertex colours.
## Outlines are given counterclockwise, as seen from outside.

const WALL := 0.4  ## a face whose normal rises less than this is a wall

var _surfaces: Dictionary[String, SurfaceTool] = {}


## A flat, convex outline. On a wall the photo follows the ground; on a roof, the slope.
func face(material: String, outline: PackedVector3Array, colour: Color) -> void:
	var normal := (outline[1] - outline[0]).cross(outline[2] - outline[0]).normalized()
	var across := Vector3.RIGHT if absf(normal.y) > 0.999 else Vector3.UP.cross(normal).normalized()
	var up := normal.cross(across)
	var on_wall := absf(normal.y) < WALL
	var surface := _surface(material)
	for k in range(1, outline.size() - 1):
		for corner: int in [0, k + 1, k]:
			var p := outline[corner]
			surface.set_normal(normal)
			surface.set_color(colour)
			surface.set_uv(Vector2(p.dot(across), 1.0 - (p.y if on_wall else p.dot(up))))
			surface.add_vertex(p)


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
