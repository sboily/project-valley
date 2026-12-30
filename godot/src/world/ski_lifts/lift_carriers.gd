class_name LiftCarriers
## What hangs from the cables of the ski lifts: cabins, chairs and drag bars. The cable is at the origin, the way ahead
## towards +z, and the outside of the loop towards -x.

const GONDOLA := "gondola"
const CABLE_CAR := "cable_car"
const CHAIRLIFT := "chairlift"
const DRAG_LIFT := "drag_lift"
const OUT := -0.42  ## the arm goes around the wheels of the pylons (m)
const SEAT := 0.5  ## room for one person (m)


static func mesh(kind: String, seats: int, material: Material) -> ArrayMesh:
	var shapes := PaintedShapes.new()
	match kind:
		GONDOLA:
			_arm(shapes, -1.75)
			_cabin(shapes, -1.75, Vector3(1.5 + 0.04 * seats, 2.15, 1.25 + 0.09 * seats))
		CABLE_CAR:
			_car(shapes)
		CHAIRLIFT:
			_chair(shapes, seats)
		_:
			_bar(shapes)
	return shapes.mesh(material)


## The skiers of one chair, all its seats taken; the shader hides some of them.
static func riders(seats: int, material: Material) -> ArrayMesh:
	var shapes := PaintedShapes.new()
	seats = maxi(seats, 2)
	for seat in seats:
		_rider(shapes.limb(seat + 1), Vector3((seat - (seats - 1) / 2.0) * SEAT, -3.4, 0.0))
	return shapes.mesh(material)


## at: where they sit.
static func _rider(shapes: PaintedShapes, at: Vector3) -> void:
	shapes.painted(Skiers.JACKET, 0.8)
	shapes.tube(at + Vector3(0, 0.05, 0.05), at + Vector3(0, 0.55, 0.0), 0.17, 0.2, 5)
	shapes.egg(at + Vector3(0, 0.55, 0.0), Vector3(0.42, 0.2, 0.28), 5, 3)
	for side: float in [-1.0, 1.0]:
		var knee := at + Vector3(side * 0.1, 0.1, 0.5)
		var foot := knee + Vector3(0, -0.42, 0.06)
		var shoulder := at + Vector3(side * 0.2, 0.52, 0.02)
		shapes.painted(Skiers.JACKET, 0.8).rod([shoulder, at + Vector3(side * 0.2, 0.24, 0.22), at + Vector3(side * 0.1, 0.22, 0.44)], 0.06, 3)
		shapes.painted(Skiers.TROUSERS, 0.8).rod([at + Vector3(side * 0.09, 0.09, 0.05), knee, foot], 0.085, 4)
		shapes.use(PaintedShapes.DARK).box(foot + Vector3(0, -0.06, 0.05), Vector3(0.12, 0.2, 0.28))
		shapes.painted(Skiers.HELMET, 0.3).box(foot + Vector3(0, -0.18, 0.12), Vector3(0.085, 0.03, 1.55), Basis(Vector3.RIGHT, 0.12))
	shapes.use(Color(0.42, 0.24, 0.17), 0.0, 0.6).egg(at + Vector3(0, 0.78, 0.04), Vector3(0.17, 0.23, 0.19), 5, 3)
	shapes.painted(Skiers.HELMET, 0.25).egg(at + Vector3(0, 0.84, 0.01), Vector3(0.25, 0.22, 0.28), 6, 4)


static func _arm(shapes: PaintedShapes, bottom: float) -> void:
	shapes.steel().box(Vector3(-0.08, 0.02, 0), Vector3(0.3, 0.22, 0.5))
	shapes.rod([Vector3(-0.1, 0, 0), Vector3(OUT, -0.25, 0), Vector3(OUT, bottom + 0.55, 0), Vector3(0, bottom, 0)], 0.055)


## Shell with a band of windows all around; top: of the roof.
static func _cabin(shapes: PaintedShapes, top: float, size: Vector3) -> void:
	var cut := 0.28
	var floor_level := top - size.y
	var rings: Array[PackedVector3Array] = []
	for level: Array in [[0.0, 0.86], [0.12, 0.97], [0.36, 1.0], [0.88, 0.94], [0.96, 0.86], [1.0, 0.66]]:
		rings.append(PaintedShapes.rounded(size.x * level[1], size.z * level[1], floor_level + size.y * level[0], cut * level[1]))
	shapes.use(PaintedShapes.DARK).skin(rings[0], rings[1])
	shapes.painted().skin(rings[1], rings[2])
	shapes.glass().skin(rings[2], rings[3])
	shapes.painted().skin(rings[3], rings[4])
	shapes.skin(rings[4], rings[5])
	shapes.polygon(rings[5])
	rings[0].reverse()
	shapes.use(PaintedShapes.DARK).polygon(rings[0])
	# frames of the doors and of the windows, skis outside
	for side: float in [-1.0, 1.0]:
		for z: float in [-0.24, 0.0, 0.24]:
			var foot := Vector3(side * size.x * 0.5, floor_level + size.y * 0.36, z * size.z)
			shapes.use(PaintedShapes.DARK).rod([foot, Vector3(foot.x * 0.94, floor_level + size.y * 0.88, foot.z)], 0.03, 4)
	shapes.steel().box(Vector3(-size.x * 0.5 - 0.06, floor_level + size.y * 0.24, 0), Vector3(0.12, 0.24, size.z * 0.42))


static func _car(shapes: PaintedShapes) -> void:
	shapes.steel().box(Vector3(0, 0.12, 0), Vector3(0.34, 0.3, 3.4))
	for z: float in [-1.0, 1.0]:
		shapes.rod([Vector3(0, 0, z * 0.5), Vector3(0, -3.6, z * 1.5)], 0.09)
	shapes.rod([Vector3(0, -2.2, -1.15), Vector3(0, -2.2, 1.15)], 0.06)
	_cabin(shapes, -3.6, Vector3(2.7, 2.7, 4.8))


static func _chair(shapes: PaintedShapes, seats: int) -> void:
	var half := maxi(seats, 2) * SEAT / 2 + 0.06
	var frame := -2.05
	var seat := -3.45
	_arm(shapes, frame)
	for side: float in [-1.0, 1.0]:
		var top := Vector3(side * half * 0.72, frame, 0)
		shapes.rod([Vector3(0, frame, 0), top, Vector3(side * half, frame - 0.25, -0.05), Vector3(side * half, seat, -0.12)], 0.035)
		shapes.rod([Vector3(side * half, seat, -0.12), Vector3(side * half, seat, 0.42)], 0.03, 4)
	# seat and back, padded, then the guard rail, lifted above the heads
	var tilt := Basis(Vector3.RIGHT, -0.12)
	shapes.use(PaintedShapes.DARK, 0.0, 0.7).box(Vector3(0, seat, 0.16), Vector3(half * 2 - 0.08, 0.09, 0.5), tilt)
	shapes.painted().box(Vector3(0, seat + 0.36, -0.16), Vector3(half * 2 - 0.08, 0.56, 0.07), tilt)
	shapes.steel()
	shapes.rod([Vector3(-half, frame - 0.3, 0.02), Vector3(-half * 0.9, frame - 0.1, 0.62), Vector3(half * 0.9, frame - 0.1, 0.62),
		Vector3(half, frame - 0.3, 0.02)], 0.025, 4)


static func _bar(shapes: PaintedShapes) -> void:
	shapes.use(PaintedShapes.DARK).box(Vector3(-0.05, -0.12, 0), Vector3(0.14, 0.34, 0.2))
	shapes.steel().rod([Vector3(-0.05, -0.25, 0), Vector3(-0.05, -2.5, 0.0), Vector3(-0.05, -2.75, 0.14)], 0.02, 4)
	shapes.painted().tube(Vector3(-0.05, -2.78, 0.16), Vector3(-0.05, -2.83, 0.16), 0.16, 0.16, 8)
