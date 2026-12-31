class_name Closures
extends Node3D
## Where the scenery of the route has not been downloaded (packs.gd), the road is closed: a barrier stands across it, no
## start is possible beyond, and a car that gets past is put back on the open road.

const EDGE := 45.0  ## ground needed all around a point for it to be open (m)
const SHORT := 400.0  ## an open stretch shorter than this stays closed (m)
const SETBACK := 90.0  ## a car brought back starts again this far from the barrier (m)

var all_open := true
var closed_stretches: Array[Vector2i] = []  ## [first point, last point] of the centre line
var _world: World
var _open := PackedByteArray()  ## for each point of the centre line, 1 or 0


func install(world: World) -> void:
	_world = world
	review()


## To be called again when a pack joins the game.
func review() -> void:
	for n in get_children():
		n.queue_free()
	all_open = _world.scenery.complete()
	_open.resize(_world.points.size())
	_open.fill(1)
	closed_stretches.clear()
	if all_open:
		return
	for i in _open.size():
		_open[i] = int(is_open(_world.points[i]))
	for road in _world.stretches:
		_close_short_pieces(road)
		_block_ends(road)


func _close_short_pieces(road: Stretch) -> void:
	var least := roundi(SHORT / float(_world.route.step))
	var i := road.first
	while i <= road.last:
		var j := i
		while j <= road.last and _open[j] == _open[i]:
			j += 1
		if _open[i] == 1 and j - i < least:
			for k in range(i, j):
				_open[k] = 0
		i = j


## Notes the closed stretches of this road; a barrier stands on the last open point before each.
func _block_ends(road: Stretch) -> void:
	for k in range(road.first + 1, road.last + 1):
		if _open[k] == 0:
			if closed_stretches.is_empty() or closed_stretches[-1].y != k - 1:
				closed_stretches.append(Vector2i(k - 1, k))
			closed_stretches[-1].y = k
		if _open[k] != _open[k - 1]:
			var opens := _open[k] == 1
			add_child(SnowGates.barrier_at(_world, k if opens else k - 1, -1.0 if opens else 1.0))


## The scenery is there under this place of the world and "around" metres away.
func is_open(p: Vector3, around := EDGE) -> bool:
	if all_open:
		return true
	for x: float in [-around, around]:
		for z: float in [-around, around]:
			if not _world.scenery.covers(p + Vector3(x, 0.0, z)):
				return false
	return true


func point_open(i: int) -> bool:
	return all_open or _open[clampi(i, 0, _open.size() - 1)] == 1


## The point of the first barrier met from an open one, going towards the last kilometre (1) or the first (-1) of the same road; -1 if there is none.
func next_barrier(i: int, direction: int) -> int:
	var road := _world.stretch_at(i)
	var nearest := -1
	for closed in closed_stretches:
		var barrier := closed.x if direction > 0 else closed.y
		if not road.holds(barrier) or (barrier - i) * direction < 0:
			continue
		if nearest < 0 or absi(barrier - i) < absi(nearest - i):
			nearest = barrier
	return nearest


## The whole route is open between these two places (km), in either order. The route of an older scenery may be shorter.
func stretch_open(a: float, b: float) -> bool:
	var steps := float(_world.route.step) / 1000.0
	if maxf(a, b) > (_world.points.size() - 1) * steps:
		return false
	if all_open:
		return true
	for i in range(clampi(floori(minf(a, b) / steps), 0, _open.size() - 1), clampi(ceili(maxf(a, b) / steps), 1, _open.size())):
		if _open[i] == 0:
			return false
	return true


## The open point of the same road nearest to this one, at least SETBACK away from the barrier, and the direction that
## leads away from it (0 when the point was already open).
func nearest_open(i: int) -> Vector2i:
	var road := _world.stretch_at(i)
	i = clampi(i, road.first + 1, road.last - 2)
	if point_open(i):
		return Vector2i(i, 0)
	var inside := roundi(SETBACK / float(_world.route.step))
	for d in range(1, road.last - road.first):
		for direction: int in [-1, 1]:
			var k := i + d * direction
			if k > road.first and k < road.last - 1 and _open[k] == 1:
				return Vector2i(clampi(k + inside * direction, road.first + 1, road.last - 2), direction)
	return nearest_open(road.junction) if road.is_branch() else Vector2i(i, 0)
