## The junction before the Rondeau is shared by the boulevard, the bridge and
## the right turn. Survey it in the frame of the straight approach, before
## the route turns and its normal starts pointing back along the boulevard.
const STATION := 3810
const ACROSS := 3829
const EXIT := 3846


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


static func _arc(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> PackedVector3Array:
	var path := PackedVector3Array()
	for i in 17:
		path.append(a.bezier_interpolate(b, c, d, i / 16.0))
	return path
