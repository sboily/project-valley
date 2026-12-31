extends "res://tests/support/game_test.gd"
## The buses of the valley: their timetables, a bus that calls at a stop on time, and what the player is told there.
## GAME_TEST=1 TRAFFIC=1 SEASON=2 HOUR=9 Godot --headless --audio-driver Dummy --path godot --fixed-fps 60 --script res://tests/buses.gd [-- FOLDER]

const STOP := "Pontillas - Les Faïsses"
const HALTS := Vector2(6.0, 27.0)  ## shortest and longest (s)
const ON_TIME := 1.5  ## (min)

var service: RefCounted
var lines: RefCounted


func run() -> void:
	folder = picture_folder()
	open_world(105.9)
	service = world.traffic.buses
	lines = service.lines
	await wait_for_scenery()
	_check_the_timetables()
	for lane in 2:
		await _wait_for_the_bus(lane)
	await _check_the_notice()
	await _check_without_traffic()


func _stop(lane: int) -> RefCounted:
	return lines.stops[lines.stops.find_custom(func(stop: RefCounted) -> bool: return stop.name == STOP and stop.lane == lane)]


func _check_the_timetables() -> void:
	var served: Array = lines.stops.filter(func(stop: RefCounted) -> bool: return stop.is_served())
	verify("%d bus stops along the route" % served.size(), served.size() > 40)
	for winter: bool in [true, false]:
		var runs: Array = lines.runs(winter)
		var in_order := runs.all(func(one: RefCounted) -> bool:
			return range(one.stops.size() - 1).all(func(k: int) -> bool:
				return one.stops[k].along < one.stops[k + 1].along and one.minutes[k] <= one.minutes[k + 1]))
		verify("%d buses a day %s, each stop after the other" % [runs.size(), "in winter" if winter else "without snow"], runs.size() > 60 and in_order)
	var one: RefCounted = lines.runs(true)[20]
	var half: float = (one.minutes[0] + one.minutes[1]) / 2.0
	var between: float = lines.place_of(one, half)
	verify("a bus is between two stops at the time in between", between >= one.stops[0].along and between <= one.stops[1].along)
	verify("and nowhere at another time", is_inf(lines.place_of(one, one.minutes[-1] + 60.0)))
	var far := 0.0
	for stop: RefCounted in served:
		var lane_place: Vector3 = world.traffic.lanes.position_at(stop.lane, stop.along)
		far = maxf(far, Vector2(stop.post.x - lane_place.x, stop.post.z - lane_place.z).length())
	verify("every post is beside the bus that halts (%.1f m at the most)" % far, far < 13.0)


## A bus of the timetable: it must come, halt in front of the post, wait there and leave.
func _wait_for_the_bus(lane: int) -> void:
	var stop := _stop(lane)
	var runs: Array = lines.runs(true).filter(func(one: RefCounted) -> bool: return one.lane == lane and one.stops.has(stop) and one.minutes[0] > 600.0)
	var due: RefCounted = runs[0]
	var time: float = due.minutes[due.stops.find(stop)]
	var i: int = world.nearest_point(stop.post)
	world.placement.go_to(i * 0.006 + (0.03 if lane == 0 else -0.03))
	world.day_cycle.adjust((time - 1.6) / 60.0)
	world.traffic.restart()
	await wait_for_scenery()
	verify("lane %d, %d:%02d: a bus is on its way to %s" % [lane, time / 60.0, int(time) % 60, stop.name],
			await happens_within(40.0, func() -> bool: return _bus_of(due) != null))
	var bus: Variant = _bus_of(due)
	if bus == null:
		return
	verify("it says where it goes (%s)" % due.destination(), bus.find_children("*", "Label3D", true, false).size() == 3)
	var halted: bool = await happens_within(220.0, func() -> bool: return not is_instance_valid(bus) or bus.v < 0.1 and _to_stop(bus, stop) < 3.0)
	verify("it halts in front of the post", halted and is_instance_valid(bus))
	if not halted or not is_instance_valid(bus):
		return
	await photo("bus_%d" % lane)
	var side: Vector3 = bus.global_transform.affine_inverse() * (stop.post - world.offset)
	verify("the post is on its right, %.1f m from its side, %.1f m behind its front" % [-side.x - bus.half_size.x, bus.half_size.y - side.z],
			-side.x - bus.half_size.x > 0.2 and absf(bus.half_size.y - side.z) < 2.5)
	verify("it is on time (%.1f min late)" % (service.minute - time), absf(service.minute - time) < ON_TIME)
	var start := Engine.get_physics_frames()
	var gone: bool = await happens_within(HALTS.y + 5.0, func() -> bool: return not is_instance_valid(bus) or bus.v > 1.0)
	var halt := (Engine.get_physics_frames() - start) / float(STEPS_PER_SECOND)
	verify("it leaves after %.0f s" % halt, gone and halt > HALTS.x and halt < HALTS.y)


func _bus_of(due: RefCounted) -> Variant:
	for car: Node3D in world.traffic.traffic_cars:
		if car.get("run") == due:
			return car
	return null


func _to_stop(bus: Node3D, stop: RefCounted) -> float:
	return absf(stop.along - bus.s - bus.half_size.y)


func _check_the_notice() -> void:
	var stop := _stop(0)
	var i: int = world.nearest_point(stop.post)
	world.placement.go_to(i * 0.006)
	await wait_for_scenery()
	await seconds(1.5)
	var notice: Control = world.players[0].hud.get_children().filter(func(part: Node) -> bool: return part is Control and part.get("_stop") != null).front()
	verify("a player who stops there is told of the next buses", notice != null and notice._next.size() == notice.COUNT)
	if notice:
		var waits: Array = notice._next.map(func(bus: Array) -> float: return bus[2])
		var sorted := waits.duplicate()
		sorted.sort()
		verify("the soonest first: in %s min" % [waits], waits == sorted and waits[0] >= 0.0)
	await photo("notice")
	var faces: MeshInstance3D = world.bus_stops._stands[stop].get_node("faces")
	verify("the timetable is on the post", faces.visible and faces.material_override.get_shader_parameter("image") != null)


func _check_without_traffic() -> void:
	settings.adjust("traffic", 0)
	world.traffic.restart()
	await seconds(5.0)
	verify("no bus on a road without traffic", world.traffic.traffic_cars.is_empty())
