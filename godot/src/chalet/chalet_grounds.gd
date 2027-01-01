class_name ChaletGrounds
extends Node3D
## The court behind the chalet, where the lane arrives (chalet_lane.gd): gravel held by a dry-stone wall where the slope falls
## away, fences, firewood against the house, lanterns. Same axes as chalet_house.gd.

const COURT := Rect2(-7.0, -23.5, 16.0, 11.0)  ## x and z (m)
const CELLS := Vector2i(16, 11)  ## of the grid of its heights
const LEVEL := -0.14  ## of the court, under the floor of the house (m)
const DEEP := 3.2  ## the walls go down this far (m)
const LANTERNS: Array[Vector3] = [Vector3(8.75, LEVEL, -17.6), Vector3(7.6, LEVEL, -23.25)]  ## on either side of the way in, which comes askew

var lanterns := ChaletLanterns.new()
var _heights: Array  ## rows from the back to the house, each from left to right (m)


## table: see chalet_site.gd.
func _init(table: Dictionary) -> void:
	_heights = table.court
	var ground := _show(_gravel())
	var shapes := TexturedShapes.new()
	_add_walls(shapes)
	var rails := _fences()
	for run in rails:
		ChaletCarpentry.add_fence(shapes, run)
	_add_woodpile(shapes)
	_show(shapes.mesh())
	for foot in LANTERNS:
		lanterns.add_on_post(foot, 1.3)
	lanterns.add(Vector3(ChaletHouse.DOOR.x + 0.85, 1.9, -ChaletHouse.DEPTH - 0.18), Vector3(0, 0.1, -0.5))
	lanterns.build()
	add_child(lanterns)
	_stop_the_cars(ground.mesh, rails)


## What nothing may grow on: the house and its terrace, then the court.
static func bounds() -> Array[Rect2]:
	return [Rect2(-7.4, -ChaletHouse.DEPTH - 1.0, 14.8, ChaletHouse.DEPTH + ChaletHouse.DECK.y + 2.0), COURT.grow(0.8)]


func _show(mesh: Mesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.visibility_range_end = ChaletSite.SEEN
	add_child(node)
	return node


## A place of the court, from its row and its column.
func _at(row: int, column: int) -> Vector3:
	var p := COURT.position + COURT.size * Vector2(float(column) / CELLS.x, float(row) / CELLS.y)
	return Vector3(p.x, _heights[row][column], p.y)


# ------------------------------------------------------------------ the ground

func _gravel() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in CELLS.y:
		for column in CELLS.x:
			var corners: Array[Vector3] = [_at(row, column), _at(row, column + 1), _at(row + 1, column + 1), _at(row + 1, column)]
			for k: int in [0, 1, 2, 0, 2, 3]:  # clockwise, seen from above
				surface.set_color(ChaletLane.GRAVEL)
				surface.set_uv(Vector2(1.0, _from_wall(corners[k])))  # see parking.gdshader
				surface.add_vertex(corners[k])
	surface.generate_normals()
	surface.index()
	var mesh := surface.commit()
	mesh.surface_set_material(0, Materials.named("parking"))
	return mesh


static func _from_wall(p: Vector3) -> float:
	return minf(minf(p.x - COURT.position.x, COURT.end.x - p.x), minf(p.z - COURT.position.y, 3.0))


## Of dry stone, around the court.
func _add_walls(shapes: TexturedShapes) -> void:
	var outline := PackedVector3Array()
	for column in CELLS.x + 1:
		outline.append(_at(CELLS.y, column))
	for row in range(CELLS.y - 1, -1, -1):
		outline.append(_at(row, CELLS.x))
	for column in range(CELLS.x - 1, -1, -1):
		outline.append(_at(0, column))
	for row in range(1, CELLS.y + 1):
		outline.append(_at(row, 0))
	var deep := Vector3.DOWN * DEEP
	for k in outline.size() - 1:
		shapes.face("v_stone", [outline[k] + deep, outline[k + 1] + deep, outline[k + 1], outline[k]], ChaletHouse.STONE * 0.9)


# ------------------------------------------------------------------ fences and firewood

## Where a car must not fall, except where the lane comes in.
func _fences() -> Array[PackedVector3Array]:
	var inside := 0.3
	var x := Vector2(COURT.position.x + inside, COURT.end.x - inside)
	var z := COURT.end.y - inside
	return [
		PackedVector3Array([Vector3(6.1, LEVEL, z), Vector3(x.y, LEVEL, z), Vector3(x.y, LEVEL, LANTERNS[0].z + 0.35)]),
		PackedVector3Array([Vector3(-6.0, LEVEL, z), Vector3(x.x, LEVEL, z), Vector3(x.x, LEVEL, -19.0)])]


## Against the wall at the back, under the roof.
static func _add_woodpile(shapes: TexturedShapes) -> void:
	var z := -ChaletHouse.DEPTH - 0.12
	for row in 7:
		for k in 22 - row % 2:
			var foot := Vector3(-5.3 + k * 0.155 + (row % 2) * 0.077, LEVEL + 0.08 + row * 0.134, z)
			ChaletCarpentry.add_log(shapes, foot, foot + Vector3(0, 0, -0.42), 0.078, ChaletCarpentry.LOG * (0.7 + 0.6 * fposmod((row * 22 + k) * 0.618, 1.0)))
	for x: float in [-5.45, -1.8]:
		ChaletCarpentry.add_log(shapes, Vector3(x, LEVEL - 0.1, z - 0.2), Vector3(x, LEVEL + 1.1, z - 0.2), 0.05)


# ------------------------------------------------------------------ what carries and stops the cars

func _stop_the_cars(ground: Mesh, rails: Array[PackedVector3Array]) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Car.GROUND_LAYER
	body.collision_mask = 0
	add_child(body)
	var floor_shape := CollisionShape3D.new()
	floor_shape.shape = ConcavePolygonShape3D.new()
	floor_shape.shape.backface_collision = true
	floor_shape.shape.set_faces(ground.get_faces())
	body.add_child(floor_shape)
	for run in rails:
		for k in run.size() - 1:
			ChaletCarpentry.add_barrier(body, run[k], run[k + 1], 1.0, 0.14)
	for foot in LANTERNS:
		ChaletCarpentry.add_barrier(body, foot + Vector3(0, 0, -0.07), foot + Vector3(0, 0, 0.07), 1.5, 0.14)
