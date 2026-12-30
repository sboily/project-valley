class_name ZebraStops
extends RefCounted
## Where the drivers stop to let people cross the road: before the zebra crossings where someone waits or walks. There are
## none along the side roads.

const BEFORE := 4.0  ## from the front of the car to the middle of the crossing (m)
const BRAKING := 3.0  ## harder than this, they drive on, and the walker waits (m/s²)
const TOO_FAR := 90.0  ## not seen yet from there (m)

var _places := {}  ## number of the crossing -> its place along each lane (m); INF: the lane does not go through it
var _in_use: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]


func review(lanes: TrafficLanes, crossings: Array[Walkways.Way]) -> void:
	for lane in 2:
		_in_use[lane].clear()
	for crossing in crossings:
		if not _places.has(crossing.number):
			_places[crossing.number] = [_place(lanes, 0, crossing), _place(lanes, 1, crossing)]
		for lane in 2:
			if is_finite(_places[crossing.number][lane]):
				_in_use[lane].append(_places[crossing.number][lane])


static func _place(lanes: TrafficLanes, lane: int, crossing: Walkways.Way) -> float:
	var middle := crossing.place(crossing.length / 2.0)
	var i := lanes.follow(lane, 0, middle, true)
	var near := lanes.points[lane][i].distance_to(middle) < crossing.length / 2.0 + TrafficLanes.SPACING / 2.0
	return i * TrafficLanes.SPACING if near else INF


## Free road up to the next stop (m), INF if there is none. nose: place of the front of the car along the lane.
func headway(lane: int, nose: float, v: float) -> float:
	var shortest := INF
	if lane >= _in_use.size():
		return shortest
	for place in _in_use[lane]:
		var free := place - BEFORE - nose
		if free > -1.0 and free < TOO_FAR and v * v / (2.0 * BRAKING) <= maxf(free, 0.0) + 0.5:
			shortest = minf(shortest, free)
	return shortest
