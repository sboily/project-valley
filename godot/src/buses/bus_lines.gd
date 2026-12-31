class_name BusLines
extends RefCounted
## The buses of the valley of Serre Chevalier as buses.json describes them ("workshop buses"): where they stop, and when
## each of them passes there. The timetables are the real ones, of the winter and of the days without skiing.

const FILE := "res://assets/buses.json"
const POSTER := "res://assets/textures/timetables/%d.png"
const DAY := 1440.0  ## (min)
const LEAD := 2.0  ## a bus is already on its way to its first stop this long before (min)
const TAIL := 1.0  ## and still there this long after the last one (min)
const APPROACH := 9.0  ## its speed meanwhile (m/s)


class Stop:
	var rank: int
	var name: String
	var lane: int
	var along := 0.0  ## where the front of the bus halts (m along the lane)
	var aside := 0.0  ## how far the bus pulls over (m)
	var post := Vector3.INF  ## in the world; INF: the buses only pass there
	var facing := 0.0  ## of the post (rad)
	var zigzag := PackedVector3Array()  ## corners of the yellow line, in the world
	var has_timetable := false

	func is_served() -> bool:
		return post.is_finite()


class Run:
	var line: Dictionary  ## number, ends, vehicle
	var lane: int
	var stops: Array[Stop] = []
	var minutes := PackedFloat32Array()  ## since midnight, one per stop

	func destination() -> String:
		return line.ends[lane]


var stops: Array[Stop] = []
var _runs := {}  ## "winter" or "low" -> Array[Run]


## Without the file, when the scenery is older than the game, there are no buses.
func _init(lanes: TrafficLanes) -> void:
	if not FileAccess.file_exists(FILE):
		return
	var content: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	for described: Dictionary in content.stops:
		stops.append(_read_stop(described, lanes))
	for season: String in content.runs:
		var runs: Array[Run] = []
		for values: Array in content.runs[season]:
			runs.append(_read_run(values, content.lines))
		_runs[season] = runs


func _read_stop(described: Dictionary, lanes: TrafficLanes) -> Stop:
	var stop := Stop.new()
	stop.rank = stops.size()
	stop.name = described.name
	stop.lane = int(described.lane)
	stop.aside = described.aside
	var place := _vector(described.place)
	var i := lanes.follow(stop.lane, 0, place, true)
	stop.along = i * TrafficLanes.SPACING + (place - lanes.points[stop.lane][i]).dot(lanes.heading(stop.lane, i))
	stop.has_timetable = described.get("timetable", false)
	if described.has("post"):
		stop.post = _vector(described.post)
		stop.facing = PI - deg_to_rad(described.heading)
	for corner: Array in described.get("zigzag", []):
		stop.zigzag.append(_vector(corner))
	return stop


func _read_run(values: Array, lines: Array) -> Run:
	var run := Run.new()
	run.line = lines[int(values[0])]
	run.lane = int(values[1])
	for k in range(2, values.size(), 2):
		run.stops.append(stops[int(values[k])])
		run.minutes.append(values[k + 1])
	return run


static func _vector(values: Array) -> Vector3:
	return Vector3(values[0], values[1], values[2])


func runs(winter: bool) -> Array:
	return _runs.get("winter" if winter else "low", [])


## Where the front of this bus is supposed to be at this time (m along its lane); INF when it is not on the road.
func place_of(run: Run, minute: float) -> float:
	for time: float in [minute, minute + DAY]:  # the last buses of the evening arrive after midnight
		var late := time - run.minutes[0]
		if late < -LEAD or time > run.minutes[-1] + TAIL:
			continue
		if late <= 0.0:
			return run.stops[0].along + late * 60.0 * APPROACH
		if time >= run.minutes[-1]:
			return run.stops[-1].along + (time - run.minutes[-1]) * 60.0 * APPROACH
		var k := clampi(run.minutes.bsearch(time, false) - 1, 0, run.stops.size() - 2)
		var share := inverse_lerp(run.minutes[k], run.minutes[k + 1], time) if run.minutes[k + 1] > run.minutes[k] else 0.0
		return lerpf(run.stops[k].along, run.stops[k + 1].along, share)
	return INF


## The next buses that call at this stop: [line, destination, how long to wait (min)], the soonest first.
func next_at(stop: Stop, minute: float, winter: bool, count: int) -> Array[Array]:
	var found: Array[Array] = []
	for run: Run in runs(winter):
		var k := run.stops.find(stop) if run.lane == stop.lane else -1
		if k >= 0:
			found.append([run.line, run.destination(), fposmod(run.minutes[k] - floorf(minute), DAY)])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[2] < b[2])
	return found.slice(0, count)
