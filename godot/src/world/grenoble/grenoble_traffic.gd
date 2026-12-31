class_name GrenobleTraffic
## The return itinerary from the road graph sometimes takes a service road on the far
## side of the tramway. Join the through lanes instead, using the installed kerbs.
## Control points are (metres from departure, offset right, difference in level).
const RETURN := [
	[Vector3(132, 3.3, 0), Vector3(141, -2.04, 0), Vector3(150, -3.50, 0.01)],
	[Vector3(864, -16.5, -0.05), Vector3(888, -16.1, -0.07), Vector3(924, -15.5, -0.04),
		Vector3(960, -16.1, 0), Vector3(978, -16.25, -0.01), Vector3(1014, -16.75, 0.09),
		Vector3(1050, -17.38, 0.06), Vector3(1086, -17.5, 0.06), Vector3(1104, -17.12, 0.01), Vector3(1122, -16, -0.04)],
	[Vector3(2472, -13.1, 0), Vector3(2508, -13.1, 0.02), Vector3(2544, -13.6, 0),
		Vector3(2562, -13.9, 0), Vector3(2568, -14.9, 0.03), Vector3(2586, -19.3, 0.05),
		Vector3(2604, -20.4, 0.14), Vector3(2640, -20.9, 0.14), Vector3(2670, -20.4, 0.10),
		Vector3(2682, -19.4, 0.06), Vector3(2700, -14.8, 0), Vector3(2712, -13.8, 0), Vector3(2742, -13.2, -0.04)],
	# Northbound, the interpolated track swerved across two lanes at the
	# stream and followed the approach embankment up onto the bridge.
	[Vector3(6762, -15.52, 0.34), Vector3(6780, -15.44, 0.34), Vector3(6792, -15.37, 0.27),
		Vector3(6804, -15.27, 0.12), Vector3(6816, -15.28, 0.36),
		Vector3(6834, -16.02, 0.36), Vector3(6852, -16.36, 0.42)],
	[Vector3(7212, -21.15, 0.07), Vector3(7224, -21.10, 0.08), Vector3(7236, -20.98, 0.07),
		Vector3(7248, -20.87, 0.04), Vector3(7254, -20.80, 0.03)],
	[Vector3(7506, -18.78, -0.32), Vector3(7524, -18.76, -0.39), Vector3(7536, -18.99, -0.51),
		Vector3(7548, -19.23, -0.54), Vector3(7560, -19.64, -0.47), Vector3(7572, -20.09, -0.47)],
	[Vector3(12804, -8.3, 0), Vector3(12822, -8.35, 0), Vector3(12834, -9.85, 0),
		Vector3(12846, -10.78, 0), Vector3(12858, -10.55, 0), Vector3(12876, -10.2, 0)],
	[Vector3(12906, -8.91, 0), Vector3(12912, -8.97, 0), Vector3(12918, -8.9, -0.15),
		Vector3(12922, -8.77, -0.17), Vector3(12926, -8.64, -0.02), Vector3(12933, -8.17, 0.02)],
]


static func align(lanes: TrafficLanes, axis: PackedVector3Array, step: float) -> void:
	# The spur along the river carries a merge, without a signal on the N85.
	var junction := axis[roundi(Jarrie.MERGE / step)]
	var stops := lanes.stop_lines[0]
	for k in range(stops.size() - 1, -1, -1):
		if lanes.position_at(0, stops[k].x).distance_to(junction) < 10:
			stops.remove_at(k)
	var inward := lanes.points[1]
	for run: Array in RETURN:
		var path := PackedVector3Array()
		for q: Vector3 in run:
			path.append(_at(axis, step, q))
		if run == RETURN[0]:
			# Shared kerb survey with the visible pavement. The street mesh rises from the seam to the far kerb.
			for kerb: Vector3 in GrenobleRoad.BERRIAT:
				var lane := Vector3(kerb.x, (kerb.y - 1.86) * 0.5, kerb.z * 0.37)
				path.append(_at(axis, step, lane))
			# Pass the nose of the refuge before turning into Berriat.
			for q in [Vector3(480, -3.85, -0.03), Vector3(485, -2.55, 0), Vector3(489, -1.55, 0),
					Vector3(492, -2.95, -0.02), Vector3(494, -8.8, -0.05), Vector3(522, -15.65, -0.04)]:
				path.append(_at(axis, step, q))
		_fit(lanes, inward, path)
	# At the T junction and the bridge the return lane doubles back, so use a fixed local
	# frame. Keep the turn beyond the end of the concrete divider, on the paved apron.
	_turn(lanes, axis, step, 4008, [
		Vector3(-21, -0.37, 25.3), Vector3(-13, -0.36, 26.36), Vector3(-7.3, -0.38, 25.30),
		Vector3(-3.2, -0.34, 20.0), Vector3(-3.2, -0.25, 12), Vector3(-3.2, -0.12, 6),
		Vector3(-3.2, 0, 0), Vector3(-4.2, 0.03, -6.5), Vector3(-6.2, 0.12, -16.6),
	])
	_turn(lanes, axis, step, 4416, [
		Vector3(-45.9, -1.99, -4.2), Vector3(-22, -0.91, -6.6), Vector3(0, -0.09, -8.1),
		Vector3(13.5, 0.22, -9.1), Vector3(19.2, 0.28, -8.4), Vector3(22.8, 0.27, -5.4),
		Vector3(22.3, 0.26, -1.4), Vector3(18, 0.30, 0.8), Vector3(9, 0.21, 2.1),
		Vector3(-6, -0.23, 4.1), Vector3(-23.2, -1.11, 7.1), Vector3(-33.8, -1.89, 12.5),
	])
	_under_bridge(lanes, axis, step)
	for run: Vector2i in Rondeau.APPROACHES:
		var path := PackedVector3Array()
		for m in range(run.x, run.y + 1, 6):
			path.append(_at(axis, step, Vector3(m, Rondeau.lane(m), 0)))
		_fit(lanes, lanes.points[0], path, 0)
	# Through traffic takes the right-hand slip past the island at Vizille.
	var outward := lanes.points[0]
	var first := lanes.nearest(0, roundi(Vizille.STATION / TrafficLanes.SPACING), axis[roundi(Vizille.STATION / step)], 60)
	for k in range(first - 16, first + 17):
		var m := Vizille.STATION + (k - first) * TrafficLanes.SPACING
		var q := _at(axis, step, Vector3(m, 0, 0))
		var i := roundi(m / step)
		var right := (axis[i + 1] - axis[i - 1]).cross(Vector3.UP).normalized()
		var z := Vizille.slip_lane(m)
		var blend := smoothstep(17016, 17034, m) * (1.0 - smoothstep(17088, 17112, m))
		outward[k] += right * (z - right.dot(outward[k] - q)) * blend


## The A480 passes below the bridge. The smoothed trajectory inherited a hump
## from the embankment. Use the actual lower carriageway profile across the deck.
static func _under_bridge(lanes: TrafficLanes, axis: PackedVector3Array, step: float) -> void:
	var road := StreetBlocks.road_frame(axis, roundi(4452 / step))
	var under := road * Vector3(1.8, -5.66, 0)
	var inward := lanes.points[1]
	var centre := lanes.nearest(1, inward.size() - 1, under, 1700)
	if inward[centre].distance_to(under) > 3.0:
		return
	var local := road.inverse()
	for k in range(centre - 16, centre + 17):
		var z := (local * inward[k]).z
		var deck := under.y + (0.002 * z if z > 0 else -0.009 * z)
		inward[k].y = lerpf(deck, inward[k].y, smoothstep(32.0, 46.0, absf(z)))


static func _turn(lanes: TrafficLanes, axis: PackedVector3Array, step: float, m: int, controls: PackedVector3Array) -> void:
	var road := StreetBlocks.road_frame(axis, roundi(m / step))
	_fit(lanes, lanes.points[1], road * controls)


static func _at(axis: PackedVector3Array, step: float, q: Vector3) -> Vector3:
	var i := floori(q.x / step)
	var right := (axis[i + 1] - axis[i - 1]).cross(Vector3.UP).normalized()
	return axis[i].lerp(axis[i + 1], q.x / step - i) + right * q.y + Vector3.UP * q.z


## Keep both endpoints and the number of samples. Buses, junctions and signals use distances
## in the original file. Sample by arc length so tighter turns do not introduce a speed jump.
static func _fit(lanes: TrafficLanes, points: PackedVector3Array, path: PackedVector3Array, lane := 1) -> void:
	var direction := 1 if lane == 0 else -1
	var start := lanes.nearest(lane, 0 if lane == 0 else points.size() - 1, path[0], 4500)
	var end := lanes.nearest(lane, start, path[-1], 200)
	if (end - start) * direction <= 0 or mini(start, end) == 0 or maxi(start, end) == points.size() - 1:
		return
	if path[0].distance_to(points[start]) > 3 or path[-1].distance_to(points[end]) > 3:
		return
	path[0] = points[start]
	path[-1] = points[end]
	var curve := Curve3D.new()
	for i in path.size():
		var a := path[i - 1] if i > 0 else points[start - direction]
		var b := path[i + 1] if i + 1 < path.size() else points[end + direction]
		var tangent := ((b - path[i]).normalized() + (path[i] - a).normalized()).normalized() / 3.0
		curve.add_point(path[i], -tangent * path[i].distance_to(a), tangent * path[i].distance_to(b))
	var spacing := curve.get_baked_length() / absi(end - start)
	for i in range(1, absi(end - start)):
		points[start + i * direction] = curve.sample_baked(i * spacing)
