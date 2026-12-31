class_name DepartureShots
## Aerial view of Grenoble, crane down Cours Lafontaine, then track the chosen car. Local +z is the bonnet.
## The last composition coincides with Camera._follow() at rest.

const END := 34.0
const IGNITION := 26.6


static func film(camera: Camera, car: Transform3D, time: float) -> void:
	var spec: Dictionary = camera.player.car.spec
	var target := car.origin + Vector3.UP * float(spec.look_height)
	var place: Vector3
	var lens: float
	if time < 7.0:
		var t := time / 7.0
		place = car.origin + Vector3(163, 109, -55).lerp(Vector3(113, 79, -26), t)
		target = car.origin + Vector3(-170, 115, 110).lerp(Vector3(-150, 86, 69), t)
		lens = lerpf(39.0, 43.0, t)
	elif time < 14.0:
		var t := (time - 7.0) / 7.0
		place = car * Vector3(1.4, 28, 48).lerp(Vector3(0.9, 6.8, 24), 1.0 - pow(1.0 - t, 1.38))
		target = car.origin + Vector3.UP * lerpf(14, 3.4, t)
		lens = lerpf(50.0, 43.0, t)
	elif time < 20.0:
		var t := (time - 14.0) / 6.0
		place = car * Vector3(4.2, 1.28, 12.8).lerp(Vector3(2.65, 0.79, 7.8), t)
		target = car * Vector3(-0.45, 1.5, 0.0).lerp(Vector3(0, 1.0, 0.35), t)
		lens = 35.0
	elif time < 26.0:
		var t := (time - 20.0) / 6.0
		var distance := float(spec.setback) * 0.62
		place = car * Vector3(distance, 0.71 + t * 0.43, lerpf(2.3, -2.0, t))
		target = car * Vector3(0.0, 0.78, lerpf(0.99, -0.78, t))
		lens = 36.0
	else:
		take_the_wheel(camera, car, smoothstep(25.0, 33.65, time))
		return
	camera.near = 0.10
	camera.fov = lens
	camera.look_at_from_position(place, target)


## The end of every departure: from beside the car to the usual place behind it. t: from 0 to 1.
static func take_the_wheel(camera: Camera, car: Transform3D, t: float) -> void:
	var spec: Dictionary = camera.player.car.spec
	var rear := (-car.basis.z * Vector3(1, 0, 1)).normalized()
	var up := float(spec.look_height) + 0.85
	var boom := rear.rotated(Vector3.UP, -1.02 * (1.0 - t)) * float(spec.setback)
	camera.near = 0.10
	camera.fov = lerpf(42, 60, t)
	camera.look_at_from_position(car.origin + boom + Vector3.UP * lerpf(0.91, up, t), car.origin + Vector3.UP * float(spec.look_height))
