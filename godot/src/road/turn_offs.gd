class_name TurnOffs
extends RefCounted
## Where the traffic leaves the route for a side road, and comes back: always by turning right, without crossing the
## other lane. The cars that come back give way.

const WANTED := 0.25  ## share of the cars of the route that take the side road
const SEEN := 160.0  ## the drivers make up their minds this far before (m)
const PACE := 5.0  ## in the bend (m/s)
const CORNER := 15.0  ## of the lane of the route, from the axis of the side road to where the bend starts or ends (m)
const BRAKING := 1.6  ## m/s²
const PATIENCE := 4.5  ## a car of the route that arrives sooner than this has priority (s)
const STOP_LINE := 1.0  ## from the front of the car that waits to the start of the bend (m)
const SHARED := 3  ## points that both lanes have before or after the bend: a car changes lane where they are the same
const FINE := 60  ## points of a bend before they are spread evenly


class TurnOff:
	var stretch: Stretch
	var route_lane := 1  ## the lane of the route that passes on the side of the side road
	var out_at := 0.0  ## place where the cars leave it (m)
	var back_at := 0.0  ## place where they come back (m)
	var out_lane := 2  ## lanes of the side road
	var back_lane := 3
	var stop_at := 0.0  ## place on the return lane where they give way (m)


var _lanes: TrafficLanes
var _list: Array[TurnOff] = []
var _open: Callable  ## of a Stretch: whether the traffic may take it


func _init(lanes: TrafficLanes, open: Callable) -> void:
	_lanes = lanes
	_open = open


## The lanes of a side road have just been read: joins both ends to the route.
func add(stretch: Stretch, out_lane: int) -> void:
	var one := TurnOff.new()
	one.stretch = stretch
	one.out_lane = out_lane
	one.back_lane = out_lane + 1
	var out := _lanes.points[one.out_lane]
	var away := (out[1] - out[0]).normalized()
	for lane in 2:
		var i := _lanes.follow(lane, 0, out[0], true)
		if _lanes.heading(lane, i).cross(Vector3.UP).dot(away) > 0.0:
			one.route_lane = lane
			one.out_at = i * TrafficLanes.SPACING - CORNER
	var back := _lanes.points[one.back_lane]
	one.stop_at = (back.size() - 1) * TrafficLanes.SPACING - STOP_LINE
	one.back_at = _lanes.follow(one.route_lane, 0, back[-1], true) * TrafficLanes.SPACING + CORNER
	var leaving := _shared(one.route_lane, one.out_at, -1)
	leaving.reverse()
	leaving.append_array(_bend(_lanes.position_at(one.route_lane, one.out_at), _lanes.heading_at(one.route_lane, one.out_at), out[0]))
	_lanes.extend_start(one.out_lane, leaving, PACE)
	var arrival := _bend(_lanes.position_at(one.route_lane, one.back_at), -_lanes.heading_at(one.route_lane, one.back_at), back[-1])
	arrival.reverse()
	arrival.append_array(_shared(one.route_lane, one.back_at, 1))
	_lanes.extend_end(one.back_lane, arrival, PACE, BRAKING)
	_list.append(one)


## The points of a lane next to this place, ahead (way = 1) or behind (-1), without the place itself.
func _shared(lane: int, place: float, way: int) -> PackedVector3Array:
	var line := PackedVector3Array()
	for k in range(1, SHARED + 1):
		line.append(_lanes.position_at(lane, place + k * way * TrafficLanes.SPACING))
	return line


## The points of a bend that starts at "from" in this direction and reaches "to", without the latter.
static func _bend(from: Vector3, direction: Vector3, to: Vector3) -> PackedVector3Array:
	var corner := from + direction * (to - from).dot(direction)
	var fine := Curve3D.new()
	for k in FINE + 1:
		var t := float(k) / FINE
		fine.add_point(from.lerp(corner, t).lerp(corner.lerp(to, t), t))
	var count := maxi(roundi(fine.get_baked_length() / TrafficLanes.SPACING), 2)
	var line := PackedVector3Array()
	for k in count:
		line.append(fine.sample_baked(fine.get_baked_length() * k / count))
	return line


## Which lanes belong to the road where this point of World.points is, and to those that meet it.
func lanes_of(stretch: Stretch) -> Array[int]:
	var found: Array[int] = [0, 1]
	for one in _list:
		if (one.stretch == stretch or not stretch.is_branch()) and _open.call(one.stretch):
			found.append_array([one.out_lane, one.back_lane])
	return found


## Number of the first of the two lanes of a road.
func first_lane(stretch: Stretch) -> int:
	for one in _list:
		if one.stretch == stretch:
			return one.out_lane
	return 0


## Whether this lane goes on into another one, instead of stopping.
func goes_on(lane: int) -> bool:
	return _list.any(func(one: TurnOff) -> bool: return one.back_lane == lane)


## The car has moved: it may be on another lane now.
func pass_on(car: TrafficCar) -> void:
	for one in _list:
		if car.lane == one.route_lane and car.turns_off == 1 and car.s >= one.out_at and car.s < one.out_at + CORNER:
			car.change_lane(one.out_lane, car.s - one.out_at + SHARED * TrafficLanes.SPACING)
			return
		var end := (_lanes.points[one.back_lane].size() - 1 - SHARED) * TrafficLanes.SPACING
		if car.lane == one.back_lane and car.s >= end:
			car.change_lane(one.route_lane, one.back_at + car.s - end)
			return


## Highest speed that this car may have now, and free road before the place where it gives way (m); INF without either.
## others: everything that moves on the lanes of the route: [lane, place, speed].
func limits(car: TrafficCar, random: RandomNumberGenerator, others: Array) -> Vector2:
	for one in _list:
		if car.lane == one.route_lane:
			var ahead := one.out_at - car.s
			if ahead < 0.0 or ahead > SEEN:
				continue
			if car.turns_off < 0:
				car.turns_off = int(random.randf() < WANTED and _open.call(one.stretch))
			if car.turns_off == 1:
				return Vector2(sqrt(PACE * PACE + 2.0 * BRAKING * maxf(ahead - 4.0, 0.0)), INF)
		elif car.lane == one.back_lane:
			var ahead := one.stop_at - car.s - car.half_size.y
			if ahead > -0.5 and ahead < 40.0 and _must_wait(one, others):
				return Vector2(INF, ahead)
	return Vector2(INF, INF)


## Someone is about to pass where the side road ends.
func _must_wait(one: TurnOff, others: Array) -> bool:
	return others.any(func(other: Array) -> bool:
		if other[0] != one.route_lane:
			return false
		var ahead: float = one.back_at - other[1]
		return ahead > -8.0 and ahead < maxf(other[2] * PATIENCE, 2.0 * CORNER))
