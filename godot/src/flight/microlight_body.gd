class_name MicrolightBody
extends Node3D
## What the microlight looks like: a wing of cloth over a trike with two seats, and the propeller behind them. The origin is
## on the ground, between the rear wheels; +z is ahead, +x to the left. The wing hangs from one point and tilts a little
## before the trike follows.

const HANG_POINT := Vector3(0.0, 2.55, -0.05)
const NOSE := 1.6  ## of the wing, ahead of the hang point (m)
const TIP := Vector3(5.0, 0.12, -0.75)  ## front of the wing tip, from the hang point
const CHORDS := Vector2(2.75, 0.85)  ## of the wing, in the middle and at its tips (m)
const CAMBER := Vector2(0.27, 0.06)  ## thickness, in the same places (m)
const TWIST := 0.30  ## the trailing edge rises towards the tips (m)
const RIBS := 14  ## slices of each half of the wing
const BACK_OF_RIB: Array[float] = [0.0, 0.06, 0.2, 0.45, 0.75, 1.0]  ## points along a rib, from the leading edge
const PROPELLER := Vector3(0.0, 1.28, -1.42)
const BLADES := 0.88  ## (m)
const REVS := Vector2(5.0, 32.0)  ## of the propeller, at idle and at full throttle (1/s)
const GIVE := Vector2(0.14, 0.11)  ## how far the bar moves the wing: sideways, back and forth (rad)

## The trike, slice after slice from the tail to the nose: z, half its width, its bottom and its edge (m).
const POD: Array[Array] = [
	[-0.72, 0.20, 0.45, 0.78], [-0.45, 0.31, 0.36, 0.86], [0.0, 0.34, 0.32, 0.82], [0.5, 0.33, 0.33, 0.84], [0.95, 0.27, 0.38, 0.92],
	[1.3, 0.16, 0.46, 0.86], [1.55, 0.05, 0.56, 0.70]]

const CLOTH := Color(0.78, 0.79, 0.78)
const YELLOW := Color(0.90, 0.50, 0.03)
const BLUE := Color(0.02, 0.10, 0.30)
const BODY := Color(0.62, 0.63, 0.64)
const SUIT := Color(0.05, 0.09, 0.20)
const SKIN := Color(0.42, 0.24, 0.17)
const LIT := 2.0  ## as a metal: a lamp, see microlight.gdshader

var _wing := Node3D.new()
var _pilot := MeshInstance3D.new()
var _propeller := MeshInstance3D.new()
var _disc: ShaderMaterial
var _turned := 0.0
var _revs := 0.0


func _init() -> void:
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/microlight.gdshader")
	var trike := MeshInstance3D.new()
	trike.mesh = _draw_trike(material)
	_pilot.mesh = _draw_pilot(material)
	var arms := MeshInstance3D.new()
	arms.mesh = _draw_arms(material)
	_wing.position = HANG_POINT
	var cloth := MeshInstance3D.new()
	cloth.mesh = _draw_wing(material)
	_wing.add_child(cloth)
	_disc = ShaderMaterial.new()
	_disc.shader = preload("res://shaders/propeller.gdshader")
	var disc := QuadMesh.new()
	disc.size = Vector2.ONE * BLADES * 2.0
	disc.material = _disc
	_propeller.mesh = disc
	_propeller.position = PROPELLER
	_propeller.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for part: Node3D in [trike, _pilot, arms, _wing, _propeller]:
		add_child(part)


func show_pilot(yes: bool) -> void:
	_pilot.visible = yes


func pose(model: FlightModel, throttle: float, delta: float) -> void:
	var push := maxf(throttle, 0.0) if model.rolling else lerpf(0.55, 1.0, throttle) if throttle > 0.0 else lerpf(0.55, 0.15, -throttle)
	_revs = lerpf(_revs, lerpf(REVS.x, REVS.y, push), 1.0 - exp(-3.0 * delta))
	_turned = fposmod(_turned + _revs * TAU * delta, TAU)
	_disc.set_shader_parameter("turned", _turned)
	_disc.set_shader_parameter("blur", smoothstep(4.0, 12.0, _revs))
	var wanted := Vector3(-model.strain.y * GIVE.y, 0.0, model.strain.x * GIVE.x)
	_wing.rotation = _wing.rotation.lerp(wanted, 1.0 - exp(-6.0 * delta))


# ------------------------------------------------------------------ trike

static func _draw_trike(material: Material) -> ArrayMesh:
	var shapes := PaintedShapes.new()
	_draw_pod(shapes)
	# mast, front strut, keel and axle
	shapes.use(Color(0.55, 0.56, 0.57), 0.6, 0.4)
	shapes.rod([Vector3(0, 0.45, -0.75), Vector3(0, 1.5, -0.62), HANG_POINT], 0.035, 8)
	shapes.rod([Vector3(0, 0.80, 1.12), Vector3(0, 1.75, 0.72), HANG_POINT], 0.022, 6)
	shapes.rod([Vector3(0, 0.42, -0.95), Vector3(0, 0.38, 1.1)], 0.04, 6)
	for side: float in [-1.0, 1.0]:
		shapes.use(Color(0.55, 0.56, 0.57), 0.6, 0.4)
		shapes.rod([Vector3(0, 0.55, -0.35), Vector3(side * 0.85, 0.24, -0.35)], 0.032, 6)
		shapes.rod([Vector3(0, 1.0, -0.72), Vector3(side * 0.80, 0.26, -0.37)], 0.018, 5)
		_draw_wheel(shapes, Vector3(side * 0.95, 0.23, -0.35), 0.23)
		# lamps at the ends of the axle: red to the left, green to the right
		shapes.use(Color(0.9, 0.02, 0.02) if side > 0.0 else Color(0.02, 0.8, 0.12), LIT).egg(Vector3(side * 1.09, 0.42, -0.35), Vector3.ONE * 0.06)
	_draw_wheel(shapes, Vector3(0, 0.21, 1.25), 0.21)
	shapes.steel().rod([Vector3(0, 0.21, 1.25), Vector3(0, 0.55, 1.12)], 0.03, 6)
	_draw_engine(shapes)
	# empty seat at the back, instruments in front of the pilot
	shapes.use(PaintedShapes.DARK, 0.0, 0.8)
	shapes.box(Vector3(0, 0.78, -0.42), Vector3(0.44, 0.1, 0.36), Basis(Vector3.RIGHT, -0.1))
	shapes.box(Vector3(0, 1.05, -0.62), Vector3(0.42, 0.5, 0.09), Basis(Vector3.RIGHT, -0.15))
	var panel := Transform3D(Basis(Vector3.RIGHT, 0.6), Vector3(0, 0.98, 0.98))
	shapes.box(panel.origin, Vector3(0.44, 0.2, 0.05), panel.basis)
	for side: float in [-0.12, 0.0, 0.12]:
		shapes.use(Color(0.6, 0.6, 0.58), 0.3, 0.4).tube(panel * Vector3(side, 0, -0.02), panel * Vector3(side, 0, -0.035), 0.052, 0.05, 14)
		shapes.use(Color(0.04, 0.11, 0.09), LIT, 0.3).egg(panel * Vector3(side, 0, -0.03), Vector3(0.09, 0.09, 0.02))
		shapes.use(Color(0.9, 0.9, 0.85), LIT, 0.3).rod([panel * Vector3(side, 0, -0.042), panel * Vector3(side + 0.022, 0.022, -0.042)], 0.003, 3)
	return shapes.mesh(material)


## The hull, open above the seats.
static func _draw_pod(shapes: PaintedShapes) -> void:
	var rings: Array[PackedVector3Array] = []
	for slice in POD:
		var ring := PackedVector3Array()
		for k in 12:
			var angle := PI + PI * k / 11.0  # the lower half, from the right side to the left one
			var deep := pow(absf(sin(angle)), 0.7)
			ring.append(Vector3(cos(angle) * float(slice[1]), lerpf(slice[3], slice[2], deep), slice[0]))
		rings.append(ring)
	for k in rings.size() - 1:
		shapes.use(YELLOW if k == rings.size() - 3 else BODY, 0.0, 0.25)
		for i in 11:
			shapes.polygon([rings[k][i], rings[k][i + 1], rings[k + 1][i + 1], rings[k + 1][i]])
	shapes.use(BODY, 0.0, 0.25)
	for k in range(4, rings.size() - 1):  # the nose is closed above the feet
		shapes.polygon([rings[k][0], rings[k + 1][0], rings[k + 1][11], rings[k][11]])
	shapes.polygon(rings[0])
	shapes.use(PaintedShapes.DARK, 0.0, 0.8)
	shapes.box(Vector3(0, 0.45, 0.2), Vector3(0.5, 0.03, 1.5))
	# small windscreen
	shapes.use(Color(0.10, 0.13, 0.15), 0.0, 0.06)
	shapes.polygon([Vector3(-0.24, 0.9, 1.0), Vector3(0.24, 0.9, 1.0), Vector3(0.17, 1.16, 0.86), Vector3(-0.17, 1.16, 0.86)])


static func _draw_wheel(shapes: PaintedShapes, middle: Vector3, radius: float) -> void:
	var half := Vector3(0.065, 0, 0)
	shapes.use(PaintedShapes.RUBBER, 0.0, 0.85).tube(middle - half, middle + half, radius, radius, 18)
	for side: float in [-1.0, 1.0]:
		var face := PackedVector3Array()
		for k in 18:
			var angle := side * TAU * k / 18
			face.append(middle + half * side + Vector3(0, cos(angle), sin(angle)) * radius)
		shapes.use(PaintedShapes.RUBBER, 0.0, 0.85).polygon(face)
		shapes.use(Color(0.6, 0.6, 0.6), 0.5, 0.4).tube(middle, middle + half * side * 1.15, radius * 0.55, radius * 0.45, 12)
	# mudguard
	shapes.use(BODY, 0.0, 0.25)
	for k in 6:
		var a := lerpf(-0.9, 1.3, k / 6.0)
		var b := lerpf(-0.9, 1.3, (k + 1) / 6.0)
		var from := middle + Vector3(0, cos(a), sin(a)) * (radius + 0.05)
		var to := middle + Vector3(0, cos(b), sin(b)) * (radius + 0.05)
		var wide := Vector3(0.09, 0, 0)
		shapes.polygon([from - wide, to - wide, to + wide, from + wide])


## A flat engine with four cylinders, its radiator, its exhaust, and the hub of the propeller.
static func _draw_engine(shapes: PaintedShapes) -> void:
	shapes.use(Color(0.12, 0.12, 0.13), 0.4, 0.5).box(Vector3(0, 1.12, -1.0), Vector3(0.30, 0.32, 0.46))
	for side: float in [-1.0, 1.0]:
		for z: float in [-0.88, -1.12]:
			shapes.use(Color(0.30, 0.31, 0.32), 0.7, 0.45).tube(Vector3(side * 0.12, 1.14, z), Vector3(side * 0.34, 1.14, z), 0.085, 0.085, 8)
			shapes.use(Color(0.55, 0.05, 0.04), 0.0, 0.4).box(Vector3(side * 0.37, 1.14, z), Vector3(0.07, 0.15, 0.17))
	shapes.use(Color(0.26, 0.23, 0.20), 0.7, 0.55).tube(Vector3(-0.25, 0.82, -1.05), Vector3(0.28, 0.82, -1.05), 0.085, 0.085, 10)
	shapes.rod([Vector3(0.28, 0.82, -1.05), Vector3(0.36, 0.76, -1.2), Vector3(0.36, 0.7, -1.45)], 0.03, 6)
	shapes.use(PaintedShapes.DARK, 0.2, 0.7).box(Vector3(0, 0.62, -0.88), Vector3(0.44, 0.22, 0.07))
	shapes.steel().tube(Vector3(0, PROPELLER.y, -1.2), Vector3(0, PROPELLER.y, -1.46), 0.07, 0.05, 10)
	# fuel tank under the engine
	shapes.use(Color(0.55, 0.53, 0.46), 0.0, 0.5).box(Vector3(0, 0.55, -0.62), Vector3(0.36, 0.2, 0.3))


## The hands are on the bar: in the pilot's own eyes, that is all that one sees of them.
static func _draw_arms(material: Material) -> ArrayMesh:
	var shapes := PaintedShapes.new()
	for side: float in [-1.0, 1.0]:
		shapes.use(SUIT, 0.0, 0.8).rod([Vector3(side * 0.20, 1.30, -0.08), Vector3(side * 0.34, 1.10, 0.16), Vector3(side * 0.40, 1.21, 0.46)], 0.052, 8)
		shapes.use(PaintedShapes.DARK, 0.0, 0.7).egg(Vector3(side * 0.40, 1.22, 0.49), Vector3(0.09, 0.09, 0.11), 10, 6)
	return shapes.mesh(material)


static func _draw_pilot(material: Material) -> ArrayMesh:
	var shapes := PaintedShapes.new()
	shapes.use(SUIT, 0.0, 0.8)
	shapes.tube(Vector3(0, 0.80, 0.02), Vector3(0, 1.28, -0.10), 0.17, 0.20, 8)
	shapes.egg(Vector3(0, 1.30, -0.10), Vector3(0.46, 0.22, 0.28), 8, 4)
	for side: float in [-1.0, 1.0]:
		shapes.use(SUIT, 0.0, 0.8)
		shapes.rod([Vector3(side * 0.10, 0.80, 0.08), Vector3(side * 0.16, 0.92, 0.50), Vector3(side * 0.14, 0.60, 0.92)], 0.075, 6)
		shapes.use(PaintedShapes.DARK).box(Vector3(side * 0.14, 0.55, 0.99), Vector3(0.10, 0.10, 0.26))
	shapes.use(SKIN, 0.0, 0.6).egg(Vector3(0, 1.50, -0.02), Vector3(0.19, 0.25, 0.21))
	shapes.use(Color(0.80, 0.81, 0.82), 0.0, 0.18).egg(Vector3(0, 1.56, -0.05), Vector3(0.29, 0.30, 0.33), 14, 9)
	shapes.use(PaintedShapes.DARK, 0.0, 0.08).box(Vector3(0, 1.545, 0.095), Vector3(0.20, 0.09, 0.05))
	shapes.use(YELLOW, 0.0, 0.3).box(Vector3(0, 1.60, -0.05), Vector3(0.05, 0.235, 0.30))
	return shapes.mesh(material)


# ------------------------------------------------------------------ wing

## A point of the wing. share: from the middle (0) to a tip (1); back: from the leading edge (0) to the trailing one (1);
## above: on the upper cloth, or the lower one.
static func _on_wing(side: float, share: float, back: float, above: bool) -> Vector3:
	var chord := lerpf(CHORDS.x, CHORDS.y, pow(share, 0.8))
	var front := lerpf(NOSE, TIP.z, share)
	var bulge := sin(PI * pow(back, 0.55)) * lerpf(CAMBER.x, CAMBER.y, share) * (1.0 if above else 0.25)
	var rounded := 1.0 - pow(share, 6.0) * 0.35  # the tips are rounded
	return Vector3(side * TIP.x * share, TIP.y * share + bulge + TWIST * share * share * back - 0.03, front - chord * back * rounded)


static func _draw_wing(material: Material) -> ArrayMesh:
	var shapes := PaintedShapes.new()
	for side: float in [-1.0, 1.0]:
		for rib in RIBS:
			var a := float(rib) / RIBS
			var b := float(rib + 1) / RIBS
			for k in BACK_OF_RIB.size() - 1:
				var front := BACK_OF_RIB[k]
				var rear := BACK_OF_RIB[k + 1]
				shapes.use(_cloth(rib, k), 0.0, 0.6)
				for above: bool in [true, false]:
					var corners: PackedVector3Array = []
					for corner: Array in [[a, front], [b, front], [b, rear], [a, rear]]:
						corners.append(_on_wing(side, corner[0], corner[1], above))
					if above == (side < 0.0):
						corners.reverse()
					# the cloth is not flat between its ribs: two triangles
					shapes.polygon([corners[0], corners[1], corners[2]])
					shapes.polygon([corners[0], corners[2], corners[3]])
			if rib % 2 == 0 and rib > 0:  # a batten
				shapes.use(Color(0.22, 0.22, 0.22), 0.0, 0.6)
				for k in range(1, BACK_OF_RIB.size() - 1):
					shapes.tube(_on_wing(side, a, BACK_OF_RIB[k], true), _on_wing(side, a, BACK_OF_RIB[k + 1], true), 0.012, 0.012, 4)
		shapes.use(CLOTH, 0.0, 0.5).rod([_on_wing(side, 0, 0, true), _on_wing(side, 0.5, 0, true), _on_wing(side, 1, 0, true)], 0.035, 6)
	_draw_frame(shapes)
	return shapes.mesh(material)


static func _cloth(rib: int, strip: int) -> Color:
	if rib >= RIBS - 3:
		return YELLOW
	if strip <= 1:
		return BLUE
	return YELLOW if rib in [5, 6] and strip >= 3 else CLOTH


## Keel, king post, control bar and wires.
static func _draw_frame(shapes: PaintedShapes) -> void:
	var tail := Vector3(0, 0.0, -1.7)
	var nose := Vector3(0, 0.0, NOSE)
	var post := Vector3(0, 1.0, -0.15)
	shapes.use(Color(0.5, 0.51, 0.52), 0.6, 0.4).rod([nose, tail], 0.03, 6)
	shapes.rod([Vector3(0, 0, -0.1), post], 0.022, 6)
	for side: float in [-1.0, 1.0]:
		var corner := Vector3(side * 0.78, -1.32, 0.52)
		var on_wing := _on_wing(side, 0.6, 0.12, false)
		shapes.use(Color(0.5, 0.51, 0.52), 0.6, 0.4).rod([Vector3(side * 0.05, 0, 0.12), corner], 0.02, 6)
		shapes.use(PaintedShapes.DARK, 0.0, 0.7).rod([corner, Vector3(0, -1.32, 0.55)], 0.018, 6)
		shapes.use(Color(0.25, 0.25, 0.26), 0.6, 0.4)
		for end: Vector3 in [nose, tail, on_wing]:
			shapes.rod([corner, end], 0.005, 3)
		shapes.rod([post, _on_wing(side, 0.6, 0.12, true)], 0.005, 3)
	shapes.rod([post, nose], 0.005, 3)
	shapes.rod([post, tail], 0.005, 3)
	shapes.use(Color(0.9, 0.9, 0.95), LIT).egg(tail, Vector3.ONE * 0.07)
