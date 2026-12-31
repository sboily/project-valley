class_name ValleyShots
## Departure from Villar-d'Arêne: the village and the mountains from above, the glaciers behind the car, then the road ahead. Local +z is the
## bonnet, +x the left-hand side. Nothing is filmed from the other lane, where the traffic comes the other way.

const START := 80.88  ## the place these shots are made for (km), see Journeys
const END := 28.0
const IGNITION := 20.9


static func film(camera: Camera, car: Transform3D, time: float) -> void:
	var place: Vector3
	var target: Vector3
	var lens: float
	if time < 7.0:
		var t := time / 7.0
		place = car * Vector3(-30, 40, -66).lerp(Vector3(-22, 27, -42), t)
		target = car * Vector3(4, 10, 60).lerp(Vector3(0, 5, 40), t)
		lens = 48.0
	elif time < 14.0:
		var t := (time - 7.0) / 7.0
		place = car * Vector3(8.2, 1.15, 7.4).lerp(Vector3(6.9, 1.5, 5.4), t)
		target = car * Vector3(-6.0, 2.9, -4.6).lerp(Vector3(-6.0, 2.5, -3.2), t)
		lens = 40.0
	elif time < 20.0:
		var t := (time - 14.0) / 6.0
		place = car * Vector3(-0.9, 0.62, 11.5).lerp(Vector3(-1.5, 0.95, 7.0), t)
		target = car * Vector3(0.0, 1.5, 0.0).lerp(Vector3(0.0, 1.1, 0.3), t)
		lens = 36.0
	else:
		DepartureShots.take_the_wheel(camera, car, smoothstep(20.0, END - 0.35, time))
		return
	camera.near = 0.10
	camera.fov = lens
	camera.look_at_from_position(place, target)
