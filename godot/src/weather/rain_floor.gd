class_name RainFloor
extends RefCounted
## Where the rain stops around a player: roofs, canopies of the filling stations, vaults of the tunnels, ground. One height per
## square metre, kept up to date by a few rays per physics step, and given to the shaders as a picture
## (shaders/rain_floor.gdshaderinc). A cell always holds the same place of the world, modulo SIZE: moving only replaces the
## cells that come into reach.

const SIZE := 64  ## (m); a divisor of World.GRID, so that recentring the world changes nothing
const RAYS := 40  ## per physics step
const REACH := 30.0  ## above and below the eye (m)
const NONE := -10000.0  ## height of a cell not known yet: the rain falls through
const BETWEEN_RETRIES := 0.5  ## for the cells whose ground was not loaded yet (s)

var _world: World
var _image := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RF)
var _texture: ImageTexture
var _parameter: String
var _centre := Vector2i(1 << 20, 0)  ## cell under the eye
var _queue: Array[Vector2i] = []
var _missed: Array[Vector2i] = []
var _wait := 0.0
var _ray := PhysicsRayQueryParameters3D.new()
var _canopy: Array = []  ## the one nearby, see Canopies


func _init(world: World, seat: int) -> void:
	_world = world
	_ray.collision_mask = Car.GROUND_LAYER
	_parameter = "rain_floor_%d" % (seat + 1)
	_image.fill(Color(NONE, 0.0, 0.0))
	_texture = ImageTexture.create_from_image(_image)
	RenderingServer.global_shader_parameter_set(_parameter, _texture)


## The world has been recentred: the same cells, under other names.
func shift(movement: Vector3) -> void:
	var by := Vector2i(roundi(movement.x), roundi(movement.z))
	_centre -= by
	for list: Array[Vector2i] in [_queue, _missed]:
		for i in list.size():
			list[i] -= by


func follow(eye: Vector3, space: PhysicsDirectSpaceState3D, delta: float) -> void:
	var centre := Vector2i(floori(eye.x), floori(eye.z))
	if centre != _centre:
		_canopy = Canopies.near(eye + _world.offset)
		_reveal(centre)
	_wait -= delta
	if _wait <= 0.0:
		_wait = BETWEEN_RETRIES
		_queue.append_array(_missed)
		_missed.clear()
	var count := mini(RAYS, _queue.size())
	if count == 0:
		return
	for i in count:
		_measure(_queue[-1 - i], eye.y, space)
	_queue.resize(_queue.size() - count)
	_texture.update(_image)


## Empties the cells that come into reach and puts them in the queue. After a jump, the nearest ones are served first.
func _reveal(centre: Vector2i) -> void:
	var half := Vector2i.ONE * SIZE / 2
	var before := Rect2i(_centre - half, half * 2)
	var after := Rect2i(centre - half, half * 2)
	_centre = centre
	_queue = _queue.filter(after.has_point)
	_missed = _missed.filter(after.has_point)
	var columns := range(after.position.x, after.end.x)
	var fresh_columns := columns.filter(func(x: int) -> bool: return x < before.position.x or x >= before.end.x)
	var fresh: Array[Vector2i] = []
	for y in range(after.position.y, after.end.y):
		var known := y >= before.position.y and y < before.end.y
		for x: int in fresh_columns if known else columns:
			fresh.append(Vector2i(x, y))
			_note(fresh[-1], NONE)
	if fresh.size() == SIZE * SIZE:
		fresh.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - centre).length_squared() > (b - centre).length_squared())
	_queue.append_array(fresh)


func _measure(cell: Vector2i, height: float, space: PhysicsDirectSpaceState3D) -> void:
	var top := Vector3(cell.x + 0.5, height + REACH, cell.y + 0.5)
	if _world.season.shelter(top) > 0.4:  # inside the mountain
		_note(cell, top.y)
		return
	_ray.from = top
	_ray.to = top + Vector3.DOWN * REACH * 2.0
	var hit := space.intersect_ray(_ray)
	if hit.is_empty():
		_missed.append(cell)
		return
	var stop: float = hit.position.y
	if _canopy and Canopies.covers(_canopy, top.x + _world.offset.x, top.z + _world.offset.z):
		stop = maxf(stop, _canopy[0].y)
	_note(cell, stop)


func _note(cell: Vector2i, height: float) -> void:
	_image.set_pixel(posmod(cell.x, SIZE), posmod(cell.y, SIZE), Color(height, 0.0, 0.0))


## Height at which the rain stops at this place, NONE if it is not known.
func height_at(p: Vector3) -> float:
	var cell := Vector2i(floori(p.x), floori(p.z))
	if maxi(absi(cell.x - _centre.x), absi(cell.y - _centre.y)) >= SIZE / 2 - 1:
		return NONE
	return _image.get_pixel(posmod(cell.x, SIZE), posmod(cell.y, SIZE)).r
