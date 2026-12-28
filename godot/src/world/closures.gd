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
	var least := roundi(SHORT / float(_world.route.step))
	var i := 0
	while i < _open.size():
		var j := i
		while j < _open.size() and _open[j] == _open[i]:
			j += 1
		if _open[i] == 1 and j - i < least:
			for k in range(i, j):
				_open[k] = 0
		i = j
	for k in range(1, _open.size()):
		if _open[k] == 0:
			if closed_stretches.is_empty() or closed_stretches[-1].y != k - 1:
				closed_stretches.append(Vector2i(k - 1, k))
			closed_stretches[-1].y = k
		if _open[k] != _open[k - 1]:
			_block(k if _open[k] == 1 else k - 1, -1.0 if _open[k] == 1 else 1.0)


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


## The open point of the centre line nearest to this one, at least SETBACK away from the barrier, and the direction that
## leads away from it (0 when the point was already open).
func nearest_open(i: int) -> Vector2i:
	i = clampi(i, 1, _open.size() - 3)
	if point_open(i):
		return Vector2i(i, 0)
	var inside := roundi(SETBACK / float(_world.route.step))
	for d in range(1, _open.size()):
		for direction: int in [-1, 1]:
			var k := i + d * direction
			if k > 0 and k < _open.size() - 2 and _open[k] == 1:
				return Vector2i(clampi(k + inside * direction, 1, _open.size() - 3), direction)
	return Vector2i(i, 0)


## A barrier across the road and the French "road closed" sign, on the last open point.
func _block(i: int, direction: float) -> void:
	i = clampi(i, 1, _world.points.size() - 2)
	var forward := ((_world.points[i + 1] - _world.points[i - 1]) * Vector3(1, 0, 1)).normalized() * direction
	var g := StaticBody3D.new()
	g.collision_layer = Car.GROUND_LAYER
	g.transform = Transform3D(Basis.looking_at(forward, Vector3.UP), _world.points[i])
	var width := float(_world.route.width[i]) + 2.0
	var stripes := StandardMaterial3D.new()
	stripes.albedo_texture = _stripes()
	stripes.uv1_triplanar = true
	stripes.uv1_scale = Vector3(1.0, 5.0, 1.0)
	stripes.roughness = 0.5
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.5, 0.51, 0.53)
	steel.roughness = 0.45
	for y: float in [0.55, 0.95]:
		_box(g, Vector3(width, 0.2, 0.05), Vector3(0, y, 0), stripes)
	for k in ceili(width / 2.0) + 1:
		_box(g, Vector3(0.06, 1.1, 0.06), Vector3(lerpf(-width, width, float(k) / ceilf(width / 2.0)) * 0.49, 0.5, -0.06), steel)
	var yellow := StandardMaterial3D.new()
	yellow.albedo_color = Color(0.95, 0.62, 0.02)
	yellow.roughness = 0.5
	_box(g, Vector3(2.4, 0.9, 0.04), Vector3(0, 1.62, 0), yellow)
	var text := Label3D.new()
	text.text = "ROUTE\nBARRÉE"
	text.font = Look.bold(800)
	text.font_size = 96
	text.line_spacing = -22.0
	text.outline_size = 0
	text.pixel_size = 0.0036
	text.modulate = Color(0.03, 0.03, 0.03)
	text.position = Vector3(0, 1.62, 0.03)
	g.add_child(text)
	var c := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(width, 2.0, 0.5)
	c.shape = b
	c.position.y = 0.8
	g.add_child(c)
	add_child(g)


func _box(g: Node3D, size: Vector3, p: Vector3, m: Material) -> void:
	var x := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	x.mesh = b
	x.material_override = m
	x.position = p
	g.add_child(x)


## Red and white, half a metre each.
func _stripes() -> Texture2D:
	var i := Image.create(16, 1, false, Image.FORMAT_RGB8)
	for x in 16:
		i.set_pixel(x, 0, Color(0.72, 0.03, 0.03) if x < 8 else Color(0.9, 0.9, 0.88))
	return ImageTexture.create_from_image(i)
