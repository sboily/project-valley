## The junction before the Rondeau is shared by the boulevard, the bridge and
## the right turn. Survey it in the frame of the straight approach, before
## the route turns and its normal starts pointing back along the boulevard.
const STATION := 3810
const ACROSS := 3829
const EXIT := 3846
const CLEARINGS: Array[Rect2] = [
	Rect2(14, -7.7, 14, 7), Rect2(16, 5, 11, 12.5), Rect2(27, -8.5, 14, 18), Rect2(31, 9.5, 5.6, 4.5),
]
const KERB := StreetBlocks.KERB
const FLAGSTONE := StreetBlocks.FLAGSTONE
var _b: StreetBlocks


func _init(blocks: StreetBlocks) -> void:
	_b = blocks


static func crossing(road: Transform3D, m: int) -> Transform3D:
	if m == ACROSS:
		return road.translated_local(Vector3(19.4, 0.26, 0))
	return road.translated_local(Vector3(29.3, 0.17, 11.6)).rotated_local(Vector3.UP, -PI * 0.5)


## Take the hook out of the median. It used to follow the turning lane into
## the two through lanes. Move the verge and its kerb with the asphalt.
static func fit(p: Vector3) -> Vector3:
	if p.x > 14.5 and p.x < 28.05 and p.z > -7.5 and p.z < -1.15:
		var shift := minf(3.38, 0.0182 * pow(p.x - 13.25, 2))
		p.z -= shift * smoothstep(-7.5, -2.0, p.z)
	# The approach dipped below the front face of the deck. Snap its last
	# section to the expansion joint without moving the lower road.
	if p.x > 37.85 and p.x < 38.25 and absf(p.z) < 5.85 and p.y > -0.95:
		p.x = 38.76 - p.z * 0.01
		p.y = -0.25
	return p


## Keep the short median barrier behind the pedestrian refuge.
static func rail(p: Vector3) -> Vector3:
	if p.x >= 15 and p.x < 26.5 and p.z > -6.7 and p.z < -2.5:
		p.z -= 0.16 * (p.x - 15.4) + 0.23 * maxf(0, p.x - 18.76)
		p.x = 21.76 + 0.407 * (p.x - 15.4)
		p.y += 0.54
	# Pass behind the landing and meet the parapet at the end of the bridge.
	elif p.x > 33 and p.x < 34.6 and p.z > 6 and p.z < 21:
		p.x += 1.80 * (1.0 - smoothstep(12, 21, p.z))
	return p


static func replaces(p: Vector3) -> bool:
	if absf(p.y) > 0.8:
		return false
	if p.x > 9.4 and p.x < 39 and p.z > -6.0 and p.z < 9.6:
		return true
	return p.x > 25.5 and p.x < 37 and p.z >= 9.6 and p.z < 38


## Begin and end on the installed lines. Each curve is sampled in metres, so
## the short dashes keep the same spacing even at the apex of the turn.
static func paint(road: Transform3D, line: Callable) -> void:
	# Two through lanes and a dedicated right turn. Stop before the first crossing.
	for z: float in [-1.66, 1.83]:
		line.call(road * PackedVector3Array([Vector3(9, 0.14, z), Vector3(17.33, 0.25, z - 0.09)]), 0.14, 2.5, 5.0)
	line.call(road * PackedVector3Array([Vector3(9.10, 0.14, -5.22), Vector3(14, 0.21, -4.85), Vector3(17.33, 0.25, -4.5)]))
	line.call(road * PackedVector3Array([Vector3(8.89, 0.14, 5.395), Vector3(14, 0.21, 5.23), Vector3(17.33, 0.25, 5.18)]))
	# Guide the turn between crossings. The inner edge follows the rounded kerb.
	line.call(road * _arc(Vector3(21.48, 0.28, 1.72), Vector3(26.65, 0.30, 2.09),
		Vector3(30.70, 0.27, 4.80), Vector3(31.52, 0.21, 9.55)), 0.17, 1.5, 2.5)
	line.call(road * _arc(Vector3(21.48, 0.28, 5.50), Vector3(24.12, 0.28, 6.04),
		Vector3(25.26, 0.27, 7.31), Vector3(25.89, 0.24, 9.55)))
	line.call(road * _arc(Vector3(32.00, 0.21, 9.55), Vector3(32.04, 0.23, 6.01),
		Vector3(32.14, 0.23, 5.51), Vector3(34.20, 0.19, 5.51)))
	line.call(road * PackedVector3Array([Vector3(21.48, 0.28, -4.36), Vector3(26.7, 0.29, -4.35)]))
	# The other branch continues over the bridge. Follow the grade break at the joint.
	for z: float in [-5.03, -1.51, 1.99, 5.51]:
		var path := PackedVector3Array()
		if z < 0 and z > -2:
			path.append_array(PackedVector3Array([Vector3(21.48, 0.28, -1.53), Vector3(28.0, 0.30, -1.53)]))
		elif z > 0 and z < 2:
			path.append(Vector3(31.53, 0.27, 1.99))
		path.append(Vector3(34.20, 0.26 - z * 0.014, z))
		path.append(Vector3(38.76 - z * 0.01, -0.24, z + 0.06))
		path.append(Vector3(41.85, -0.44, z + 0.10))
		path.append(Vector3(46.4, -0.36, z + 0.12))
		if absf(z) < 2:
			# Start the dash at the seam so it continues the existing stroke.
			path.reverse()
			line.call(road * path, 0.13, 1.50, 4.0)
		else:
			line.call(road * path)
	# Keep the approach of the service road open, including its own yield line.
	line.call(road * PackedVector3Array([Vector3(26.68, 0.14, 13.66), Vector3(27.09, 0.06, 16.78)]))
	line.call(road * PackedVector3Array([Vector3(27.09, 0.06, 16.78), Vector3(28.48, -0.16, 24.36)]), 0.16, 1.0, 2.0)
	line.call(road * PackedVector3Array([Vector3(28.48, -0.16, 24.36), Vector3(29.48, -0.34, 30.15), Vector3(31.14, -0.51, 36.04)]))
	line.call(road * PackedVector3Array([Vector3(31.97, 0.14, 13.66), Vector3(32.17, 0.02, 17.82),
		Vector3(32.46, -0.15, 23.61), Vector3(33.42, -0.34, 29.26), Vector3(34.89, -0.51, 34.92)]))


## Walk from the boulevard to the ramp across the planted island. Both landings
## are on the tangent, leaving the rounded nose free of posts and signs.
func draw(tile: Node3D, road: Transform3D) -> void:
	var section := _b.frame
	_b.frame = road
	_b.box(19.40, 0.22, 8.29, 2.92, 0.30, 5.24, FLAGSTONE, "slab", 0.021)
	_b.solid(Vector3(19.40, 0.22, 8.29), Vector3(2.92, 0.30, 5.24))
	_b.box(21.80, 0.18, 11.6, 7.72, 0.34, 2.88, FLAGSTONE, "landing", 0.028)
	_b.solid(Vector3(21.80, 0.18, 11.6), Vector3(7.60, 0.34, 2.70))
	_b.box(19.4, 0.427, 6.29, 2.7, 0.034, 0.42, KERB, "slab", 0.021)
	_b.box(25.1, 0.35, 11.6, 0.42, 0.034, 2.48, KERB, "slab", 0.028)
	for side in [-1, 1]:
		_b.frame = road.translated_local(Vector3.UP * 0.40)
		_b.bollard(19.4 + side * 1.24, 6.62)
		_b.frame = road.translated_local(Vector3.UP * 0.34)
		_b.bollard(24.77, 11.6 + side * 1.21)
		_b.bollard(33.54, 11.6 + side * 1.21)
	_b.frame = road
	for at: Vector3 in [Vector3(14, 0.16, 8.7), Vector3(15.2, 0.12, 9.5), Vector3(16.1, 0.08, 10.6),
			Vector3(14.5, 0.07, 10.2), Vector3(21.8, 0.13, 14.2), Vector3(23.1, 0.16, 14.5)]:
		var shape := Basis(Vector3.UP, at.x).scaled(Vector3(2.1, 1.06, 1.76))
		_b.place("bush", Transform3D(shape, at), Color(0.73, 0.76, 0.56, 0.18))

	# Close the triangle between the ramp and the through lanes up to the
	# rounded corner. Keep its asphalt below the original crossing bands.
	RoadCrossings.pave(tile, road, PackedVector3Array([
		Vector3(31.58, 0.24, 5.67), Vector3(34.26, 0.17, 5.67),
		Vector3(32.24, 0.22, 8.07), Vector3(33.55, 0.21, 8.07),
		Vector3(32.44, 0.18, 10.02), Vector3(33.55, 0.17, 10.02),
	]), "Chardonnet")
	_b.box(34.15, 0.10, 9.68, 3.25, 0.48, 7.82, FLAGSTONE, "landing", 0.012)
	_b.solid(Vector3(34.15, 0.10, 9.68), Vector3(3.25, 0.48, 5.36))
	_b.solid(Vector3(34.15, 0.10, 9.68), Vector3(2.20, 0.48, 7.82))
	_b.box(33.2, 0.32, 11.6, 0.42, 0.034, 2.7, KERB, "slab", 0.012)
	_bridge_return(road)
	_bridge_median(road)
	_b.frame = road * Transform3D(Basis(Vector3.UP, -0.46).scaled(Vector3.ONE * 0.8), Vector3(35.16, 0.34, 9.8))
	_b.board("A 480", "SISTERON", 0, 1)
	_b.frame = section


## Follow the fall of the deck. Turn the handrail in to meet the bridge post.
func _bridge_return(road: Transform3D) -> void:
	_b.solid(Vector3(37.0, -0.13, 6.69), Vector3(3.55, 0.56, 1.85), -0.10)
	_b.frame = road.translated_local(Vector3(37, 0.15, 6.69))
	_b.frame.basis.x -= Vector3.UP * 0.10
	_b.box(0, -0.28, 0, 3.56, 0.56, 1.85, FLAGSTONE, "slab")
	_b.frame = road.translated_local(Vector3(37.36, 0.115, 6.87))
	_b.frame = _b.frame.rotated_local(Vector3.UP, atan(0.54))
	_b.solid(Vector3(0, 0.36, 0), Vector3(3.20, 1.08, 0.12), -0.09)
	_b.frame.basis = road.basis
	_b.frame.basis.x -= Vector3.UP * 0.10 + road.basis.z * 0.54
	_b.box(0, 0.07, 0, 2.86, 0.16, 0.16, KERB, "coping")
	for x in [-1.4, 0]:
		_b.post(x, 0.43, 0, 0.084, 0.86, Rondeau.STEEL)
	for h in [0.25, 0.53, 0.83]:
		_b.box(0, h, 0, 2.86, 0.066, 0.085, Rondeau.STEEL)


## A rounded splitter closes the gap between the two independent decks.
## Their guardrails start at different stations and drop at different rates.
func _bridge_median(road: Transform3D) -> void:
	_b.frame = road.translated_local(Vector3(36.53, 0.26, -6.73))
	_b.solid(Vector3(0, -0.36, 0), Vector3(4.53, 0.72, 2.77), -0.115)
	_b.frame.basis.x -= Vector3.UP * 0.115
	_b.box(0, -0.4, 0, 4.82, 0.8, 3.02, KERB, "landing")
	_b.box(0, 0.003, 0, 4.52, 0.02, 2.66, FLAGSTONE, "landing")
	for side in [-1, 1]:
		var length := 3.4 if side > 0 else 5.4
		var slope := -0.11 if side > 0 else -0.202
		var z := -5.46 if side > 0 else -8.13
		_b.frame = road.translated_local(Vector3(35.45, 0.39, z))
		_b.solid(Vector3(length / 2, 0.28 + slope * length / 2, 0), Vector3(length, 1.04, 0.12), slope)
		_b.frame.basis.x += Vector3.UP * slope
		_b.box(length / 2, -0.19, 0, length, 0.42, 0.30, KERB, "slab")
		var count := 3 if side > 0 else 5
		for i in count:
			_b.post(i * length / count, 0.41, 0, 0.10, 0.82, Rondeau.STEEL)
		for y in [0.23, 0.52, 0.80]:
			_b.box(length / 2, y, 0, length, 0.07, 0.09, Rondeau.STEEL)


static func _arc(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> PackedVector3Array:
	var path := PackedVector3Array()
	for i in 17:
		path.append(a.bezier_interpolate(b, c, d, i / 16.0))
	return path
