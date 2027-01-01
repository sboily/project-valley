class_name ChaletTerrace
extends Node3D
## What stands on the terrace of the chalet, in front of the view: a table, two deckchairs, a wooden bath, flowers in summer.
## Same axes as chalet_house.gd.

const WOOD := Color(0.30, 0.165, 0.075)
const CLOTH := Color(0.55, 0.50, 0.40)
const RED := Color(0.42, 0.03, 0.025)
const LEAF := Color(0.035, 0.10, 0.03)
const BATH := Vector3(4.85, 0, 2.5)
const TABLE := Vector3(0.9, 0, 2.55)

var _flowers: MeshInstance3D


func build() -> void:
	var shapes := PaintedShapes.new()
	_add_table(shapes)
	for k in 2:
		_add_deckchair(shapes, Transform3D(Basis(Vector3.UP, 0.12 - 0.3 * k), Vector3(-4.6 + 1.5 * k, 0, 2.5)))
	_add_bath(shapes)
	for middle in _boxes():
		shapes.use(WOOD * 0.6, 0.0, 0.7).box(middle, Vector3(1.5, 0.2, 0.22))
	_show(shapes)
	var flowers := PaintedShapes.new()
	_add_flowers(flowers)
	_flowers = _show(flowers)


## No flowers in winter.
func dress(winter: bool) -> void:
	_flowers.visible = not winter


func _show(shapes: PaintedShapes) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = shapes.mesh(ChaletRooms.paint())
	node.visibility_range_end = ChaletSite.SMALL
	add_child(node)
	return node


## Flower boxes, hung outside the railing.
static func _boxes() -> Array[Vector3]:
	var found: Array[Vector3] = []
	for x: float in [-5.3, -1.9, 1.9, 5.3]:
		found.append(Vector3(x, ChaletHouse.RAIL - 0.16, ChaletHouse.DECK.y + 0.1))
	return found


static func _add_table(shapes: PaintedShapes) -> void:
	shapes.use(WOOD, 0.0, 0.6)
	for k in 5:
		shapes.box(TABLE + Vector3(0, 0.74, -0.34 + k * 0.17), Vector3(2.0, 0.045, 0.155))
	for x: float in [-0.75, 0.75]:
		for z: float in [-0.28, 0.28]:
			shapes.box(TABLE + Vector3(x, 0.36, z), Vector3(0.09, 0.72, 0.09))
	for side: float in [-0.78, 0.78]:
		shapes.box(TABLE + Vector3(0, 0.43, side), Vector3(1.9, 0.05, 0.3))
		for x: float in [-0.7, 0.7]:
			shapes.box(TABLE + Vector3(x, 0.2, side), Vector3(0.07, 0.42, 0.26))
	# breakfast is over: a jug and four glasses
	shapes.use(Color(0.20, 0.21, 0.20), 0.0, 0.15).tube(TABLE + Vector3(0.1, 0.76, 0.05), TABLE + Vector3(0.1, 1.0, 0.05), 0.07, 0.05, 10)
	for k in 4:
		var foot := TABLE + Vector3(-0.55 + 0.38 * k, 0.76, 0.2 if k % 2 else -0.2)
		shapes.tube(foot, foot + Vector3(0, 0.11, 0), 0.03, 0.035, 8)


## Facing the valley.
static func _add_deckchair(shapes: PaintedShapes, place: Transform3D) -> void:
	var at := func(x: float, y: float, z: float) -> Vector3: return place * Vector3(x, y, z)
	shapes.use(WOOD, 0.0, 0.6)
	for side: float in [-0.31, 0.31]:
		shapes.tube(at.call(side, 0.04, 0.55), at.call(side, 0.98, -0.5), 0.022, 0.022, 5)
		shapes.tube(at.call(side, 0.04, -0.45), at.call(side, 0.46, 0.55), 0.022, 0.022, 5)
	for bar: Array in [[0.98, -0.5], [0.46, 0.55], [0.04, 0.55], [0.04, -0.45]]:
		shapes.tube(at.call(-0.31, bar[0], bar[1]), at.call(0.31, bar[0], bar[1]), 0.022, 0.022, 5)
	# the cloth hangs between the top bars
	var before := Vector2(0.98, -0.5)
	for k in range(1, 7):
		var share := k / 6.0
		var now := Vector2(lerpf(0.98, 0.46, share) - 0.42 * sin(PI * minf(share * 1.05, 1.0)), lerpf(-0.5, 0.55, share))
		shapes.use(CLOTH if k % 2 else RED, 0.0, 0.9)
		var sheet: PackedVector3Array = [
			at.call(-0.28, now.x, now.y), at.call(0.28, now.x, now.y), at.call(0.28, before.x, before.y), at.call(-0.28, before.x, before.y)]
		shapes.polygon(sheet)
		sheet.reverse()
		shapes.polygon(sheet)
		before = now


static func _add_bath(shapes: PaintedShapes) -> void:
	const STAVES := 28
	for k in STAVES:
		var turn := TAU * k / STAVES
		var out := Vector3(sin(turn), 0, cos(turn))
		var stave := BATH + out * 0.98 + Vector3(0, 0.46, 0)
		shapes.use(WOOD * (0.8 + 0.4 * fposmod(k * 0.618, 1.0)), 0.0, 0.7).box(stave, Vector3(0.215, 0.92, 0.07), Basis(Vector3.UP, turn))
	shapes.use(PaintedShapes.DARK, 0.6, 0.4)
	for height: float in [0.18, 0.72]:
		for k in STAVES:
			var turn := TAU * (k + 0.5) / STAVES
			shapes.box(BATH + Vector3(sin(turn), 0, cos(turn)) * 1.02 + Vector3(0, height, 0), Vector3(0.235, 0.04, 0.012), Basis(Vector3.UP, turn))
	var water := PackedVector3Array()
	for k in STAVES:
		var turn := TAU * k / STAVES
		water.append(BATH + Vector3(sin(turn) * 0.95, 0.8, cos(turn) * 0.95))
	shapes.use(Color(0.03, 0.065, 0.065), 0.0, 0.03).polygon(water)
	shapes.use(WOOD, 0.0, 0.7).box(BATH + Vector3(-1.25, 0.2, 0), Vector3(0.4, 0.4, 0.8))


static func _add_flowers(shapes: PaintedShapes) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 7
	for middle in _boxes():
		for k in 60:
			var place := middle + Vector3(random.randf_range(-0.7, 0.7), random.randf_range(0.08, 0.26), random.randf_range(-0.1, 0.17))
			shapes.use(LEAF * random.randf_range(0.7, 1.5), 0.0, 0.8).egg(place, Vector3(0.12, 0.05, 0.1), 5, 3)
			if k % 2:
				shapes.use([RED, Color(0.50, 0.045, 0.10), Color(0.60, 0.57, 0.52)][k % 3], 0.0, 0.8).egg(place + Vector3(0, 0.05, 0.02), Vector3(0.065, 0.05, 0.065), 5, 3)
