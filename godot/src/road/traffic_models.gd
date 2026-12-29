class_name TrafficModels
extends RefCounted
## The unbranded cars met on the road: same shapes, in the same order, as in the workshop (tools/workshop/cars/traffic_cars.py).

## Colours of the paint: of any car, of those that work or travel, and of the old ones.
const ANY: Array[Color] = [
	Color(0.86, 0.86, 0.85), Color(0.86, 0.86, 0.85), Color(0.33, 0.34, 0.36), Color(0.33, 0.34, 0.36), Color(0.62, 0.64, 0.66), Color(0.05, 0.05, 0.06),
	Color(0.05, 0.05, 0.06), Color(0.10, 0.17, 0.35), Color(0.45, 0.05, 0.05), Color(0.16, 0.30, 0.45), Color(0.20, 0.27, 0.22), Color(0.72, 0.68, 0.58),
	Color(0.44, 0.47, 0.50), Color(0.62, 0.05, 0.04), Color(0.75, 0.36, 0.05), Color(0.13, 0.33, 0.33),
]
const WORK: Array[Color] = [Color(0.88, 0.88, 0.86), Color(0.88, 0.88, 0.86), Color(0.88, 0.88, 0.86), Color(0.62, 0.64, 0.66), Color(0.72, 0.52, 0.05), Color(0.12, 0.24, 0.46)]
const OLD: Array[Color] = [Color(0.70, 0.66, 0.52), Color(0.52, 0.10, 0.07), Color(0.22, 0.36, 0.48), Color(0.28, 0.33, 0.22), Color(0.80, 0.78, 0.70)]
## Lengths in metres, heights above the ground, mass in kg.
## - axles: distance from the front; track: from the axis to the outer side of the wheels; wheel: radius;
## - lamps: height of the headlights and of the rear lights; plates: see NumberPlate.on_car;
## - share: how often it is met, compared with the others; voice, horn: how high they sound;
## - carries: it may have a ski box on its roof.
const LIST: Array[Dictionary] = [
	{  # 0: city car
		length = 4.05, half_width = 0.875, height = 1.51, axles = Vector2(0.8, 3.35), track = 0.858, wheel = 0.315, wheel_design = 0, mass = 1050.0,
		lamps = Vector2(0.63, 0.91), plates = [Vector3(0.47, 2.028, 0), Vector3(0.7, 2.016, 15)], share = 16, paint = ANY, voice = 1.04, horn = 1.04,
	},
	{  # 1: compact
		length = 4.45, half_width = 0.91, height = 1.52, axles = Vector2(0.88, 3.55), track = 0.893, wheel = 0.325, wheel_design = 1, mass = 1350.0,
		lamps = Vector2(0.62, 0.90), plates = [Vector3(0.46, 2.228, 0), Vector3(0.69, 2.217, 14)], share = 13, paint = ANY, voice = 1.0, horn = 1.0, carries = true,
	},
	{  # 2: suv
		length = 4.55, half_width = 0.94, height = 1.72, axles = Vector2(0.88, 3.58), track = 0.931, wheel = 0.36, wheel_design = 0, mass = 1550.0,
		lamps = Vector2(0.79, 1.03), plates = [Vector3(0.53, 2.278, 0), Vector3(0.76, 2.264, 14)], share = 14, paint = ANY, voice = 0.96, horn = 0.95, carries = true,
	},
	{  # 3: panel van
		length = 4.45, half_width = 0.93, height = 1.89, axles = Vector2(0.84, 3.55), track = 0.913, wheel = 0.325, wheel_design = 2, mass = 1450.0,
		lamps = Vector2(0.76, 1.02), plates = [Vector3(0.48, 2.228, 0), Vector3(0.56, 2.226, 0)], share = 7, paint = WORK, voice = 0.93, horn = 0.98,
	},
	{  # 4: van
		length = 5.95, half_width = 1.02, height = 2.61, axles = Vector2(0.95, 4.95), track = 1.003, wheel = 0.345, wheel_design = 2, mass = 2700.0,
		lamps = Vector2(0.89, 1.26), plates = [Vector3(0.54, 2.978, 0), Vector3(0.62, 2.976, 0)], share = 4, paint = WORK, voice = 0.86, horn = 0.82,
	},
	{  # 5: saloon
		length = 4.7, half_width = 0.915, height = 1.48, axles = Vector2(0.9, 3.75), track = 0.898, wheel = 0.335, wheel_design = 1, mass = 1500.0,
		lamps = Vector2(0.60, 0.87), plates = [Vector3(0.45, 2.354, 2), Vector3(0.68, 2.348, 10)], share = 7, paint = ANY, voice = 0.98, horn = 0.94, carries = true,
	},
	{  # 6: estate
		length = 4.78, half_width = 0.915, height = 1.51, axles = Vector2(0.9, 3.75), track = 0.898, wheel = 0.335, wheel_design = 0, mass = 1550.0,
		lamps = Vector2(0.60, 0.89), plates = [Vector3(0.46, 2.396, 5), Vector3(0.69, 2.38, 14)], share = 9, paint = ANY, voice = 0.97, horn = 0.97, carries = true,
	},
	{  # 7: runabout
		length = 3.67, half_width = 0.745, height = 1.54, axles = Vector2(0.62, 3.05), track = 0.733, wheel = 0.29, wheel_design = 2, mass = 700.0,
		lamps = Vector2(0.71, 0.78), plates = [Vector3(0.52, 1.838, 0), Vector3(0.56, 1.836, 0)], share = 2, paint = OLD, voice = 1.18, horn = 1.16,
	},
	{  # 8: old 4x4
		length = 3.9, half_width = 0.83, height = 1.81, axles = Vector2(0.72, 3.02), track = 0.833, wheel = 0.37, wheel_design = 2, mass = 1500.0,
		lamps = Vector2(0.84, 0.90), plates = [Vector3(0.6, 1.953, 0), Vector3(0.445, 1.951, 0)], share = 3, paint = OLD, voice = 0.9, horn = 0.92,
	},
	{  # 9: pickup
		length = 5.3, half_width = 0.93, height = 1.8, axles = Vector2(0.92, 4.12), track = 0.927, wheel = 0.385, wheel_design = 0, mass = 2000.0,
		lamps = Vector2(0.83, 0.96), plates = [Vector3(0.57, 2.653, 0), Vector3(0.8, 2.646, 8)], share = 3, paint = ANY, voice = 0.89, horn = 0.9,
	},
	{  # 10: delivery van
		length = 5.4, half_width = 1.0, height = 2.29, axles = Vector2(0.95, 4.35), track = 0.983, wheel = 0.345, wheel_design = 2, mass = 2100.0,
		lamps = Vector2(0.89, 1.18), plates = [Vector3(0.52, 2.703, 0), Vector3(0.6, 2.701, 0)], share = 7, paint = WORK, voice = 0.86, horn = 0.84,
	},
	{  # 11: minibus
		length = 5.15, half_width = 0.96, height = 1.99, axles = Vector2(0.95, 4.15), track = 0.943, wheel = 0.34, wheel_design = 1, mass = 2000.0,
		lamps = Vector2(0.84, 1.02), plates = [Vector3(0.5, 2.578, 0), Vector3(0.73, 2.577, 1)], share = 3, paint = ANY, voice = 0.88, horn = 0.88,
	},
	{  # 12: motorhome
		length = 6.6, half_width = 1.13, height = 3.03, axles = Vector2(0.95, 4.7), track = 0.983, wheel = 0.345, wheel_design = 2, mass = 3300.0,
		lamps = Vector2(0.89, 0.63), plates = [Vector3(0.54, 3.303, 0), Vector3(0.62, 3.303, 0)], share = 4, paint = WORK, voice = 0.84, horn = 0.82,
	},
	{  # 13: lorry
		length = 7.2, half_width = 1.15, height = 3.25, axles = Vector2(1.12, 5.45), track = 1.02, wheel = 0.43, wheel_design = 2, mass = 7200.0,
		lamps = Vector2(0.57, 0.76), plates = [Vector3(0.54, 3.603, 0), Vector3(0.68, 3.603, 0)], share = 5, paint = WORK, voice = 0.66, horn = 0.62,
	},
	{  # 14: bus
		length = 8.6, half_width = 1.2, height = 2.91, axles = Vector2(1.9, 6.4), track = 1.17, wheel = 0.45, wheel_design = 2, mass = 9000.0,
		lamps = Vector2(0.57, 1.08), plates = [Vector3(0.54, 4.303, 0), Vector3(0.83, 4.301, 0)], share = 3, paint = WORK, voice = 0.62, horn = 0.58,
	},
]


## One of them, drawn at random according to their shares.
static func pick(random: RandomNumberGenerator) -> int:
	var total: int = LIST.reduce(func(sum: int, model: Dictionary) -> int: return sum + int(model.share), 0)
	var left := random.randi_range(1, total)
	for i in LIST.size():
		left -= int(LIST[i].share)
		if left <= 0:
			return i
	return 0
