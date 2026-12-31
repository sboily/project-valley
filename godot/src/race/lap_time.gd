class_name LapTime
extends RefCounted
## How long a car takes over a road when it is driven by an average opponent of a level: the time that a player is given
## (against_the_clock.gd). Same rules as the autopilot (driver.gd), worked out at once for the whole road: the pace that
## each bend allows, then the braking before them, then the acceleration from the start.

const WEATHER_EVERY := 10  ## the wet and the snow are read at one point of the road out of so many
const TYPICAL_PACE := 22.0  ## at which the grip on a wet road is read (m/s)
const SLOWEST := 3.0  ## (m/s)

var _world: World
var _car: Car
var _level: Dictionary


func _init(world: World, car: Car, level: Dictionary) -> void:
	_world = world
	_car = car
	_level = level


## The time at each of these marks (m after the start, in order), from a standstill at start_point (point of the road).
## driver: gives the direction and the line to follow.
func at(marks: Array[float], start_point: float, driver: Driver) -> Array[float]:
	var step := _world.road_path.spacing
	var pace := _paces(ceili(marks[-1] / step) + 1, start_point, driver)
	var times: Array[float] = []
	var time := 0.0
	var v := 0.0
	for i in pace.size() - 1:
		var next := minf(sqrt(v * v + 2.0 * _acceleration(v) * step), pace[i + 1])
		var takes := 2.0 * step / maxf(v + next, SLOWEST)
		while times.size() < marks.size() and marks[times.size()] <= (i + 1) * step:
			times.append(time + takes * (marks[times.size()] / step - i))
		time += takes
		v = next
	return times


## The pace possible at each point of the road (m/s), braking included.
func _paces(count: int, start_point: float, driver: Driver) -> PackedFloat32Array:
	var road := _world.road_path
	var top := minf(_level.top_speed, float(_car.spec.measures[0]) / 3.6 * 0.95)
	var found := PackedFloat32Array()
	var braking := PackedFloat32Array()
	found.resize(count)
	braking.resize(count)
	var g := 0.0
	for i in count:
		var u := road.kept_inside(start_point + driver.direction * i, start_point)
		if i % WEATHER_EVERY == 0:
			g = float(_car.spec.grip) * _world.weather.grip(road.point_at(u, 0.0) - _world.offset, TYPICAL_PACE) * RunningGear.GRAVITY
		found[i] = minf(sqrt(road.sustained(driver.line, roundi(u), g * _level.grip)), top)
		braking[i] = g * minf(_level.grip, 0.8) * 0.8
	for i in range(count - 2, -1, -1):
		found[i] = minf(found[i], sqrt(found[i + 1] * found[i + 1] + 2.0 * braking[i] * road.spacing))
	return found


## As when the autopilot moves a car without physics (m/s²).
func _acceleration(v: float) -> float:
	var power: float = _level.throttle * _car.drivetrain.max_power() / (_car.mass * maxf(v, 4.0))
	return maxf(minf(float(_car.spec.grip) * 5.5, power) - _car.spec.air * v * v / _car.mass, 0.2)
