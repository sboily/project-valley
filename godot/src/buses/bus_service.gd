class_name BusService
extends RefCounted
## Says which buses are due on the road around the players: each one is there at the times of its timetable. traffic.gd
## makes them appear and drives them. While the clock of the game stands still, theirs goes on.

const MOST := 4  ## buses on the road at the same time
const APART := 600.0  ## two buses of a lane do not start closer than this (m)

var lines: BusLines
var minute := 0.0  ## since midnight, on the clock of the buses
var rate := 1.0  ## how many times faster than the real one the clock of the game goes
var _world: World
var _hour := -1.0
var _on_road: Dictionary[BusLines.Run, TrafficBus] = {}


func _init(world: World, lanes: TrafficLanes) -> void:
	_world = world
	lines = BusLines.new(lanes)


## To be called regularly. delta: since the last time (s).
func tell_time(delta: float) -> void:
	var hour := _world.day_cycle.hour
	if hour == _hour:
		minute = fposmod(minute + delta / 60.0, BusLines.DAY)
	else:
		_hour = hour
		minute = hour * 60.0
	rate = maxf(float(Settings.TIME_RATES[Settings.value("time_rate")][1]), 1.0)


## The next buses at a stop, see bus_lines.gd.
func next_at(stop: BusLines.Stop, count: int) -> Array[Array]:
	return lines.next_at(stop, minute, _world.season.winter, count)


## The runs without their bus, and the place where its middle should be now (m along the lane).
func due() -> Dictionary[BusLines.Run, float]:
	var found: Dictionary[BusLines.Run, float] = {}
	for run: BusLines.Run in _on_road.keys():
		if not is_instance_valid(_on_road[run]) or _on_road[run].is_queued_for_deletion():
			_on_road.erase(run)
	if _on_road.size() >= MOST:
		return found
	for run: BusLines.Run in lines.runs(_world.season.winter):
		if _on_road.has(run):
			continue
		var place := lines.place_of(run, minute)
		if is_finite(place) and _is_alone(run.lane, place):
			found[run] = place - TrafficBus.length_of(run.line.vehicle) / 2.0
	return found


func _is_alone(lane: int, place: float) -> bool:
	return _on_road.values().all(func(bus: TrafficBus) -> bool: return bus.lane != lane or absf(bus.s - place) > APART)


func create(run: BusLines.Run, random: RandomNumberGenerator) -> TrafficBus:
	var bus := TrafficBus.new(run, self, random)
	_on_road[run] = bus
	return bus
