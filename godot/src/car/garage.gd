class_name Garage
extends RefCounted
## The cars of the game: all that changes from one to another. The driving model is the same for all of them (car.gd);
## these figures do the rest.
## Models: Car Concept (Khronos), and five free cars taken from Stunt Rally 3 ("workshop garage").
##
## Lengths in metres, masses in kg, torques in N·m, engine speeds in rpm; axes of the car: x to the left, y up, z
## forwards.
## - radii, track_width, axles: front and rear wheels, half track, place of the axles;
## - curve: torque = a + b·x + c·x² with engine speed (x = 1 at the maximum); traction: share of the torque sent to the
## front wheels;
## - spring: stiffness of the suspension for its weight, relative to the first car; terrain: grip left on grass;
## - steer_angle: of the front wheels at full lock (rad); wide, to turn round and to take the hairpins of the passes;
## - tank (L), fuel_type, consumption: litres per 100 km over the whole route; flap: middle of the filler
## flap on the left side, the other one faces it; flap_faces: how much the bodywork faces backwards and upwards there (degrees);
## bare_tank: it can be seen, and has a cap instead of a flap;
## - tint, tint_2: colour of the paint, and player 2's when both picked the same car;
## - head: eye of the driver; style, cluster: drawing of the gauges (gauges.gd) and size of their picture; cabin, body:
## what the cockpit replaces (cabin.gdshaderinc);
## - engine: where it smokes from, when it is not under the bonnet;
## - turn_signals: place of the left lamp, front and rear; lenses: half dimensions of those missing from the lamp
## picture (zero: it is there, or it is a separate part);
## - rear_lamps: middle of the red lamps on the left; lamp_covers: further than this from the middle of the car, the glass is
## clear: it covers a lamp;
## - reversing: place of the left reversing light, its half dimensions, how much the bodywork faces outwards and upwards
## there (degrees);
## - plates: height of the number plates, distance ahead of or behind the origin, tilt (number_plate.gd), front and rear;
## - shades: what the pictures of some surfaces are multiplied by, when they are too light;
## - middle, half_size: centre and half dimensions of the bodywork; boxes: those that hit the scenery; measures: taken
## by tests/measures.gd.
const MODELS: Array[Dictionary] = [
	{
		key = "concept", name = "Concept", kind = "Rear-wheel drive · central seat", tint = Color(0.62, 0.012, 0.012), tint_2 = Color(0.012, 0.09, 0.42), measures = [271, 5.0],
		mass = 1300.0, inertia = Vector3(1900, 2100, 620), center = Vector3(0, 0.47, 0.03),
		torque = 370.0, curve = Vector3(0.55, 1.25, -0.85), max_rpm = 7000.0, idle = 900.0, gears = [3.4, 2.2, 1.6, 1.25, 1.0, 0.82], final_drive = 3.7, shift_time = 0.2, traction = 0.0,
		grip = 1.1, terrain = 0.62, spring = 1.0, droop = 0.14, bump_stop = 0.10, downforce = 1.3, air = 0.42, steer_angle = 0.85,
		radii = Vector2(0.385, 0.385), track_width = 0.98, axles = Vector2(1.486, -1.314), middle = 0.22, half_size = Vector2(0.98, 2.3),
		impacts = [[Vector3(1.96, 0.66, 4.2), Vector3(0, 0.62, 0.22)], [Vector3(1.4, 0.3, 1.9), Vector3(0, 1.0, 0)]],
		plates = [Vector3(0.44, 2.425, 0), Vector3(0.42, 1.945, 0)],
		tank = 60.0, fuel_type = "SP98", consumption = 12.0, flap = Vector3(1.076, 0.76, -0.77), flap_faces = Vector2(-1.6, 5),
		turn_signals = [Vector3(0.71, 0.665, 2.18), Vector3(0.83, 0.80, -1.90)], lenses = [Vector2(0.09, 0.045), Vector2(0.13, 0.011)],
		rear_lamps = [Vector3(0.52, 0.80, -1.93)],
		reversing = [Vector3(0.50, 0.40, -1.915), Vector2(0.075, 0.016), Vector2(5, -8)],
		head = Vector3(0, 0.965, 0.33), headlights = Vector3(0.64, 0.66, 2.25), setback = 6.4, look_height = 1.05, sound = "six",
		style = "horizon", cluster = Vector2i(1920, 320),
	}, {
		key = "v12", engine = Vector3(0, 0.95, -1.3), name = "V12 supercar", kind = "All-wheel drive · V12", tint = Color(0.80, 0.33, 0.01), tint_2 = Color(0.05, 0.36, 0.08), measures = [351, 2.9],
		mass = 1450.0, inertia = Vector3(1900, 2250, 620), center = Vector3(0, 0.42, -0.13),
		torque = 690.0, curve = Vector3(0.52, 1.20, -0.76), max_rpm = 8500.0, idle = 950.0, gears = [3.4, 2.35, 1.78, 1.42, 1.17, 0.98, 0.83], final_drive = 3.4, shift_time = 0.08, traction = 0.3,
		grip = 1.24, terrain = 0.58, spring = 1.25, droop = 0.11, bump_stop = 0.08, downforce = 2.3, air = 0.50, steer_angle = 0.85,
		radii = Vector2(0.334, 0.35), track_width = 0.80, axles = Vector2(1.165, -1.245), middle = 0.035, half_size = Vector2(1.0, 2.13),
		impacts = [[Vector3(1.96, 0.62, 4.1), Vector3(0, 0.55, 0.03)], [Vector3(1.25, 0.3, 1.7), Vector3(0, 0.97, -0.2)]],
		plates = [Vector3(0.335, 1.995, 0), Vector3(0.46, 2.02, 0)],
		tank = 85.0, fuel_type = "SP98", consumption = 20.0, flap = Vector3(0.977, 0.585, -0.74), flap_faces = Vector2(-5.6, 7.5),
		turn_signals = [Vector3(0.585, 0.565, 1.88), Vector3(0.70, 0.785, -1.86)], lenses = [Vector2(0.05, 0.05), Vector2(0.065, 0.03)],
		rear_lamps = [Vector3(0.53, 0.755, -1.88)], lamp_covers = 1.5,
		reversing = [Vector3(0.62, 0.655, -1.848), Vector2(0.06, 0.016), Vector2(21, 14)],
		head = Vector3(0.36, 0.955, 0.0), headlights = Vector3(0.52, 0.53, 1.95), setback = 6.2, look_height = 0.95, sound = "v12",
		style = "track", cluster = Vector2i(1360, 479), cabin = Vector4(0.755, 0.79, 0.985, 2.19), body = Vector4(0.73, 0.93, -0.66, 0.2),
	}, {
		key = "coupe", name = "GT coupe", kind = "Rear-wheel drive · track-ready", tint = Color(0.02, 0.10, 0.42), tint_2 = Color(0.72, 0.50, 0.02), measures = [299, 4.4],
		mass = 1380.0, inertia = Vector3(2050, 2300, 620), center = Vector3(0, 0.46, 0.17),
		torque = 470.0, curve = Vector3(0.50, 1.25, -0.78), max_rpm = 8000.0, idle = 950.0, gears = [3.6, 2.4, 1.78, 1.38, 1.12, 0.93], final_drive = 3.55, shift_time = 0.11, traction = 0.0,
		grip = 1.2, terrain = 0.58, spring = 1.2, droop = 0.11, bump_stop = 0.08, downforce = 2.0, air = 0.50, steer_angle = 0.85,
		radii = Vector2(0.33, 0.33), track_width = 0.83, axles = Vector2(1.545, -1.17), middle = 0.14, half_size = Vector2(0.97, 2.37),
		impacts = [[Vector3(1.9, 0.68, 4.55), Vector3(0, 0.60, 0.14)], [Vector3(1.3, 0.35, 1.9), Vector3(0, 1.08, -0.25)]],
		plates = [Vector3(0.48, 2.35, 0), Vector3(0.68, 2.115, 0)],
		tank = 65.0, fuel_type = "SP98", consumption = 15.0, flap = Vector3(0.859, 0.67, -0.62), flap_faces = Vector2(-5.3, 7.5),
		turn_signals = [Vector3(0.625, 0.575, 2.08), Vector3(0.62, 0.78, -2.00)], lenses = [Vector2(0.035, 0.045), Vector2.ZERO],
		rear_lamps = [Vector3(0.56, 0.76, -2.03)],
		reversing = [Vector3(0.50, 0.735, -2.054), Vector2(0.05, 0.02), Vector2(24, 2)],
		head = Vector3(0.37, 1.055, 0.03), headlights = Vector3(0.56, 0.58, 2.11), setback = 6.6, look_height = 1.05, sound = "eight",
		style = "sport", cluster = Vector2i(1280, 480), cabin = Vector4(0.872, 0.915, 1.02, 2.36), body = Vector4(0.76, 0.95, -1.55, 0.3),
	}, {
		key = "hatchback", name = "Hot hatch", kind = "All-wheel drive · 5 doors", tint = Color(0.55, 0.57, 0.60), tint_2 = Color(0.50, 0.02, 0.02), measures = [250, 5.3],
		mass = 1480.0, inertia = Vector3(2050, 2250, 700), center = Vector3(0, 0.51, 0.10),
		torque = 325.0, curve = Vector3(0.48, 1.55, -1.12), max_rpm = 6700.0, idle = 850.0, gears = [3.64, 2.38, 1.70, 1.30, 1.03, 0.84], final_drive = 3.7, shift_time = 0.22, traction = 0.45,
		grip = 1.1, terrain = 0.72, spring = 0.95, droop = 0.15, bump_stop = 0.12, downforce = 0.8, air = 0.47, steer_angle = 0.85,
		radii = Vector2(0.33, 0.33), track_width = 0.80, axles = Vector2(1.262, -1.336), middle = 0.045, half_size = Vector2(0.93, 2.2),
		impacts = [[Vector3(1.84, 0.7, 4.25), Vector3(0, 0.66, 0.04)], [Vector3(1.35, 0.45, 2.3), Vector3(0, 1.22, -0.35)]],
		plates = [Vector3(0.53, 2.24, 0), Vector3(0.78, 2.098, 0)],
		tank = 50.0, fuel_type = "SP95-E10", consumption = 11.5, flap = Vector3(0.846, 0.89, -1.5), flap_faces = Vector2(3.5, 28),
		turn_signals = [Vector3(0.68, 0.73, 1.88), Vector3(0.70, 0.94, -1.90)], lenses = [Vector2(0.04, 0.055), Vector2.ZERO],
		rear_lamps = [Vector3(0.63, 0.92, -1.98)],
		reversing = [Vector3(0.60, 0.90, -1.986), Vector2(0.04, 0.02), Vector2(22, 1)],
		head = Vector3(0.37, 1.185, -0.08), headlights = Vector3(0.55, 0.69, 1.98), setback = 6.4, look_height = 1.1, sound = "four",
		style = "road", cluster = Vector2i(1360, 512), highest_kmh = 260.0, cabin = Vector4(0.945, 0.98, 0.965, 1.72), body = Vector4(0.785, 0.88, -1.95, 0.33),
	}, {
		key = "offroad", name = "Off-roader", kind = "All-wheel drive · at ease off the road", tint = Color(0.42, 0.36, 0.24), tint_2 = Color(0.05, 0.16, 0.11), measures = [188, 8.4],
		mass = 2050.0, inertia = Vector3(3300, 3500, 1200), center = Vector3(0, 0.66, 0.10),
		torque = 430.0, curve = Vector3(0.63, 1.39, -1.30), max_rpm = 4500.0, idle = 750.0, gears = [4.2, 2.5, 1.65, 1.22, 1.0, 0.82], final_drive = 3.7, shift_time = 0.3, traction = 0.5,
		grip = 0.96, terrain = 0.92, spring = 0.62, droop = 0.22, bump_stop = 0.17, downforce = 0.2, air = 0.80, steer_angle = 0.85,
		radii = Vector2(0.415, 0.415), track_width = 0.80, axles = Vector2(1.315, -1.215), middle = 0.025, half_size = Vector2(0.97, 2.24),
		impacts = [[Vector3(1.9, 0.72, 4.35), Vector3(0, 0.84, 0.02)], [Vector3(1.4, 0.5, 2.7), Vector3(0, 1.42, -0.35)]],
		plates = [Vector3(0.6, 2.222, 0), Vector3(0.88, 2.06, 0)],
		tank = 80.0, fuel_type = "Diesel", consumption = 11.5, flap = Vector3(0.832, 1.08, -1.49), flap_faces = Vector2(4.1, 15.4),
		turn_signals = [Vector3(0.85, 0.85, 1.93), Vector3(0.76, 0.97, -1.95)], lenses = [Vector2.ZERO, Vector2.ZERO],
		rear_lamps = [Vector3(0.64, 0.97, -2.02), Vector3(0.58, 0.70, -2.09)],
		reversing = [Vector3(0.44, 0.70, -2.097), Vector2(0.05, 0.022), Vector2(9, -2)],
		shades = {wheel = 0.42, interior = 0.42}, head = Vector3(0.37, 1.345, -0.02), headlights = Vector3(0.55, 0.82, 2.14), setback = 6.9, look_height = 1.25, sound = "diesel",
		style = "adventure", cluster = Vector2i(1360, 512), highest_kmh = 200.0, cabin = Vector4(1.11, 1.135, 1.03, 1.72), body = Vector4(0.82, 0.95, -1.98, 0.48),
	}, {
		key = "truck", name = "Old truck", kind = "Rear-wheel drive · 4.8 tonnes, wooden bed", tint = Color(0.17, 0.30, 0.20), tint_2 = Color(0.38, 0.05, 0.03), measures = [98, 0.0],
		mass = 4800.0, inertia = Vector3(15500, 16500, 3600), center = Vector3(0, 0.88, -0.75),
		torque = 700.0, curve = Vector3(0.70, 1.15, -1.10), max_rpm = 2800.0, idle = 550.0, gears = [6.6, 3.9, 2.45, 1.55, 1.0], final_drive = 5.4, shift_time = 0.5, traction = 0.0,
		grip = 0.88, terrain = 0.78, spring = 0.9, droop = 0.16, bump_stop = 0.13, downforce = 0.0, air = 1.9, steer_angle = 0.85,
		radii = Vector2(0.495, 0.495), track_width = 0.88, axles = Vector2(1.265, -2.53), middle = -0.735, half_size = Vector2(1.12, 2.92),
		impacts = [[Vector3(2.0, 0.95, 1.9), Vector3(0, 0.98, 1.15)], [Vector3(1.75, 1.6, 1.3), Vector3(0, 1.35, 0.15)], [Vector3(2.26, 1.05, 3.05), Vector3(0, 1.32, -1.95)]],
		plates = [Vector3(0.58, 2.095, 0), Vector3(0.83, 3.68, 0)],
		tank = 120.0, bare_tank = true, fuel_type = "Diesel", consumption = 26.0, flap = Vector3(0.885, 0.795, -0.76), flap_faces = Vector2(0, 45),
		turn_signals = [Vector3(0.90, 1.13, 1.56), Vector3(0.72, 1.04, -3.49)], lenses = [Vector2.ZERO, Vector2.ZERO],
		rear_lamps = [Vector3(0.86, 1.04, -3.50)],
		reversing = [Vector3(0.614, 1.04, -3.49), Vector2(0.046, 0.046), Vector2.ZERO],
		head = Vector3(0.39, 1.83, -0.10), headlights = Vector3(0.70, 1.05, 1.92), setback = 8.8, look_height = 1.55, sound = "truck",
		style = "old", paper = 1.0, map = false, cluster = Vector2i(1380, 600), cabin = Vector4(1.60, 1.645, 0.69, 0.51), body = Vector4(0.80, 0.68, -0.38, 0.9),
	},
]


static func has(key: String) -> bool:
	return MODELS.any(func(sheet: Dictionary) -> bool: return sheet.key == key)


## Index of a car from its short name; the first one if that name does not exist, or no longer does.
static func index_of(key: String) -> int:
	for i in MODELS.size():
		if MODELS[i].key == key:
			return i
	return 0
