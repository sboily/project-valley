## Local survey of the N87. X follows the lower carriageways beneath the two
## decks of Cours de la Libération. Z is positive towards the playable ramp.
const STATION := 3900
const REACH := 165
const RAMP: Array[Rect2] = [Rect2(-4, -8, 24, 8), Rect2(20, -6.4, 12, 6), Rect2(32, -4.7, 18, 5)]
const FLOOR := -4.65
const PORTAL := -4.25
# Median at ten-metre intervals from x = -160 through the covered section.
const MEDIAN := [-24.6, -22.9, -21.2, -20.0, -19.0, -18.1, -17.5, -17.1, -17.0,
	-17.08, -17.08, -17.2, -17.85, -18.58, -19.51, -20.84, -22.37, -24.12,
	-25.93, -27.85, -29.93, -32.18, -34.52, -36.92, -39.32, -41.72]
# Recessed lights under the near deck. Their positions also feed NightLights.
const FIXTURES := [Vector3(-61.8, 0.21, -3.21), Vector3(-61.8, 0.33, -11.8), Vector3(-61.8, 0.52, -22.4)]
const STONE := Color("9b978a")
const CAP := Color("c2bfb0")
const RAIL := Color("48626a")
const WHITE := StreetBlocks.IVORY
var _b: StreetBlocks
var _lower: Transform3D


static func frame(road: Transform3D) -> Transform3D:
	return road.rotated_local(Vector3.UP, -atan(1.0 / 3.0))


static func median(x: float) -> float:
	var f := (x + 160.0) / 10.0
	var i := floori(f)
	return lerpf(MEDIAN[i], MEDIAN[i + 1], f - i)


## Grass in the scenery pack follows the old, shallow cutting. Keep the
## same strip clear on every tile that overlaps the lower carriageways.
static func footprint() -> Array[Rect2]:
	var trench: Array[Rect2] = []
	for x in range(-160, 81, 10):
		var z := median(x + 5)
		var edge := -0.6 if x < -10 else z + 13.0
		trench.append(Rect2(x, z - 13, 10, edge - z + 13))
	return trench


static func level(x: float) -> float:
	return lerpf(FLOOR, PORTAL, smoothstep(-48, 60, x))


static func ramp_level(x: float) -> float:
	return lerpf(FLOOR, 0.15, smoothstep(-70, -9, x))


## Regrade asphalt, paint and the ground beneath them in the same frame.
## The two deck surfaces are in the same imported mesh as the lower road.
static func height(p: Vector3, terrain: bool) -> float:
	if p.x <= -160 or p.x >= 86 or p.z > 0.25 or p.z < -53:
		return p.y
	var side := p.z - median(p.x)
	var target: float
	if absf(side) <= 11.25:
		if not terrain and p.x > -94 and p.x < -54 and p.y > -1.0:
			return p.y
		target = level(p.x)
	elif side > 11.25 and p.x < -8 and p.z < (0.25 if terrain and p.x < -45 else -0.75):
		# The exit lane under the near end of the bridge rises independently.
		# A few vertices on its right edge were snapped up to the deck.
		if not terrain and p.x > -94 and p.x < -54 and p.y > -0.5 and p.z < -1.65:
			return p.y
		target = ramp_level(p.x)
	else:
		return p.y
	if terrain:
		target -= 0.16
	return lerpf(p.y, target, smoothstep(-160, -96, p.x))


func _init(blocks: StreetBlocks, road: Transform3D) -> void:
	_b = blocks
	_lower = frame(road)


func draw() -> void:
	var previous := _b.frame
	# Keep the edge beams in line with the skew of the two decks.
	_bridge(-58.0, 0.57, 0.015, 0.017, true)
	_bridge(-72.55, 0.02, 0.027, 0.035, false)
	_b.frame = _lower
	for spot: Vector3 in FIXTURES:
		_b.box(spot.x, spot.y + 0.10, spot.z, 1.65, 0.18, 0.52, RAIL)
		_b.box(spot.x, spot.y, spot.z, 1.50, 0.06, 0.40, WHITE, "reflector")
	for x in range(-110, 65, 5):
		_divider(x)
		for side in [-1, 1]:
			_retaining(x, side)
	# Between the near abutment and the top of the ramp.
	for x in range(-95, -19, 5):
		var z := -0.53 - 0.62 * smoothstep(-36, -14, x)
		var end := -0.53 - 0.62 * smoothstep(-36, -14, x + 5)
		var span := _segment(Vector3(x, 0, z), Vector3(x + 5, 0, end))
		# The western deck has a lower soffit at this end.
		if x < -70:
			_b.frame.origin -= Vector3.UP * 0.95
		_b.box(0, -2.35, 0, span, 5.28, 0.54, STONE, "stone")
		_b.box(2.45, -2.25, -0.28, 0.032, 5, 0.04, Color("605e56"))
		_b.box(0, 0.34, 0, span, 0.14, 0.61, CAP, "stone")
		_b.box(0, 0.07, -0.28, span, 0.095, 0.045, RAIL)
		_b.solid(Vector3(0, -2.35, 0), Vector3(span, 5.36, 0.54))
	_b.frame = previous


func _bridge(x: float, y: float, skew: float, fall: float, plaque: bool) -> void:
	var deck := _lower * Transform3D(Basis(Vector3.UP, skew), Vector3(x, y, -16.0))
	# Blade piers in the median and between the exit and the through lanes.
	for z: float in [-1.10, 9.94, -12.7, 15.75]:
		# Match the fall across the deck but keep each pier vertical.
		var pier := absf(z) < 10
		var length := 9.3 if pier else 10.77
		var h := y - z * fall - FLOOR + 0.38
		_b.frame = deck.translated_local(Vector3(-5.4, -z * fall + 0.08, z))
		_b.box(0, -h * 0.5, 0, length, h, 0.68, STONE, "stone")
		_b.solid(Vector3(0, -h * 0.5, 0), Vector3(length, h, 0.68))
		if pier:
			_b.box(0, -0.17, 0, length + 0.22, 0.36, 1.36, CAP, "stone")
			for band: float in [1.01, 1.57]:
				_b.box(4.66, band - h, 0, 0.06, 0.16, 0.55, WHITE, "reflector")
	_b.frame = deck
	_b.frame.basis.z -= Vector3.UP * fall
	_b.box(-0.15, 0.19, 1.42, 0.63, 0.64, 29.4, STONE, "stone")
	_b.box(0.17, 0.49, 1.42, 0.13, 0.13, 29.6, CAP, "coping")
	_b.box(0.12, -0.10, 1.42, 0.19, 0.14, 29.45, RAIL)
	_b.box(0, 1.33, 1.42, 0.11, 0.105, 29.4, RAIL)
	for j in 15:
		var z := -12.56 + j * 2.0
		_b.box(0, 0.91, z, 0.12, 0.9, 0.086, RAIL)
		_b.box(0.18, 0.15, z, 0.04, 0.47, 0.025, Color("67645e"))
		if j % 3 == 0:
			_b.box(0.19, 0.21, z, 0.055, 0.14, 0.32, WHITE, "reflector")
	if plaque:
		_b.frame = deck * Transform3D(Basis(Vector3.UP, PI / 2), Vector3(0.25, 0.53, -1.05))
		_b.box(0, 0, 0, 5.5, 0.94, 0.14, WHITE)
		_b.box(0, 0, 0.08, 5.38, 0.82, 0.06, Color("245065"))
		_b.sign("LE RONDEAU", 0, 0, 0.12, 4.93, 0.49)


## Follow each chord in plan. Use a vertical shear for the coping so that its
## end lines up with the start of the next panel even on the ramp.
func _segment(a: Vector3, b: Vector3) -> float:
	var along := (b - a).slide(Vector3.UP).normalized()
	_b.frame = _lower * Transform3D(Basis(along, Vector3.UP, along.cross(Vector3.UP)), (a + b) * 0.5)
	return (b - a).slide(Vector3.UP).length() + 0.055


func _divider(x: int) -> void:
	var a := Vector3(x, level(x), median(x))
	var b := Vector3(x + 5, level(x + 5), median(x + 5))
	var span := _segment(a, b)
	var h := 0.79 * smoothstep(-113, -99, x)
	_b.box(0, h - 0.52, 0, span, 1.04, 0.50, STONE, "stone")
	_b.box(0, h, 0, span, 0.08, 0.54, CAP, "stone")
	_b.solid(Vector3(0, h - 0.48, 0), Vector3(span, 1.04, 0.54))
	if x % 15 == 0:
		_b.box(0, h + 0.09, 0, 0.1, 0.19, 0.28, StreetBlocks.IRON)
		_b.box(0, h + 0.10, 0, 0.12, 0.115, 0.21, WHITE, "reflector")


func _wall_top(x: int, side: int) -> float:
	if side < 0:
		return 0.38 + 0.41 * smoothstep(25, 60, x) - 4.25 * (1.0 - smoothstep(-110, -92, x))
	return ramp_level(x) + 0.78 + 0.65 * smoothstep(0, 60, x)


func _retaining(x: int, side: int) -> void:
	var a := Vector3(x, _wall_top(x, side), median(x) + side * 10.73)
	var b := Vector3(x + 5, _wall_top(x + 5, side), median(x + 5) + side * 10.73)
	var span := _segment(a, b)
	var h := (a.y + b.y) * 0.5 - FLOOR + 0.42
	var slope := (b.y - a.y) / span
	_b.solid(Vector3(0, -h * 0.5, 0), Vector3(span, h, 0.6), slope)
	_b.frame.basis.x += Vector3.UP * slope
	_b.box(0, -h * 0.5, 0, span, h, 0.60, STONE.darkened(0.035 * (absi(x) % 3)), "stone")
	_b.box(0, 0, 0, span, 0.14, 0.70, CAP, "stone")
	if x >= -55 and x < 60:
		_b.box(0, 0.33, 0, span, 0.11, 0.14, RAIL)
		for j in [-1, 1]:
			_b.box(j * 1.25, 0.16, 0, 0.096, 0.35, 0.11, RAIL)
		if x % 15 == 0:
			_b.box(-1.25, 0.16, side * 0.08, 0.11, 0.14, 0.12, WHITE, "reflector")
	_b.box(0, -0.47, -side * 0.31, span, 0.15, 0.045, RAIL)
	_b.box(2.48, -h * 0.5, -side * 0.31, 0.032, h - 0.14, 0.04, Color("5b574f"))
