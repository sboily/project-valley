class_name GridTour
## Presentation before a race: the camera leaves the finish line, goes up the grid between the two rows, turns around
## the player's car and stops behind it, exactly where it will be for driving.

const WHEN: Array[float] = [0.0, 0.2, 0.6, 0.8, 1.0]  ## of the film, for each stop
const LAST := 4


## Places the camera, already behind the car, somewhere on its tour. car: point of the car it looks at.
static func film(camera: Camera3D, race: Race, player: Player, car: Vector3) -> void:
	var driving := camera.global_transform
	var stops := _stops(race, race.racer(player), driving.origin)
	var targets: Array[Vector3] = [_above_grid(race, -3.0, 0.0, 2.0), _above_grid(race, -11.0, 0.0, 0.9), car, car, car]
	var time := lerpf(race.film, smoothstep(0.0, 1.0, race.film), 0.75)
	camera.look_at_from_position(_along(stops, time), _along(targets, time))
	var arrival := smoothstep(0.8, 1.0, time)
	camera.global_basis = Basis(camera.global_basis.get_rotation_quaternion().slerp(driving.basis.get_rotation_quaternion(), arrival))
	camera.fov = lerpf(52.0, camera.fov, smoothstep(0.5, 1.0, time))


static func _stops(race: Race, racer: Racer, behind_car: Vector3) -> Array[Vector3]:
	var side := 1.0 if racer.driver.n >= 0.0 else -1.0
	return [
		_above_grid(race, 15.0, 0.0, 0.9),
		_above_grid(race, 4.0, 0.0, 1.5),
		_above_grid(race, racer.s + 9.0, 0.0, 2.2),
		_above_grid(race, racer.s + 1.0, racer.driver.n - side * 2.6, 2.3),
		behind_car]


## s, n: along the race and across the road (m).
static func _above_grid(race: Race, s: float, n: float, height: float) -> Vector3:
	return race.world.road_path.point_at(race.point(s), n) - race.world.offset + Vector3.UP * height


## Smooth path through the stops.
static func _along(stops: Array[Vector3], time: float) -> Vector3:
	var i := 0
	while i < LAST - 1 and time > WHEN[i + 1]:
		i += 1
	var before := maxi(i - 1, 0)
	var after := mini(i + 2, LAST)
	var duration := WHEN[i + 1] - WHEN[i]
	return stops[i].cubic_interpolate_in_time(stops[i + 1], stops[before], stops[after], (time - WHEN[i]) / duration, duration,
			WHEN[before] - WHEN[i] if before < i else -duration, WHEN[after] - WHEN[i] if after > i + 1 else duration * 2.0)
