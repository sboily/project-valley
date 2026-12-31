## Two service areas in the base scenery. The canopy, pumps, fuel stops and
## lighting all use the same local axes as the access from the road.
extends RefCounted

const SITES := {3378: "Grenoble – Libération", 10056: "N85 – Le Pont-de-Claix"}
const LABELS := ["CARBURANTS", "24 / 24", "SP 98", "E10", "GAZOLE", "BOUTIQUE", "1.849", "1.769", "1.699"]
const PUMPS := [Vector2(-1.12, -2.95), Vector2(1.12, -2.95), Vector2(-1.12, 2.95), Vector2(1.12, 2.95)]
const NOZZLES := [Color("237445"), Color("67ba54"), Color("efbb22")]
const WHITE := Color("f4f2e8")
const INK := Color("202e34")
const ALLOY := Color("a6acaf")
const LAMP := Color("fffbe3")
var _b: StreetBlocks
var _colour: Color
var _trim: Color


static func frame(axis: PackedVector3Array, step: float, m: int, corner := Vector3.ZERO) -> Transform3D:
	var road := StreetBlocks.road_frame(axis, roundi(m / step), corner)
	return road.translated_local(Vector3(0, 0.08, 16 if m == 3378 else 12))


static func register(world: World) -> void:
	var stops: Array = world.route.stations
	for m: int in SITES:
		var site := frame(world.points, world.route.step, m)
		var pumps := []
		for place: Vector2 in PUMPS:
			var p := site * Vector3(place.x, 0, place.y)
			pumps.append([p.x, p.y, p.z])
		stops.append({km = m / 1000.0, name = SITES[m], pumps = pumps})
	stops.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.km < b.km)


static func add_lamps(world: World, lights: PackedFloat32Array) -> void:
	for m: int in SITES:
		var site := frame(world.points, world.route.step, m)
		for z in [-4, 0, 4]:
			var p := site * Vector3(0, 4.31, z)
			lights.append_array(PackedFloat32Array([p.x, p.y, p.z, 2]))


func draw(tile: Node3D, blocks: StreetBlocks, site: Transform3D, m: int) -> void:
	_b = blocks
	var city := m == 3378
	_colour = Color("14736c") if city else Color("23509b")
	_trim = Color("e4b035") if city else Color("ef6736")
	# The boulevard has a parallel service lane. Leave its full width open.
	var verge := -7.25 if city else -8.38
	var apron := PackedVector3Array()
	for x: float in [-26, -18, 0, 18, 26]:
		var y := (0.004 * x - 0.14) if city else (0.0014 * x - 0.075)
		var back := 10.7 - maxf(0, absf(x) - 18) * 0.60
		apron.append(Vector3(x, y, verge))
		apron.append(Vector3(x * 0.84, 0, -5.8))
		apron.append(Vector3(x * 0.84, 0, 5.8))
		apron.append(Vector3(x * 0.84, 0.32 if city else 0.0, back))
	var pavement := PackedVector3Array()
	for j in 3:
		for i in range(0, apron.size(), 4):
			pavement.append(apron[i + j + 1])
			pavement.append(apron[i + j])
		RoadCrossings.pave(tile, site, pavement, "Forecourt%d" % j)
		pavement.clear()
	_b.frame = site
	_b.box(0, -0.51, 10.58, 30, 1.75 if city else 1.14, 0.32, ALLOY, "stone")
	_b.box(0, 0.00, -6.16, 16.4, 0.25, 1.03, WHITE, "island")
	_b.box(0, 0.12, -6.16, 15.9, 0.06, 0.76, INK, "island")
	_b.solid(Vector3(0, 0.025, -6.16), Vector3(15.8, 0.20, 0.89))
	_b.box(0, 4.47, 0, 11.6, 0.26, 12.9, WHITE, "coping")
	_b.box(0, 4.82, 0, 11.69, 0.54, 13, _colour, "coping")
	_b.box(0, 4.56, 0, 11.72, 0.08, 13.04, _trim, "coping")
	for z in [-4, 0, 4]:
		for x in [-3, 0, 3]:
			_b.box(x, 4.33, z, 1.3, 0.045, 0.31, LAMP)
	for z: float in [-2.95, 2.95]:
		_b.box(0, 0.05, z, 5.6, 0.17, 1.22, ALLOY, "island")
		_b.solid(Vector3(0, 0.95, z), Vector3(3.2, 1.9, 0.77))
		_b.box(0, 2.21, z, 0.74, 4.4, 0.56, WHITE, "coping")
		_b.box(0, 3.40, z, 0.76, 0.59, 0.58, _colour, "coping")
		for x: float in [-2.3, 2.3]:
			_b.post(x, 0.51, z, 0.15, 0.92, _trim)
			_b.post(x, 0.69, z, 0.154, 0.14, WHITE)
		for side in [-1, 1]:
			_b.box(side * 4.2, 0.012, z, 2.63, 0.018, 0.12, WHITE)
			_b.box(side * 2.94, 0.012, z, 0.11, 0.018, 1.4, WHITE)
	for p: Vector2 in PUMPS:
		_pump(p.x, p.y)
	_b.frame = site.rotated_local(Vector3.UP, PI)
	_b.sign("CARBURANTS", 0, 4.84, 6.51, 6.4, 0.39)
	_b.frame = site.rotated_local(Vector3.UP, -PI * 0.5)
	_b.sign("24 / 24", 0, 4.84, 5.86, 4, 0.39)
	_totem()
	_b.frame = site.translated_local(Vector3(3.5, 0, 8.36)).rotated_local(Vector3.UP, PI)
	_shop()
	_b.frame = site


func _pump(x: float, z: float) -> void:
	_b.box(x, 0.64, z, 1.04, 1.0, 0.54, _colour, "coping")
	_b.box(x, 1.46, z, 1.08, 0.74, 0.63, WHITE, "coping")
	_b.box(x, 1.86, z, 1.12, 0.12, 0.66, _trim)
	for side in [-1, 1]:
		_b.box(x, 1.5, z + side * 0.32, 0.81, 0.41, 0.032, INK)
		_b.box(x, 1.55, z + side * 0.34, 0.43, 0.14, 0.016, Color("a5c4ba"))
		for j in 3:
			var u := x + (j - 1) * 0.29
			_b.box(u, 0.74, z + side * 0.30, 0.068, 0.87, 0.058, INK)
			_b.box(u, 1.02, z + side * 0.33, 0.14, 0.27, 0.12, NOZZLES[j], "trim", -side * 0.27)


func _totem() -> void:
	_b.box(-6.15, 2.85, 6.0, 1.56, 5.7, 0.46, _colour, "coping")
	_b.box(-6.15, 4.83, 6.0, 1.58, 0.14, 0.48, _trim)
	_b.sign("24 / 24", -6.15, 5.31, 6.25, 1.32, 0.34)
	for i in 3:
		var y := 4.27 - i * 1.06
		_b.box(-6.15, y, 6.24, 1.43, 0.97, 0.05, INK)
		_b.box(-6.74, y, 6.28, 0.14, 0.88, 0.05, NOZZLES[i])
		_b.sign(LABELS[i + 2], -6.05, y + 0.25, 6.29, 1.04, 0.20)
		_b.sign(LABELS[i + 6], -6.05, y - 0.14, 6.29, 1.08, 0.38)


func _shop() -> void:
	_b.box(0, 1.50, 0, 10.7, 3.46, 3.84, WHITE, "stone")
	_b.solid(Vector3(0, 1.50, 0), Vector3(10.7, 3.46, 3.84))
	_b.box(0, 3.40, 0, 11.2, 0.51, 4.52, _colour, "coping")
	_b.sign("BOUTIQUE", 0, 3.41, 2.27, 4, 0.32)
	for i in range(-2, 3):
		_b.box(i * 2.0, 1.55, 1.94, 1.98, 2.79, 0.1, INK)
		_b.box(i * 2.0, 1.55, 2.00, 1.86, 2.67, 0.085, Color("7898a2"), "glass")
		_b.box(i * 2.0, 1.01, 2.05, 1.94, 0.16, 0.029, _trim)
