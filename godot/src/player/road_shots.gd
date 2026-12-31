class_name RoadShots
## Departure from any other place of the route: the car seen from the road ahead, then the driving view. The camera follows the centre line, so
## that no slope, wall or tree comes in the way.

const END := 12.0
const IGNITION := 5.8


static func film(camera: Camera, car: Transform3D, time: float) -> void:
	if time >= 6.0:
		DepartureShots.take_the_wheel(camera, car, smoothstep(5.2, END - 0.35, time))
		return
	var t := time / 6.0
	var place := camera.player.road_ahead_of(lerpf(24.0, 15.0, t)) + Vector3.UP * lerpf(2.6, 1.3, t)
	camera.near = 0.10
	camera.fov = 38.0
	camera.look_at_from_position(place, car * Vector3(0.0, lerpf(2.4, 1.3, t), 0.0))
