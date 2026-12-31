extends RefCounted
## Passenger building on Avenue du Général de Gaulle. The long axis follows the platforms.
## Positive z faces the square, with the original facade behind the modern glazed entrance.

const Railway := preload("res://src/world/briancon/railway.gd")
const OCHRE := Color("e6c6a1")
const PALE := Color("f6ead3")
const PLINTH := Color("ada699")
const SLATE := Color("525762")
const SHUTTERS := Color("502d32")
const STEEL := Color("555f67")
const IRON := Color("273039")
const INK_BLUE := Color("172b35")
const RUST := Color("855946")
const LIGHT := Color("f3d9a1")
const NAME := "GARE DE BRIANÇON"
const LAMPS := [-32, -14, 14, 32]
const LETTERS := [NAME, "BRIANÇON", "QUAI  A", "QUAI  B", "TAXIS", "DÉPOSE MINUTE"]
var _b: StreetBlocks


func draw(blocks: StreetBlocks, district: Node3D, time: DayCycle) -> void:
	_b = blocks
	var front := blocks.frame
	_wing(21.0, 11.6, 5)
	for side in [-1, 1]:
		_b.frame = front.translated_local(Vector3(side * 20.25, 0, -0.85))
		_wing(19.5, 8.25, 5)
		_b.frame = front.translated_local(Vector3(side * 36.0, 0, 0.1))
		_wing(12.0, 8.8, 3)
	_b.frame = front
	_clock()
	var hands := Hands.new()
	hands.transform = front.translated_local(Vector3(0, 13.17, 0.65))
	hands.time = time
	district.add_child(hands)
	_lobby()
	_square()
	_transit()
	_b.frame = front.translated_local(Vector3(0, Railway.PLATFORM_HEIGHT, 0))
	_platforms()
	_train(Railway.TRACKS[0])


func _wing(width: float, height: float, bays: int) -> void:
	_b.box(0, height / 2 - 0.55, -7, width, height + 1.1, 14, OCHRE, "stone")
	_b.solid(Vector3(0, height / 2 - 0.55, -7), Vector3(width, height + 1.1, 14))
	_b.box(0, 0.0, -7, width + 0.1, 1.85, 14.24, PLINTH, "stone")
	_b.box(0, height, -7, width + 0.5, 0.28, 14.7, PALE, "stone")
	_b.box(0, height + 0.22, -7, width + 0.65, 0.19, 14.85, SHUTTERS)
	_b.box(0, 4.12, -7, width + 0.32, 0.32, 14.34, PALE, "stone")
	for side: int in [-1, 1]:
		_b.box(0, height + 1.59, -7 + side * 3.68, width + 0.74, 0.25, 7.91, SLATE, "trim", side * 0.34)
		_b.box(side * (width / 2 - 0.32), height / 2, 0, 0.65, height, 0.25, PALE, "stone")
		for n in 12:
			_b.box(side * width / 2, height + 0.33 + n * 0.21, -7, 0.12, 0.225, 14.1 - n * 1.16, OCHRE, "stone")
	for i in ceili(width / 0.55):
		_b.box(0 - width / 2 + 0.25 + i * 0.55, height - 0.29, 0.1, 0.19, 0.4, 0.37, PALE)
	for i in bays:
		var u := width * ((i + 0.5) / bays - 0.5)
		_bay(u, 1.96, 3.36, false)
		_bay(u, 6.01, 2.45, true)
		if height > 10:
			_bay(u, 9.37, 2.38, true)
		if i == 1 or (i == bays - 2 and bays > 3):
			_b.box(u, height + 1.06, -1.6, 1.28, 1.54, 2.0, PALE, "stone")
			_b.box(u, height + 1.11, -0.58, 0.84, 1.24, 0.06, IRON)
			_b.box(u, height + 1.9, -1.6, 1.53, 0.18, 2.5, SLATE)
		_b.box(u, 1.93, -14.1, 1.64, 3.55, 0.2, IRON)
		_b.box(u, 5.94, -14.1, 1.44, 2.45, 0.2, SHUTTERS)
		_b.box(u, 5.94, -14.21, 1.19, 2.25, 0.05, LIGHT, "pane")
	if height > 10:
		_b.box(0, 7.79, 0, width + 0.28, 0.34, 0.43, PALE, "stone")
		_b.box(0, 11.28, 0.29, 4.6, 0.66, 0.19, OCHRE)
		_b.sign("BRIANÇON", 0, 11.28, 0.4, 4.0, 0.44, true)


func _bay(x: float, y: float, height: float, shutters: bool) -> void:
	_b.box(x, y, 0.085, 1.76, height + 0.32, 0.22, PALE, "stone")
	_b.box(x, y, 0.213, 1.4, height, 0.065, SHUTTERS)
	_b.box(x, y, 0.254, 1.22, height - 0.18, 0.03, LIGHT, "pane")
	_b.box(x, y, 0.28, 0.058, height, 0.06, SHUTTERS)
	for side in [-1, 1]:
		_b.box(x, y + side * height / 6, 0.28, 1.31, 0.054, 0.07, SHUTTERS)
		if shutters:
			_b.box(x + side * 1.03, y, 0.225, 0.61, height, 0.12, SHUTTERS)
			for hinge in [-1, 1]:
				_b.box(x + side * 1.03, y + hinge * 0.76, 0.294, 0.56, 0.06, 0.03, IRON)
	_b.box(x, y - height / 2 - 0.1, 0.15, 1.9, 0.14, 0.48, PALE, "stone")


func _clock() -> void:
	_b.box(0, 13.01, -0.55, 2.75, 2.94, 1.71, OCHRE, "stone")
	for side in [-1, 1]:
		_b.box(side * 1.36, 12.93, 0.19, 0.26, 3.06, 0.6, PALE, "stone")
		_b.box(side * 1.64, 12.05, 0.08, 0.5, 0.83, 0.75, PALE, "coping")
		_b.place("trim", Transform3D(Basis(Vector3.BACK, -side * 0.42).scaled_local(Vector3(1.95, 0.24, 2.35)), Vector3(side * 0.84, 14.65, -0.45)), PALE.srgb_to_linear())
	var dial := _b.frame
	for ring in [[2.3, 0.39, PALE], [1.96, 0.48, IRON], [1.82, 0.53, Color("ebe8dc")]]:
		_b.place("disc", Transform3D(Basis(Vector3.RIGHT, PI / 2).scaled_local(Vector3(ring[0], 0.115, ring[0])), Vector3(0, 13.17, ring[1])), ring[2].srgb_to_linear())
	for n in 12:
		_b.frame = dial * Transform3D(Basis(Vector3.BACK, n * PI / 6), Vector3(0, 13.17, 0.61))
		_b.box(0, 0.73, 0, 0.051, 0.19, 0.04, IRON)
	_b.frame = dial


func _lobby() -> void:
	_b.box(0, -0.18, 3.22, 23.8, 0.68, 6.5, PLINTH, "slab")
	_b.box(0, 4.15, 2.85, 23.98, 0.33, 6.81, STEEL)
	_b.box(0, 4.27, 6.26, 23.98, 0.12, 0.15, PALE)
	_b.sign(NAME, 0, 4.88, 6.21, 18.1, 1.02)
	for x in [-8, 0, 8]:
		_b.box(x, 3.94, 6.08, 1.18, 0.1, 0.24, LIGHT)
	_b.box(0, 4.44, 6.09, 18.15, 0.09, 0.09, STEEL)
	for n in range(-7, 8):
		var x := n * 1.54
		_b.box(x, 2.06, 5.63, 1.52, 3.92, 0.1, Color("8baab4"), "lobby")
		_b.box(x, 2.89, 5.7, 1.56, 0.087, 0.14, STEEL)
		_b.box(x, 1.04, 5.7, 1.54, 0.06, 0.035, PALE)
		_b.box(x - 0.77, 2.06, 5.67, 0.079, 4.04, 0.18, STEEL)
		if abs(n) <= 1:
			_b.box(x, 1.47, 5.75, 0.092, 2.76, 0.1, STEEL)
			_b.box(x, 1.31, 5.86, 0.42, 0.042, 0.082, PALE)
	for side in [-1, 1]:
		_b.box(side * 11.53, 2.06, 2.41, 0.12, 4.09, 6.69, STEEL)
		for n in 4:
			_b.box(side * 11.61, 2.06, n * 1.53 + 0.24, 0.059, 3.8, 1.42, LIGHT, "pane")
	_b.solid(Vector3(0, 2.04, 2.7), Vector3(23.1, 4.2, 5.8))


func _square() -> void:
	for side in [-1, 1]:
		for i in 5:
			_b.bollard(side * (3.3 + i * 1.64), 8.39)
		_b.post(side * 12.9, 1.39, 6.25, 0.081, 3.31, STEEL)
		_b.box(side * 12.9, 2.59, 6.25, 2.11, 0.55, 0.08, Color("254671"))
		_b.sign("TAXIS" if side == 1 else "DÉPOSE MINUTE", side * 12.9, 2.59, 6.31, 1.91, 0.29)
		var ground := 0.44 if side < 0 else 0.18
		for x in [15.3, 21.7]:
			_b.box(side * x, ground + 0.48, 2.6, 3.22, 0.13, 0.6, RUST)
			_b.box(side * x, ground + 0.77, 2.3, 3.22, 0.38, 0.09, RUST)
			for end in [-1, 1]:
				_b.box(side * x + end * 1.26, ground + 0.15, 2.6, 0.13, 0.77, 0.56, STEEL)


func _platforms() -> void:
	# All four platform tracks continue into the points at each end of the station.
	for i in Railway.PLATFORMS.size():
		var across: float = Railway.PLATFORMS[i]
		_b.box(-19, -0.13, across, 135, 0.97, 6.5, PLINTH, "slab")
		_b.box(-19, 0.38, across - 2.83, 135, 0.045, 0.26, PALE)
		_b.box(-3, 4.47, across, 73, 0.25, 6.7, SLATE)
		for n in range(-5, 5):
			_b.post(n * 7.5, 2.22, across, 0.21, 4.41, STEEL)
			_b.box(n * 7.5, 4.11, across, 0.2, 0.37, 6.32, STEEL)
		_b.box(0, 3.71, across - 2.67, 2.12, 0.56, 0.1, Color("25386c"))
		_b.sign("QUAI  A" if i == 0 else "QUAI  B", 0, 3.71, across - 2.6, 1.86, 0.33)
	var length := Railway.NORTH_END - Railway.SOUTH_END
	var middle := (Railway.SOUTH_END + Railway.NORTH_END) / 2
	for track in Railway.TRACKS:
		_b.box(middle, -0.37, track, length + 1, 0.46, 4.8, Color("6c645d"), "stone")
		for n in 155:
			_b.box(Railway.SOUTH_END + (n + 0.5) * length / 155, -0.098, track, 0.22, 0.14, 2.7, PLINTH)
		for side in [-1, 1]:
			_b.box(middle, 0.03, track + side * Railway.RAIL_OFFSET, length + 0.08, 0.17, 0.07, STEEL)


func _transit() -> void:
	var forecourt := _b.frame
	for x in [-23, 24]:
		_b.frame = forecourt.translated_local(Vector3(x, 0, 5.1))
		_b.box(0, 0.48, 0, 3.28, 0.91, 1.91, Color("918574"), "coping")
		_b.box(0, 0.92, 0, 3.07, 0.06, 1.7, Color("584239"))
		_b.place("tree", Transform3D(Basis.IDENTITY.scaled(Vector3(4.2, 6.7, 4.2)), Vector3(0, 0.59, 0)), Color(0.72, 0.77, 0.58, 0.69))
		for j in 6:
			_b.place("bush", Transform3D(Basis.IDENTITY.scaled(Vector3(0.92, 0.78, 0.84)), Vector3(-1.12 + j * 0.46, 0.88, 0.17 * cos(j))), Color(0.66, 0.7, 0.48, 0.22))
	for x in LAMPS:
		_b.frame = forecourt.translated_local(Vector3(x, 0, 8))
		_b.post(0, 2.92, 0, 0.12, 6.03, IRON)
		_b.post(0, 0.64, 0, 0.19, 1.27, STEEL)
		_b.box(0, 5.93, 0.6, 0.126, 0.105, 1.27, IRON)
		_b.box(0, 5.87, 1.32, 0.45, 0.17, 0.96, STEEL, "coping")
		_b.box(0, 5.77, 1.32, 0.38, 0.05, 0.87, LIGHT)
	_b.frame = forecourt
	_b.place("coach", Transform3D(Basis(Vector3.UP, PI / 2), Vector3(-23.5, 0.44, 8.07)), Color(0.78, 0.83, 0.88))
	_b.solid(Vector3(-23.5, 1.94, 8.07), Vector3(11.45, 3.02, 2.45))
	for x in [20, 26]:
		_b.place("taxi", Transform3D(Basis(Vector3.UP, PI / 2), Vector3(x, 0.19, 8.72)), Color(0.14, 0.16, 0.18) if x == 20 else Color(0.85, 0.83, 0.81))
		_b.solid(Vector3(x, 0.81, 8.72), Vector3(4.46, 1.34, 1.78))
		_b.box(x, 1.72, 8.72, 0.26, 0.136, 0.52, PALE, "coping")


func _train(track: float) -> void:
	var platform := _b.frame
	for car in 4:
		_b.frame = platform.translated_local(Vector3(24.2 - car * 24.7, 0, track))
		_b.box(0, 2.39, 0, 24.13, 2.87, 2.78, Color("b8bcc0"), "coping")
		_b.box(0, 3.87, 0, 23.88, 0.23, 2.73, STEEL, "coping")
		_b.box(0, 0.9, 0, 23.43, 0.59, 2.36, IRON)
		_b.box(0, 1.26, 0, 24.06, 0.37, 2.81, Color("284964"))
		_b.box(0, 1.52, 0, 24.05, 0.11, 2.83, Color("c85541"))
		for j in [-1, 1]:
			_b.box(j * 7.6, 4.05, 0, 3.21, 0.26, 1.93, PLINTH)
			_b.box(j * 8.7, 0.46, 0, 3.51, 0.61, 2.03, IRON)
			_b.box(j * 10.36, 2.27, 0, 1.63, 2.53, 2.83, Color("a13d33"))
			_b.box(j * 10.36, 2.69, 0, 1.08, 0.87, 2.85, INK_BLUE)
		for j in range(-5, 6):
			_b.box(j * 1.71, 2.69, 0, 1.52, 1.06, 2.82, INK_BLUE, "coping")
		if car == 0:
			_b.box(11.96, 2.72, 0, 0.37, 1.26, 2.49, INK_BLUE, "coping")
			_b.box(12.1, 1.18, 0, 0.51, 0.41, 2.47, IRON)
			for j in [-1, 1]:
				_b.box(12.09, 1.69, j * 0.91, 0.19, 0.24, 0.41, LIGHT)
		_b.solid(Vector3(0, 2.32, 0), Vector3(24, 3.1, 2.78))
	_b.frame = platform


class Hands extends Node3D:
	var time: DayCycle
	var minute := -1

	func _ready() -> void:
		var paint := StandardMaterial3D.new()
		paint.albedo_color = IRON
		for length: float in [0.55, 0.77]:
			var hand := MeshInstance3D.new()
			var shape := BoxMesh.new()
			shape.size = Vector3(0.074, length, 0.041)
			shape.material = paint
			hand.mesh = shape
			hand.visibility_range_end = 200
			add_child(hand)

	func _process(_delta: float) -> void:
		var now := floori(time.hour * 60)
		if now == minute:
			return
		minute = now
		for i in 2:
			var hand: MeshInstance3D = get_child(i)
			hand.rotation.z = -TAU * minute / (720.0 if i == 0 else 60.0)
			hand.position = hand.basis.y * (0.22 if i == 0 else 0.34) + Vector3.BACK * (0.045 * i)
