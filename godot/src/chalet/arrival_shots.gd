class_name ArrivalShots
## The shots of the arrival at the chalet, in its axes (chalet_house.gd): the court and the mountains, someone at the door, the
## keys, the fire, then the view from the living room to the terrace, where the camera stays.

const HOST := Vector3(0.9, 0.0, -13.75)  ## on the step of the door
const CAR := Vector3(-2.9, ChaletGrounds.LEVEL, -18.9)  ## where the car is found
const DOOR := 6.4  ## (s), as what follows
const KEYS := 11.4
const FIRE := 16.8
const VIEW := 21.6
const END := 30.0  ## the camera has reached the terrace

## Each shot: beginning, end (s), from and to for the camera and for what it looks at, and for the lens (degrees).
const SHOTS: Array[Array] = [
	[0.0, DOOR, Vector3(9.0, 0.9, -29.0), Vector3(10.5, 8.6, -30.5), Vector3(0.5, 1.9, -14.0), Vector3(-0.5, 2.6, -8.0), 46.0, 50.0],
	[DOOR, KEYS, Vector3(4.3, 1.55, -18.9), Vector3(3.5, 1.5, -17.6), Vector3(0.95, 1.45, -13.5), Vector3(0.95, 1.42, -13.5), 38.0, 36.0],
	[KEYS, FIRE, Vector3(1.24, 1.60, -15.75), Vector3(1.20, 1.55, -15.5), Vector3(0.90, 1.38, -13.75), Vector3(0.92, 1.33, -13.75), 41.0, 37.0],
	[FIRE, VIEW, Vector3(1.7, 1.55, -1.5), Vector3(0.2, 1.25, -2.9), Vector3(-2.6, 1.15, -7.0), Vector3(-3.1, 0.95, -7.0), 52.0, 46.0],
	[VIEW, END, Vector3(0.55, 1.62, -7.0), Vector3(0.0, 1.72, 2.2), Vector3(0.0, 1.95, 12.0), Vector3(0.0, 2.15, 14.0), 60.0, 54.0],
]


## chalet: its frame in the picture.
static func film(camera: Camera3D, chalet: Transform3D, time: float) -> void:
	var shot := SHOTS[-1]
	for one in SHOTS:
		if time < one[1]:
			shot = one
			break
	var t := clampf((time - float(shot[0])) / (float(shot[1]) - float(shot[0])), 0.0, 1.0)
	if shot == SHOTS[-1]:
		t = smoothstep(0.0, 1.0, t)
	camera.near = 0.08
	camera.fov = lerpf(shot[6], shot[7], t)
	camera.look_at_from_position(chalet * (shot[2] as Vector3).lerp(shot[3], t), chalet * (shot[4] as Vector3).lerp(shot[5], t))
