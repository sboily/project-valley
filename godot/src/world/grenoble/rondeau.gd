class_name Rondeau
## Cours de la Libération, the N87 cutting, the two decks of the Rondeau and the ramps by the Drac.
## Stations are measured along the drive from Grenoble. Offsets are positive towards the right.

const Junction := preload("rondeau_junction.gd")
const Cutting := preload("rondeau_cutting.gd")
const STEEL := Color("63747a")
const PALE := Color("a8acaa")
const CONCRETE := Color("aaa597")
const IRON := StreetBlocks.IRON
const WHITE := StreetBlocks.IVORY
const MEDIAN_LAMPS := [-42, -7, 28]
const HEIGHT := 8.6
const REACH := 2.85
# Coordinates on the surveyed asphalt in the frame of the incoming road. The
# ramp turns back under the bridge approach, so a lateral shift alone cannot fit it.
const TURNS := {
	3810: [Vector3(6, 0.09, 0), Vector3(11.98, 0.18, 0.14), Vector3(17.81, 0.25, 0.94),
		Vector3(23.25, 0.28, 2.95), Vector3(27.36, 0.26, 6.77), Vector3(29.27, 0.17, 11.99)],
	4158: [Vector3(6, 0.05, 0), Vector3(11.96, 0.08, -0.3), Vector3(17.84, 0.11, -1.0),
		Vector3(23.58, 0.13, -2.39), Vector3(29.13, 0.17, -4.5), Vector3(34.5, 0.25, -7.12)],
	4506: [Vector3(5.1, -0.05, -0.10), Vector3(9.78, -0.10, -0.91), Vector3(13.93, -0.16, -3.02),
		Vector3(16.75, -0.29, -6.5), Vector3(17.72, -0.44, -10.78), Vector3(16.39, -0.55, -15.58)],
}
const APPROACHES := [Vector2i(3654, 3912), Vector2i(4116, 4242), Vector2i(4368, 4620)]
# First section, end of the run and lateral offset. Each end slopes down to the verge.
const RAILS := [
	Vector3(4548, 4644, 2.88), Vector3(4548, 4626, -2.96), Vector3(4740, 4956, 3.05),
	Vector3(5004, 5262, 6.15), Vector3(6600, 6768, 6.15), Vector3(6984, 7440, 6.15), Vector3(7836, 8208, 2.94),
	Vector3(7938, 8088, -2.89), Vector3(8328, 8466, 2.94), Vector3(8622, 8916, 4.60),
]
# Outside the pedestrian refuges, garage entrances and sight lines at the two signals.
const LAMPS := {
	2922: -4.85, 2958: -4.85, 2994: -4.85, 3030: -4.85, 3066: -4.85, 3102: -4.85, 3138: -4.85, 3174: -4.85,
	3246: -4.85, 3282: -4.85, 3318: -4.65, 3354: -4.65, 3390: -4.75, 3426: -4.75, 3462: -4.60, 3498: -4.55,
	3534: -4.65, 3570: -4.75, 3612: -4.75, 3654: 5.3, 3696: 5.3, 3720: 5.3, 3810: -6.30,
	3822: 7.15, 3828: -9.60, 3846: -5.85,
	3870: 3.65, 3906: 3.65, 3942: 3.65, 4008: -3.95, 4044: -3.95, 4080: -3.95, 4116: -3.95, 4152: -3.95,
	4182: -4.65, 4230: -3.80, 4266: -3.80, 4302: -3.80, 4338: -3.80, 4374: -3.80, 4410: -3.80,
	4446: 4.20, 4482: 4.22, 4560: 3.45, 4596: 3.45, 4632: 3.45,
}
var _b: StreetBlocks


func _init(blocks: StreetBlocks) -> void:
	_b = blocks


## Keep map positions, traffic and assisted driving on the same turn. Blend back
## into the driving lines in the installed pack on straight stretches only.
static func align(axis: PackedVector3Array, path: RoadPath) -> void:
	for m: int in TURNS:
		var i := roundi(m / path.spacing)
		var approach := StreetBlocks.road_frame(axis, i)
		for k in TURNS[m].size():
			axis[i + k + 1] = approach * TURNS[m][k]
	for run: Vector2i in APPROACHES:
		var first := roundi(run.x / path.spacing)
		var offsets := PackedFloat32Array()
		for i in range(first, roundi(run.y / path.spacing) + 1):
			var m := roundi(i * path.spacing)
			var blend := smoothstep(0, 42, mini(m - run.x, run.y - m))
			offsets.append(lerpf(path.offset_at(RoadPath.OUTBOUND, i), lane(m), blend))
		path.refit(axis, first, offsets)


static func in_turn(m: int) -> bool:
	for run: Vector2i in APPROACHES:
		if m >= run.x + 42 and m <= run.y - 42:
			return true
	return false


static func lane(m: int) -> float:
	# Right from Cours de la Libération, then left on the bridge towards Sisteron.
	if m < 3900:
		return (1.80 + 1.58 * smoothstep(3750, 3792, m)) * (1.0 - smoothstep(3821, 3841, m))
	return -1.73 * smoothstep(4416, 4452, m) * (1.0 - smoothstep(4506, 4524, m))


## Use the same light pool, twilight and weather as the lamps in the scenery pack.
static func add_lamps(world: World, lights: PackedFloat32Array) -> void:
	for m: int in LAMPS:
		var i := roundi(m / world.route.step)
		var a := world.points[i]
		var b := world.points[i + 1]
		var right := (b - a).cross(Vector3.UP).normalized()
		var z: float = LAMPS[m]
		for arm: float in ([-1.0, 1.0] if m < 3636 else [-signf(z)]):
			var p := (a + b) * 0.5 + right * (z + arm * REACH)
			lights.append_array(PackedFloat32Array([p.x, p.y + HEIGHT, p.z, 0]))
	var lower := Cutting.frame(StreetBlocks.road_frame(world.points, roundi(Cutting.STATION / world.route.step)))
	for x in MEDIAN_LAMPS:
		for arm in [-1, 1]:
			var p := lower * Vector3(x, Cutting.level(x) + HEIGHT, Cutting.median(x) + arm * REACH)
			lights.append_array(PackedFloat32Array([p.x, p.y, p.z, 0]))
	for spot: Vector3 in Cutting.FIXTURES:
		var lamp := lower * spot
		lights.append_array(PackedFloat32Array([lamp.x, lamp.y, lamp.z, 2]))


func _lamp(z: float, twin: bool) -> void:
	var road := _b.frame
	_b.frame.basis = Basis(road.basis.z.cross(Vector3.DOWN), Vector3.UP, road.basis.z)
	_b.post(0, 3.46, z, 0.152, 8.0, STEEL)
	_b.post(0, 0.48, z, 0.257, 1.48, IRON)
	_b.post(0, 1.23, z, 0.204, 0.13, PALE)
	for side: float in ([-1.0, 1.0] if twin else [-signf(z)]):
		# Three tangents to a curved outreach. Keep the lamp level on the sloping approaches.
		_b.box(0, 7.61, z + side * 0.22, 0.14, 0.87, 0.14, STEEL, "trim", side * 0.61)
		_b.box(0, 8.17, z + side * 0.81, 0.125, 0.14, 0.94, STEEL, "trim", -side * 0.52)
		_b.box(0, 8.50, z + side * 1.89, 0.12, 0.12, 1.55, STEEL, "trim", -side * 0.14)
		_b.box(0, HEIGHT + 0.03, z + side * REACH, 0.48, 0.15, 1.15, IRON, "coping")
		_b.box(0, HEIGHT - 0.06, z + side * REACH, 0.39, 0.055, 0.91, WHITE, "coping")
	_b.frame = road


func section(m: int, length: float) -> void:
	match m:
		4668:
			_flyover()
		5394:
			_nose(6.86)
		6576:
			_nose(6.48)
		6954:
			_nose(6.66)
		7932:
			_nose(-3.79)
	if LAMPS.has(m):
		_lamp(LAMPS[m], m < 3636)
	if m >= 2916 and m < 3744:
		if m < 3174 or (m >= 3246 and m < 3594) or m >= 3696:
			_kerb(-4.18, length)
		if (m < 3156 or m >= 3456 and m < 3588 or m >= 3648 and m < 3738):
			_kerb(4.16, length)
	if m >= 3870 and m < 3966:
		_kerb(2.56, length)
	# End the retaining wall before the driveway of the Grenoble repair shop (4176 m).
	if m >= 4008 and m < 4158:
		_parapet(m, -4.0, length, 0.78)
		if m >= 4032 and m < 4092 or m >= 4110 and m < 4158:
			_kerb(7.81, length)
			_fence(8.13, length)
	if m >= 4224 and m < 4428:
		_parapet(m, -3.12, length, 0.68)
	if m >= 4434 and m < 4488:
		_deck(m, length)
	if m >= 4488 and m < 4512:
		_kerb(4.25, length)
	if m >= 4656 and m < 4686:
		_parapet(m, 8.88, length, 0.82)
	if m >= 4650 and m < 4824:
		_parapet(m, -2.62 - 0.23 * smoothstep(4734, 4758, m), length, 0.68)
	if m >= 5640 and m < 5820 or m >= 6048 and m < 6300:
		_fence(7.04, length)
	for run: Vector3 in RAILS:
		if m >= run.x and m < run.y:
			var tip := 1.0 if m == run.x else (-1.0 if m + 6 == run.y else 0.0)
			_rail(m, run.z, length, tip)


func _kerb(z: float, length: float) -> void:
	_b.box(0, -0.07, z, length + 0.04, 0.37, 0.35, CONCRETE, "slab")
	_b.box(0, 0.10, z, length, 0.052, 0.37, Color("c6c1af"), "slab")


func _parapet(m: int, z: float, length: float, h: float) -> void:
	var side := signf(z)
	var shade := CONCRETE.darkened(absf(sin(m)) * 0.08)
	var road := _b.frame
	var slope := 0.0
	if m in [4008, 4224, 4650] or m == 4656 and side > 0:
		slope = (h - 0.17) / length
	elif m in [4152, 4422, 4818] or m == 4680 and side > 0:
		slope = -(h - 0.17) / length
	if slope != 0.0:
		h -= absf(slope) * length * 0.5
		_b.frame.basis.x += road.basis.y * slope
	_b.box(0, h * 0.5 - 0.62, z, length + 0.07, h + 1.22, 0.50, shade, "stone")
	_b.box(0, h, z, length + 0.05, 0.085, 0.54, shade.lightened(0.12), "stone")
	_b.frame = road
	_b.box(0, 0.04, z - side * 0.27, length + 0.08, 0.34, 0.24, shade.darkened(0.19), "stone", side * 0.29)
	_b.box(2.96, h * 0.50, z - side * 0.25, 0.023, h, 0.018, STEEL)
	var height := 1.12 if m >= 4434 and m < 4488 else h
	_b.solid(Vector3(0, height * 0.5 - 0.08, z), Vector3(length + 0.07, height + 0.16, 0.55), slope)
	if m % 18 == 0:
		_reflector(z - side * 0.27, h - 0.14)


func _fence(z: float, length: float) -> void:
	_b.box(0, -0.23, z, length + 0.06, 0.88, 0.25, CONCRETE, "stone")
	for x: float in [-3.0, 0.0]:
		_b.post(x, 0.75, z, 0.09, 2.05, STEEL)
	for y: float in [0.41, 1.68]:
		_b.box(0, y, z, length + 0.05, 0.06, 0.07, IRON)
	for j in 18:
		_b.box(j / 3.0 - 2.83, 1.0, z, 0.035, 1.5, 0.035, STEEL)


func _reflector(z: float, y: float) -> void:
	_b.box(0, y, z, 0.10, 0.22, 0.14, IRON)
	_b.box(-0.054, y, z, 0.016, 0.13, 0.09, WHITE, "reflector")


func _rail(m: int, z: float, length: float, tip: float) -> void:
	var side := signf(z)
	# Overlap the W beams on the outside of a bend.
	var span := length + (0.72 if m < 4650 else 0.16)
	for x: float in [-2.0, 0.0, 2.0]:
		_b.box(x, 0.02 - absf(tip) * 0.25 + 0.5 * tip * x / length, z + side * 0.15, 0.11, 1.32, 0.14, STEEL)
	var road := _b.frame
	if tip != 0.0:
		_b.frame.origin -= road.basis.y * 0.25
		_b.frame.basis.x += road.basis.y * (0.50 * tip / length)
	_b.box(0, 0.61, z, span, 0.30, 0.09, STEEL)
	for y: float in [0.52, 0.70]:
		_b.box(0, y, z - side * 0.047, span, 0.08, 0.093, PALE, "trim", side * 0.47)
	_b.frame = road
	_b.solid(Vector3(0, 0.44 - absf(tip) * 0.125, z), Vector3(span, 0.73 - absf(tip) * 0.25, 0.19), 0.50 * tip / length)
	if m % 24 == 0 and tip == 0.0:
		_reflector(z - side * 0.11, 0.72)


func _deck(m: int, length: float) -> void:
	# Leave the steel handrails of the scenery pack visible above a reinforced concrete plinth.
	var edge := 4.21 - 0.00029 * pow(maxf(0, 4458 - m), 2)
	_parapet(m, edge, length, 0.48)
	_b.box(0, 1.09, edge, length + 0.065, 0.09, 0.16, Color("365666"))
	_b.box(0, -0.26, edge + 0.21, length + 0.06, 0.31, 0.19, STEEL)
	for x: float in [-2.8, 0.2]:
		_b.box(x, 0.76, edge, 0.095, 0.71, 0.14, STEEL)
	if m in [4434, 4482]:
		for x: float in [-0.08, 0.08]:
			_b.box(x, 0.008, -3.75, 0.075, 0.018, 14.6, IRON)


## Outer lip, webs and drainpipes of the curved flyover. The inside of the arc is offset
## from the axis of the ramp. Follow the soffit of the existing deck, above the clearance.
func _flyover() -> void:
	var road := _b.frame
	for j in range(-5, 3):
		var z := j * 4.0
		var x := -3.64 - 0.0039 * pow(z + 5.0, 2)
		_b.frame = road * Transform3D(Basis(Vector3.UP, -0.0078 * (z + 5.0)), Vector3(x, z * 0.007, z))
		_b.box(-0.15, 5.20, 0, 0.19, 0.48, 4.045, CONCRETE, "stone")
		_b.box(-0.23, 5.47, 0, 0.14, 0.09, 4.045, PALE)
		_b.box(-0.20, 5.01, 0, 0.14, 0.12, 4.045, STEEL)
		_b.box(0.10, 4.67, 0, 0.34, 0.56, 4.045, Color("4a6267"))
		_b.box(0.10, 4.40, 0, 0.54, 0.09, 4.045, STEEL)
		for dz: float in [-1.0, 1.0]:
			_b.box(-0.10, 4.68, dz, 0.15, 0.58, 0.09, STEEL)
			_b.box(4.68, 4.33, dz, 8.34, 0.15, 0.15, Color("56534b"))
		_b.box(8.86, 4.38, 0, 0.36, 0.29, 4.20, STEEL)
	_b.frame = road
	_b.frame *= Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(-4.08, 4.96, -0.5))
	_b.box(0, 0, 0, 4.35, 0.67, 0.095, WHITE)
	_b.box(0, 0, 0.05, 4.26, 0.59, 0.042, Color("325768"))
	_b.sign("LE RONDEAU", 0, 0, 0.09, 3.75, 0.35)
	_b.frame = road
	for j in 2:
		_b.post(-4.89 + j * 10.77, 2.45, 9.91, 0.21, 5.23, STEEL)
		for h: float in [1.32, 3.77]:
			_b.post(-4.89 + j * 10.77, h, 9.91, 0.27, 0.08, IRON)


## White retroreflective chevrons on a green, rounded splitter marker.
func _nose(z: float) -> void:
	var road := _b.frame
	_b.frame *= Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(1.0, 0, z))
	_b.box(0, 0.07, 0, 2.06, 0.36, 1.97, Color("575955"), "island")
	_b.box(0, 0.77, 0, 1.85, 1.18, 1.58, Color("10775a"), "bow")
	var sign_frame := _b.frame
	for side in [-1, 1]:
		for up in [-1, 1]:
			var rotation := Basis(Vector3.BACK, -side * up * 0.75)
			_b.frame = sign_frame * Transform3D(rotation, Vector3(side * 0.35, 0.79 + up * 0.20, 0.80))
			_b.box(0, 0, 0, 0.60, 0.21, 0.038, WHITE, "reflector")
	_b.frame = sign_frame
	_b.solid(Vector3(0, 0.65, 0), Vector3(1.72, 1.35, 1.55))
	_b.frame = road


func chevrons(bridge: Transform3D) -> void:
	var road := _b.frame
	_b.frame = bridge * Transform3D(Basis(Vector3.UP, -1.0), Vector3(25.15, -0.37, -9.15))
	for side in [-1, 1]:
		_b.post(side * 0.85, 0.61, 0, 0.086, 2.32, STEEL)
	_b.box(0, 1.41, 0, 2.72, 0.91, 0.101, WHITE)
	_b.box(0, 1.41, 0.05, 2.64, 0.84, 0.034, Color("164783"))
	var sign_frame := _b.frame
	for j in 4:
		for up in [-1, 1]:
			_b.frame = sign_frame * Transform3D(Basis(Vector3.BACK, -up * 0.70), Vector3(j * 0.64 - 0.96, 1.41 + up * 0.166, 0.085))
			_b.box(0, 0, 0, 0.19, 0.45, 0.026, WHITE, "reflector")
	_b.frame = road

## At the crossing the N87 goes into the covered cutting. Its road mesh
## ends 20 m before the intersection, between the two surface streets.
func cutting(road: Transform3D) -> void:
	var previous := _b.frame
	_b.frame = road.translated_local(Vector3(-27, Cutting.PORTAL - 1.02, -18.36)).rotated_local(Vector3.UP, 0.042)
	var cover := _b.frame
	_b.box(0, 5.26, 0, 24.9, 0.79, 22.2, CONCRETE, "stone")
	_b.box(0, 5.71, 0, 24.75, 0.16, 22.3, PALE, "coping")
	_b.box(0, 5.83, 0, 23.8, 0.25, 21.68, Color("788051"), "slab")
	_b.box(5.5, 2.25, 0, 0.55, 5.3, 21.3, Color("202628"), "stone")
	_b.solid(Vector3(5.5, 2.25, 0), Vector3(0.55, 5.3, 21.3))
	for z: float in [-10.6, 0.0, 10.6]:
		_b.box(0, 1.94, z, 24.7, 6.1, 0.86, CONCRETE, "stone")
		_b.solid(Vector3(0, 1.94, z), Vector3(24.7, 6.1, 0.86))
		_b.box(-12.42, 2.03, z, 0.32, 5.90, 1.0, PALE, "coping")
		for y: float in [0.4, 1.0]:
			_b.box(-12.6, y, z, 0.05, 0.21, 0.74, WHITE, "reflector")
	for side in [-1, 1]:
		for j in 6:
			var x := -10 + j * 4
			_b.box(x, 4.84, 5.25 * side, 1.47, 0.07, 0.41, Color("ffedc8"))
			_b.box(x, 2.23, side * 11.06, 0.22, 5.55, 0.18, PALE, "stone")
			_b.box(x, 2.29, side * 11.18, 3.84, 0.14, 0.06, Color("617f7b"))
			var shrub := Transform3D(Basis(Vector3.UP, j).scaled(Vector3(4.5, 2.8, 3.0)), Vector3(x, 5.92, side * (6.16 + 1.69 * sin(j * 1.8))))
			_b.place("bush", shrub, Color(0.59, 0.68, 0.47, 0.26))
	_b.frame = cover.rotated_local(Vector3.UP, -PI * 0.5)
	_b.box(0, 5.25, 12.51, 6.74, 0.84, 0.18, Color("194776"))
	_b.sign("ROCADE SUD", 0, 5.25, 12.62, 6.31, 0.48)
	_b.frame = previous


func underpass(road: Transform3D) -> void:
	Cutting.new(_b, road).draw()
	var previous := _b.frame
	var lower := Cutting.frame(road)
	for x in MEDIAN_LAMPS:
		_b.frame = lower.translated_local(Vector3(x, Cutting.level(x), Cutting.median(x)))
		_lamp(0, true)
	# The rail terminates in the painted splitter, clear of the two lane edges.
	_b.frame = road.translated_local(Vector3(0.08, 0, -3.03))
	_b.box(-0.69, 0.075, 0, 2.9, 0.14, 0.86, IRON, "coping")
	_b.box(-0.98, 0.36, 0, 2.22, 0.48, 0.58, STEEL, "coping")
	for j in 5:
		_b.box(-1.9 + 0.41 * j, 0.37, 0, 0.085, 0.53, 0.68, PALE, "coping")
	_b.box(0.23, 0.43, 0, 0.94, 0.61, 0.84, Color("cb8727"), "coping")
	_b.box(0.707, 0.42, 0, 0.03, 0.47, 0.63, IRON)
	_b.solid(Vector3(-0.69, 0.36, 0), Vector3(2.78, 0.75, 0.82))
	for z: float in [-0.12, 0.12]:
		_b.box(0.73, 0.42, z, 0.022, 0.11, 0.335, WHITE, "reflector", signf(z) * 0.66)
	_b.frame = previous
