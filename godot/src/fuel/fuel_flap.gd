class_name FuelFlap
extends Node3D
## Where fuel goes into a player's car: on each side, a door in the bodywork, and the filler neck behind it. Its seam and the
## hole that it leaves once open are drawn by the shader of the bodywork (flap.gdshaderinc). The old truck, whose tank can be
## seen, has a cap with a hinge instead.

const SIDES: Array[float] = [1.0, -1.0]  ## left, right
const HALF := 0.07  ## half the width of the door, seen from the side (m)
const DEPTH := 0.08  ## of the recess behind it (m)
const THICK := 0.008  ## (m)
const CUT := 0.1  ## metal further inside than this stays (m)
const NECK := 0.029  ## radius (m)
const NECK_END := -0.03  ## where the neck ends, from the bodywork, outwards (m)
const BARE_NECK := 0.045  ## the same for a tank that can be seen
const BARE_NECK_END := 0.035
const ANGLE := 1.95  ## of the door once open (rad)
const DURATION := 0.45  ## to open it (s)
const CORNER := 4  ## facets of a rounded corner
const BLACK := Color(0.012, 0.012, 0.013)
const METAL := Color(0.13, 0.135, 0.14)  ## linear

var _spec: Dictionary
var _materials: Array[ShaderMaterial]  ## of the bodywork that has the holes
var _dents: Dents
var _rest: Array[Transform3D] = []  ## of each flap, on the car as new: x along the car, y up, z outwards
var _recesses: Array[MeshInstance3D] = []
var _doors: Array[MeshInstance3D] = []
var _open := Vector2.ZERO  ## how far each door is open, 0 to 1
var _wanted := Vector2.ZERO


## paint: of the doors; bodywork: the materials that have the holes; layer: render layer of the car.
func _init(spec: Dictionary, paint: ShaderMaterial, bodywork: Array[ShaderMaterial], layer: int) -> void:
	_spec = spec
	name = "FuelFlap"
	_materials = bodywork
	var plain := ShaderMaterial.new()
	plain.shader = preload("res://shaders/lift.gdshader")
	var bare := _is_bare()
	for side in SIDES:
		_rest.append(_place(side))
		_recesses.append(_add_part(self, (_bare_neck() if bare else _recess()).mesh(plain), layer))
		_doors.append(_add_part(self, _lid(side).mesh(plain) if bare else _door(side).mesh(paint), layer))
		if not bare:
			var cap := _add_part(_doors[-1], _cap().mesh(plain), layer)
			cap.transform = _rest[-1]
	if not bare:
		var flap: Vector3 = spec.flap
		for material in _materials:
			material.set_shader_parameter("flap", Vector4(flap.y, flap.z, HALF, flap.x - CUT))
	_move()


func _is_bare() -> bool:
	return _spec.get("bare_tank", false)


func open(side: float) -> void:
	_wanted = Vector2(1, 0) if side > 0.0 else Vector2(0, 1)
	set_physics_process(true)


func shut() -> void:
	_wanted = Vector2.ZERO
	set_physics_process(true)


## The end of the filler neck, in the axes of the car: z is the way out.
func mouth(side: float) -> Transform3D:
	return _now(0 if side > 0.0 else 1).translated_local(Vector3(0, 0, BARE_NECK_END if _is_bare() else NECK_END))


## The bodywork is no longer what it was.
func follow(dents: Dents) -> void:
	_dents = dents
	_move()


func _physics_process(delta: float) -> void:
	_open = Vector2(move_toward(_open.x, _wanted.x, delta / DURATION), move_toward(_open.y, _wanted.y, delta / DURATION))
	_move()
	if _open == _wanted:
		set_physics_process(false)


func _move() -> void:
	for k in 2:
		var now := _now(k)
		_recesses[k].transform = now
		var angle := -SIDES[k] * ANGLE * smoothstep(0.0, 1.0, _open[k])  # the hinge is on the side of the front
		var hinge := Transform3D(Basis(), Vector3(-SIDES[k] * _reach().x, 0.0, 0.0))
		_doors[k].transform = now * hinge * Transform3D(Basis(Vector3.UP, angle), Vector3.ZERO) * hinge.affine_inverse() * _rest[k].affine_inverse()
		_recesses[k].visible = _is_bare() or _open[k] > 0.0
		_doors[k].visible = _recesses[k].visible
	if not _is_bare():
		var holes := Vector2(ceilf(_open.x), ceilf(_open.y))
		for material in _materials:
			material.set_shader_parameter("flap_open", holes)


# ------------------------------------------------------------------ where

func _place(side: float) -> Transform3D:
	var flap: Vector3 = _spec.flap
	var faces: Vector2 = _spec.flap_faces * PI / 180.0
	var out := Vector3(side * cos(faces.y) * cos(faces.x), sin(faces.y), -cos(faces.y) * sin(faces.x))
	return Transform3D(Basis.looking_at(-out, Vector3.UP), Vector3(flap.x * side, flap.y, flap.z))


func _now(k: int) -> Transform3D:
	if _dents == null or _dents.list.is_empty():
		return _rest[k]
	return Transform3D(_rest[k].basis, _dents.moved(_rest[k].origin))


## Half the length and the height of the door, measured on the bodywork: it is a square when seen from the side of the car.
func _reach() -> Vector2:
	if _is_bare():
		return Vector2.ONE * BARE_NECK * 1.15
	var faces: Vector2 = _spec.flap_faces * PI / 180.0
	return Vector2(HALF / cos(faces.x), HALF / cos(faces.y))


# ------------------------------------------------------------------ how it is made

func _add_part(to: Node3D, mesh: Mesh, layer: int) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.layers = layer
	to.add_child(part)
	return part


## The rounded outline of the door, made larger or smaller, at this distance outwards; counterclockwise as seen from outside.
func _outline(size: float, z: float) -> PackedVector3Array:
	var reach := _reach() * size
	var radius := 0.02 * size
	var points := PackedVector3Array()
	for quarter in 4:
		var toward := Vector2(1 if quarter in [0, 3] else -1, 1 if quarter < 2 else -1)
		for k in CORNER + 1:
			var angle := (quarter + float(k) / CORNER) * PI / 2.0
			points.append(Vector3(toward.x * (reach.x - radius) + cos(angle) * radius, toward.y * (reach.y - radius) + sin(angle) * radius, z))
	return points


## Painted on both faces, in the axes of the car: the shader of the paint counts on it.
func _door(side: float) -> PaintedShapes:
	var place := _rest[0 if side > 0.0 else 1]
	var shapes := PaintedShapes.new()
	var outer := place * _outline(0.985, 0.0)
	var inner := place * _outline(0.985, -THICK)
	shapes.skin(inner, outer)
	shapes.polygon(outer)
	inner.reverse()
	shapes.polygon(inner)
	return shapes


## The cap of the neck, held by the inside of the door.
func _cap() -> PaintedShapes:
	var shapes := PaintedShapes.new()
	shapes.use(BLACK, 0.0, 0.5).tube(Vector3(0, 0, -THICK), Vector3(0, 0, -THICK - 0.018), NECK, NECK, 18)
	_disc(shapes, NECK, -THICK - 0.018, false)
	shapes.box(Vector3(0, 0, -THICK - 0.022), Vector3(NECK * 1.7, 0.009, 0.012))
	return shapes


## Behind the door: a dark plastic recess, and the neck at the bottom of it.
func _recess() -> PaintedShapes:
	var shapes := PaintedShapes.new()
	shapes.use(BLACK * 1.6, 0.0, 0.7).skin(_outline(1.0, -0.004), _outline(0.86, -DEPTH))  # seen from inside
	shapes.skin(_outline(1.3, -0.016), _outline(0.98, -0.011))  # nothing can be seen between the bodywork and the recess
	shapes.polygon(_outline(0.87, -DEPTH))
	shapes.use(METAL, 0.5, 0.45).tube(Vector3(0, 0, -DEPTH), Vector3(0, 0, NECK_END), NECK, NECK, 20)
	_rim(shapes, NECK, NECK_END)
	return shapes


## A tank with nothing around: its neck stands out.
func _bare_neck() -> PaintedShapes:
	var shapes := PaintedShapes.new()
	shapes.use(METAL, 0.5, 0.45).tube(Vector3(0, 0, -0.05), Vector3(0, 0, BARE_NECK_END), BARE_NECK, BARE_NECK, 20)
	_rim(shapes, BARE_NECK, BARE_NECK_END)
	return shapes


## In the axes of the car, as the doors are.
func _lid(side: float) -> PaintedShapes:
	var place := _rest[0 if side > 0.0 else 1]
	var shapes := PaintedShapes.new()
	var radius := BARE_NECK * 1.15
	var from := place * Vector3(0, 0, BARE_NECK_END - 0.012)
	var to := place * Vector3(0, 0, BARE_NECK_END + 0.012)
	shapes.use(METAL * 0.7, 0.5, 0.5).tube(from, to, radius, radius * 0.94, 20)
	for end: Array in [[BARE_NECK_END + 0.012, radius * 0.94, true], [BARE_NECK_END - 0.001, radius, false]]:
		shapes.polygon(place * _circle(end[1], end[0], end[2]))
	shapes.box(place * Vector3(0, 0, BARE_NECK_END + 0.018), Vector3(0.016, 0.07, 0.014), place.basis)
	return shapes


## The end of a neck: its thickness, and the dark inside.
static func _rim(shapes: PaintedShapes, radius: float, z: float) -> void:
	shapes.skin(_circle(radius, z, true), _circle(radius * 0.84, z + 0.0005, true))
	shapes.use(Color(0.001, 0.001, 0.001), 0.0, 1.0)
	_disc(shapes, radius * 0.84, z, true)


static func _disc(shapes: PaintedShapes, radius: float, z: float, outwards: bool) -> void:
	shapes.polygon(_circle(radius, z, outwards))


static func _circle(radius: float, z: float, outwards: bool) -> PackedVector3Array:
	var points := PackedVector3Array()
	for k in 20:
		var angle := TAU * k / 20.0 * (1.0 if outwards else -1.0)
		points.append(Vector3(cos(angle) * radius, sin(angle) * radius, z))
	return points
