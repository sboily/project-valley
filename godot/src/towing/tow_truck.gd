class_name TowTruck
extends Node3D
## The breakdown lorry: the cab of the lorries of the traffic, and a deck that slides back and tilts down to the road,
## as those of real ones do. Looks towards +z; its origin is on the ground, halfway along it.
##
## towing.gd plays the scene: deploy() moves the deck, haul() the car on it, set_down() the whole lorry.

const LENGTH := 8.0  ## m
const HALF_WIDTH := 1.14
const FRONT_AXLE := 2.88  ## from the origin (m)
const REAR_AXLE := -1.75
const WHEEL := 0.43  ## radius (m)
const TRACK := 1.02  ## from the axis to the outer side of the wheels (m)
const DECK := Vector3(2.28, 1.06, 5.9)  ## width, height above the road, length (m)
const DECK_FRONT := 2.1  ## where it begins, behind the cab (m)
const HINGE := -3.35  ## it tilts around the end of the chassis (m)
const SLIDE := 3.4  ## how far it goes back (m)
const TIP := 0.07  ## height of its end once on the road (m)
const LORRY := 13  ## in TrafficModels.LIST: its cab serves
const CAB_LENGTH := 1.66  ## m
const TINT := Color(0.93, 0.47, 0.02)
const PAINT := Color(0.85, 0.19, 0.002)  ## the same, linear
const AMBER := Color(1.0, 0.32, 0.015)  ## linear
const FLASH := 0.72  ## of the beacons (s)
const WINCH := Vector3(0, 0.30, -0.12)  ## on the deck, from the middle of its front edge (m)
const STOP := 0.4  ## the nose of a car comes this close to that edge (m)
const LETTERS := "DÉPANNAGE"

static var _cab: ArrayMesh

var deck := Node3D.new()  ## its origin is the middle of its front edge, on the surface
var _wheels: Array[MeshInstance3D] = []
var _cable := MeshInstance3D.new()
var _body := MeshInstance3D.new()
var _beacons := MeshInstance3D.new()
var _glow := OmniLight3D.new()
var _clock := 0.0
var _turned := 0.0  ## of the wheels (rad)


func _init() -> void:
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://shaders/lift.gdshader")
	_body.mesh = _cab_mesh()
	_body.set_instance_shader_parameter("tint", TINT)
	_body.set_instance_shader_parameter("lights", 1.0)
	_body.set_instance_shader_parameter("hazard", 1.0)
	_body.set_instance_shader_parameter("rolling", 1.0)
	_body.position.z = (LENGTH - float(TrafficModels.LIST[LORRY].length)) / 2.0
	add_child(_body)
	_add_mesh(self, _chassis().mesh(paint))
	_add_mesh(deck, _deck().mesh(paint))
	add_child(deck)
	for side: float in [1.0, -1.0]:
		_write(side)
	_add_wheels()
	_add_beacons()
	_cable.mesh = _cable_mesh(paint)
	deck.add_child(_cable)
	_cable.visible = false
	add_child(Props.contact_shadow(Vector4(HALF_WIDTH, LENGTH / 2.0, FRONT_AXLE, REAR_AXLE), TRACK - 0.1))
	deploy(0.0)


# ------------------------------------------------------------------ what moves

## yes: 1 with the deck down on the road, 0 with the deck in its place.
func deploy(yes: float) -> void:
	var slid := SLIDE * smoothstep(0.0, 0.75, yes)
	var tilt := asin((DECK.y - TIP) / (DECK.z - DECK_FRONT + SLIDE + HINGE)) * smoothstep(0.3, 1.0, yes)
	var hinge := Vector3(0, DECK.y, HINGE)
	deck.transform = Transform3D(Basis(Vector3.RIGHT, -tilt), hinge) * Transform3D(Basis(), Vector3(0, 0, DECK_FRONT - slid - HINGE))


## The middle of its end, in the frame of the lorry.
func deck_end() -> Vector3:
	return deck.transform * Vector3(0, 0, -DECK.z)


## Height of the deck above a place behind the cab, in the frame of the lorry; z: along it. -INF: not above the deck.
func deck_height(z: float) -> float:
	var front := deck.position
	var back := deck_end()
	if z > front.z or z < back.z:
		return -INF
	return lerpf(back.y, front.y, inverse_lerp(back.z, front.z, z))


## The cable, from the winch to this place of the scene.
func hook(place: Vector3) -> void:
	var to := deck.global_transform.affine_inverse() * place
	var length := WINCH.distance_to(to)
	_cable.visible = length > 0.25
	if _cable.visible:
		_cable.transform = Transform3D(Basis.looking_at(to - WINCH, Vector3.UP, true).scaled_local(Vector3(1, 1, length)), WINCH)


## Rolls the wheels over this distance (m).
func roll(distance: float) -> void:
	_turned = fposmod(_turned + distance / WHEEL, TAU)
	for i in _wheels.size():
		_wheels[i].basis = Basis(Vector3.RIGHT, _turned) * (Basis() if i % 2 == 0 else Basis(Vector3.UP, PI)) * Basis.from_scale(Vector3.ONE * WHEEL)


func brake(yes: bool) -> void:
	_body.set_instance_shader_parameter("stop", 1.0 if yes else 0.0)


func _process(delta: float) -> void:
	_clock += delta
	var lit := fposmod(_clock, FLASH) < FLASH * 0.45
	_beacons.set_instance_shader_parameter("lit", 1.0 if lit else 0.12)
	_glow.light_energy = 2.4 if lit else 0.0
	_glow.position.x = 0.55 if fposmod(_clock, FLASH * 2.0) < FLASH else -0.55


# ------------------------------------------------------------------ how it is made

## The cab of the lorry of the traffic, without its box.
static func _cab_mesh() -> ArrayMesh:
	if _cab:
		return _cab
	var whole := Props.car_part("body_%d" % LORRY)
	var arrays := whole.surface_get_arrays(0)
	var places: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var corners: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var end := float(TrafficModels.LIST[LORRY].length) / 2.0 - CAB_LENGTH
	var kept := PackedInt32Array()
	for k in range(0, corners.size(), 3):
		if places[corners[k]].z > end and places[corners[k + 1]].z > end and places[corners[k + 2]].z > end:
			kept.append_array([corners[k], corners[k + 1], corners[k + 2]])
	arrays[Mesh.ARRAY_INDEX] = kept
	_cab = ArrayMesh.new()
	_cab.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_cab.surface_set_material(0, whole.surface_get_material(0))
	return _cab


static func _chassis() -> PaintedShapes:
	var shapes := PaintedShapes.new()
	var back := HINGE - 0.12
	for side: float in [1.0, -1.0]:
		shapes.use(PaintedShapes.DARK, 0.2, 0.6).box(Vector3(side * 0.42, 0.72, (DECK_FRONT + 0.6 + back) / 2.0), Vector3(0.09, 0.24, DECK_FRONT + 0.6 - back))
		shapes.steel().box(Vector3(side * 0.42, 0.88, (DECK_FRONT + back) / 2.0), Vector3(0.07, 0.07, DECK_FRONT - back))
		_mudguard(shapes, side)
		# tool locker, then the bar that keeps cyclists out
		shapes.use(PAINT * 0.9, 0.0, 0.4).box(Vector3(side * 0.88, 0.56, 1.15), Vector3(0.44, 0.44, 1.25))
		shapes.steel().box(Vector3(side * 1.105, 0.58, 1.15), Vector3(0.012, 0.03, 0.22))
		shapes.steel().box(Vector3(side * 1.05, 0.52, -0.33), Vector3(0.04, 0.1, 1.3))
		shapes.box(Vector3(side * 1.05, 0.70, -0.33), Vector3(0.04, 0.1, 1.3))
		# lamps, under the end of the deck
		shapes.use(Color(0.36, 0.01, 0.01), 0.0, 0.25).box(Vector3(side * 0.84, 0.62, back - 0.05), Vector3(0.36, 0.12, 0.05))
		shapes.use(Color(0.75, 0.24, 0.02), 0.0, 0.25).box(Vector3(side * 1.05, 0.62, back - 0.05), Vector3(0.08, 0.12, 0.05))
	shapes.use(PaintedShapes.DARK, 0.1, 0.6).box(Vector3(0, 0.62, back), Vector3(2.24, 0.18, 0.09))
	shapes.box(Vector3(0, WHEEL, REAR_AXLE), Vector3(1.5, 0.16, 0.16))
	shapes.box(Vector3(0, 0.6, 1.9), Vector3(0.8, 0.5, 1.0))
	# the back of the cab, with its window
	var cab := LENGTH / 2.0 - CAB_LENGTH
	shapes.use(PAINT, 0.0, 0.38).polygon([Vector3(1.05, 0.75, cab), Vector3(-1.05, 0.75, cab), Vector3(-1.02, 2.2, cab),
		Vector3(-0.85, 2.5, cab), Vector3(0.85, 2.5, cab), Vector3(1.02, 2.2, cab)])
	shapes.glass().box(Vector3(0, 1.95, cab), Vector3(1.3, 0.5, 0.03))
	return shapes


## Around the rear wheels.
static func _mudguard(shapes: PaintedShapes, side: float) -> void:
	shapes.use(PaintedShapes.DARK, 0.0, 0.7)
	var above := PackedVector3Array()
	var facets := 7
	for k in facets + 1:
		var angle := PI * (0.12 + 0.76 * k / facets)
		above.append(Vector3(side * 0.86, WHEEL + sin(angle) * 0.50, REAR_AXLE + cos(angle) * 0.52))
	for k in facets:
		var along := above[k + 1] - above[k]
		shapes.box((above[k] + above[k + 1]) / 2.0, Vector3(0.44, 0.025, along.length() * 1.04), Basis(Vector3.RIGHT, -atan2(along.y, along.z)))


## In its own frame: surface at 0, from the headboard towards -z.
static func _deck() -> PaintedShapes:
	var shapes := PaintedShapes.new()
	var middle := -DECK.z / 2.0
	shapes.use(Color(0.24, 0.25, 0.26), 0.7, 0.55).box(Vector3(0, -0.035, middle), Vector3(DECK.x, 0.07, DECK.z))
	for k in 11:  # ribs that the tyres hold on to
		shapes.steel().box(Vector3(0, 0.004, -0.5 - k * 0.5), Vector3(DECK.x - 0.16, 0.012, 0.035))
	for side: float in [1.0, -1.0]:
		shapes.use(PAINT, 0.0, 0.38).box(Vector3(side * (DECK.x / 2.0 - 0.02), 0.01, middle), Vector3(0.05, 0.17, DECK.z))
		shapes.steel().box(Vector3(side * 0.62, -0.12, middle + 0.4), Vector3(0.09, 0.1, DECK.z - 1.2))
		for k in 6:  # marker lamps
			shapes.use(Color(0.8, 0.28, 0.02), 0.0, 0.3).box(Vector3(side * (DECK.x / 2.0 + 0.008), 0.01, -0.35 - k * 1.02), Vector3(0.012, 0.045, 0.1))
		shapes.steel().rod([Vector3(side * 1.02, 0, -0.05), Vector3(side * 1.02, 1.02, -0.05)], 0.04, 8)
	# headboard: a frame with a mesh of bars, and the winch
	shapes.steel().rod([Vector3(-1.02, 1.02, -0.05), Vector3(1.02, 1.02, -0.05)], 0.04, 8)
	shapes.rod([Vector3(-1.02, 0.55, -0.05), Vector3(1.02, 0.55, -0.05)], 0.025)
	for k in 9:
		shapes.rod([Vector3(-0.8 + k * 0.2, 0.0, -0.05), Vector3(-0.8 + k * 0.2, 1.0, -0.05)], 0.014)
	shapes.use(PaintedShapes.DARK, 0.3, 0.5).tube(Vector3(-0.26, WINCH.y, WINCH.z), Vector3(0.26, WINCH.y, WINCH.z), 0.11, 0.11, 14)
	for x: float in [-0.3, 0.3]:
		shapes.use(PAINT, 0.0, 0.4).box(Vector3(x, 0.18, WINCH.z), Vector3(0.05, 0.4, 0.3))
	# the end goes down to a thin edge, striped in red and white
	for k in 10:
		var red := k % 2 == 0
		shapes.use(Color(0.55, 0.02, 0.02) if red else Color(0.75, 0.75, 0.73), 0.0, 0.35)
		shapes.box(Vector3((k - 4.5) * DECK.x / 10.0, -0.05, -DECK.z - 0.012), Vector3(DECK.x / 10.0, 0.1, 0.03))
	return shapes


func _add_wheels() -> void:
	for z: float in [FRONT_AXLE, REAR_AXLE]:
		for side: float in [1.0, -1.0]:
			var wheel := _add_mesh(self, Props.car_part("wheel_2"))
			wheel.position = Vector3(side * TRACK, WHEEL, z)
			wheel.set_instance_shader_parameter("height", WHEEL)
			wheel.set_instance_shader_parameter("rolling", 1.0)
			_wheels.append(wheel)
	roll(0.0)


## Two amber lamps on the roof of the cab, that flash in turn.
func _add_beacons() -> void:
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://shaders/lift.gdshader")
	var shapes := PaintedShapes.new()
	var lamps: Array[Array] = []
	shapes.use(PaintedShapes.DARK, 0.0, 0.6).box(Vector3(0, 2.6, 3.1), Vector3(1.5, 0.05, 0.16))
	for side: float in [1.0, -1.0]:
		shapes.use(Color(0.9, 0.33, 0.02), 0.0, 0.15).tube(Vector3(side * 0.55, 2.62, 3.1), Vector3(side * 0.55, 2.8, 3.1), 0.085, 0.07, 12)
		lamps.append([Vector3(side * 0.55, 2.72, 3.1), Vector3.ZERO, Color(AMBER * 1.5, 0.0), 0.75, 0.0])
	_add_mesh(self, shapes.mesh(paint))
	_beacons.mesh = LampGlow.halos(lamps)
	_beacons.material_override = LampGlow.halo()
	_beacons.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_beacons)
	_glow.position = Vector3(0, 3.0, 3.0)
	_glow.light_color = AMBER.linear_to_srgb()
	_glow.omni_range = 16.0
	_glow.light_specular = 0.3
	add_child(_glow)


## Along the side of the deck.
func _write(side: float) -> void:
	var text := TextMesh.new()
	text.text = LETTERS
	text.font = Look.bold(800)
	text.font_size = 40
	text.pixel_size = 0.0042
	text.depth = 0.006
	var letters := _add_mesh(deck, text)
	letters.material_override = Materials.named("dark")
	letters.transform = Transform3D(Basis(Vector3.UP, side * PI / 2.0), Vector3(side * (DECK.x / 2.0 + 0.012), 0.01, -2.4))


## One metre of it, along +z.
static func _cable_mesh(paint: Material) -> ArrayMesh:
	var shapes := PaintedShapes.new()
	shapes.use(Color(0.12, 0.12, 0.12), 0.6, 0.5).tube(Vector3.ZERO, Vector3.BACK, 0.012, 0.012, 5)
	return shapes.mesh(paint)


static func _add_mesh(to: Node3D, mesh: Mesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.layers = Car.CARS_VISUAL_LAYER
	to.add_child(node)
	return node
