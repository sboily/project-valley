class_name Clearing
extends RefCounted
## A place that something of the game itself, not of the scenery, has been built on: nothing else may stand there. The
## dresser of the tiles (tile_dresser.gd) leaves out the plants, the rocks and the snowdrifts that would.

var _place: Transform3D  ## of the thing built, in the axes of the tile
var _bounds: Array[Rect2] = []  ## on the ground, in the axes of the thing built (x, z)


func _init(place: Transform3D, bounds: Array[Rect2]) -> void:
	_place = place.affine_inverse()
	_bounds = bounds


## margin: this close to it counts too (m).
func holds(p: Vector3, margin := 0.0) -> bool:
	var here := _place * p
	return _bounds.any(func(bounds: Rect2) -> bool: return bounds.grow(margin).has_point(Vector2(here.x, here.z)))


## The plants of a MultiMesh buffer (transform first, "size" floats each) that may stay.
static func thin(buffer: PackedFloat32Array, size: int, clearings: Array, margin := 0.0) -> PackedFloat32Array:
	if clearings.is_empty():
		return buffer
	var kept := PackedFloat32Array()
	var from := 0  # beginning of what is kept, copied in one go
	for i in range(0, buffer.size(), size):
		var p := Vector3(buffer[i + 3], buffer[i + 7], buffer[i + 11])
		if clearings.any(func(clearing: Clearing) -> bool: return clearing.holds(p, margin)):
			kept.append_array(buffer.slice(from, i))
			from = i + size
	if from == 0:
		return buffer
	kept.append_array(buffer.slice(from))
	return kept
