class_name LiftPylons
## The pylons of the ski lifts: a shaft of steel, taller or shorter, and a head with two trains of wheels.

const BURIED := 3.0  ## the foot of the shafts (m)
const STEEPEST := 0.7  ## of the heads (rad)


## Thickness of a shaft (m).
static func thickness(kind: String, height: float) -> float:
	match kind:
		LiftCarriers.CABLE_CAR:
			return 1.2 + height * 0.03
		LiftCarriers.DRAG_LIFT:
			return 0.32
		_:
			return 0.62 + height * 0.016


## One metre thick and one metre tall: each pylon stretches it.
static func shaft(material: Material, painted: bool) -> ArrayMesh:
	var shapes := PaintedShapes.new()
	_finish(shapes, painted).tube(Vector3.ZERO, Vector3.UP, 0.5, 0.36, 10)
	shapes.box(Vector3(0, 0.5, -0.56), Vector3(0.42, 1.0, 0.08))  # ladder
	return shapes.mesh(material)


## In the colour of the lift, or galvanised.
static func _finish(shapes: PaintedShapes, painted: bool) -> PaintedShapes:
	return shapes.painted(1.0, 0.5) if painted else shapes.steel()


## The cable runs through the origin of the head, shifted by half the gauge on each side.
static func head(kind: String, gauge: float, material: Material, painted: bool) -> ArrayMesh:
	var shapes := PaintedShapes.new()
	shapes.steel()
	if kind == LiftCarriers.DRAG_LIFT:
		shapes.box(Vector3(0, -0.45, 0), Vector3(gauge, 0.16, 0.16))
		for side: float in [-1.0, 1.0]:
			_wheels(shapes, side * gauge / 2, 2, 0.34)
		return shapes.mesh(material)
	var large := 1.6 if kind == LiftCarriers.CABLE_CAR else 1.0
	_finish(shapes, painted).box(Vector3(0, -0.72 * large, 0), Vector3(gauge - 0.2, 0.42, 0.42) * Vector3(1, large, large))
	for side: float in [-1.0, 1.0]:
		var x := side * gauge / 2
		_wheels(shapes, x, 6 if large == 1.0 else 8, 0.42)
		# gantry to lift the cable, footbridge and its rail
		_finish(shapes, painted)
		var inside := x - side * 0.75
		shapes.rod([Vector3(inside, -0.6, 0), Vector3(inside, 1.15 * large, 0), Vector3(x + side * 0.35, 1.15 * large, 0)], 0.09, 4)
		shapes.box(Vector3(inside, -0.45, 0), Vector3(0.5, 0.05, 3.4 * large))
		shapes.rod([Vector3(inside - side * 0.25, 0.45, -1.7 * large), Vector3(inside - side * 0.25, 0.45, 1.7 * large)], 0.025, 4)
		for z: float in [-1.7, 1.7]:
			shapes.rod([Vector3(inside - side * 0.25, -0.45, z * large), Vector3(inside - side * 0.25, 0.45, z * large)], 0.025, 4)
	return shapes.mesh(material)


## A row of wheels under the cable.
static func _wheels(shapes: PaintedShapes, x: float, count: int, step: float) -> void:
	shapes.steel().box(Vector3(x, -0.34, 0), Vector3(0.1, 0.16, count * step))
	shapes.use(PaintedShapes.RUBBER, 0.0, 0.8)
	for k in count:
		var centre := Vector3(x, -0.2, (k - (count - 1) / 2.0) * step)
		shapes.tube(centre - Vector3(0.05, 0, 0), centre + Vector3(0.05, 0, 0), 0.18, 0.18, 8)
		shapes.box(centre, Vector3(0.09, 0.24, 0.24))


static func shaft_place(pylon: Array, kind: String) -> Transform3D:
	var height: float = pylon[3]
	var wide := thickness(kind, height)
	var top := height - (0.45 if kind == LiftCarriers.DRAG_LIFT else 0.7) + BURIED
	return Transform3D(Basis(Vector3.UP, pylon[4]).scaled_local(Vector3(wide, top, wide)), Vector3(pylon[0], pylon[1] - BURIED, pylon[2]))


static func head_place(pylon: Array) -> Transform3D:
	var tilt := Basis(Vector3.RIGHT, -clampf(pylon[5], -STEEPEST, STEEPEST))
	return Transform3D(Basis(Vector3.UP, pylon[4]) * tilt, Vector3(pylon[0], pylon[1] + float(pylon[3]), pylon[2]))
