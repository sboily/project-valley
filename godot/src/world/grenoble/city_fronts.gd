class_name CityFronts
extends RefCounted
## Grenoble's rendered and cut-stone fronts. Bay and storey sizes come from the wall behind them.

const SHADES := [Color("c38b65"), Color("947458"), Color("a99d87"), Color("d4b28a"), Color("a38172"), Color("909890"), Color("cfb58c")]
const WOOD := [Color("345950"), Color("6b3530"), Color("334958"), Color("786b58"), Color("445a68"), Color("684c3d")]
const PAINT := [Color("882f20"), Color("183e3c"), Color("1e3c56"), Color("894b23"), Color("604044"), Color("334b44")]
const IRON := StreetBlocks.IRON
const STONE := StreetBlocks.STONE
const IVORY := StreetBlocks.IVORY
var kind: String
var _b: StreetBlocks


func _init(blocks: StreetBlocks) -> void:
	_b = blocks


func draw(frame: Transform3D, middle: Vector3, width: float, bays: int, floors: int, storey: float, entrance: bool, metres: float) -> void:
	_b.frame = frame
	var seed := absi(roundi(frame.origin.y * 19.0 + floors * 83.0 + middle.x * 0.6 + middle.z * 0.5))
	var stone: Color = SHADES[seed % SHADES.size()]
	var trim: Color = WOOD[seed % WOOD.size()]
	var half := width * 0.5
	var height := storey * floors
	var bay := width / bays
	var close := metres < 525.0
	var curved := seed % 4 == 0 and bay > 2.36
	# String courses, deep eaves, edge piers and zinc downpipes.
	_b.box(half, height - 0.18, 0.08, width, 0.32, 0.28, stone, "stone")
	_b.box(half, height + 0.02, 0.19, width, 0.13, 0.46, IVORY, "stone")
	_b.box(half, storey, 0.15, width, 0.22, 0.37, STONE, "stone")
	_b.box(half, 0.24, 0.025, width, 0.9, 0.10, stone.darkened(0.25), "stone")
	for x: float in [0.18, width - 0.18]:
		_b.box(x, height / 2, 0.05, 0.32, height, 0.14, stone, "stone")
	if width > 4:
		_b.post(0.34, height / 2, 0.19, 0.105, height, Color("676666"))
	if width > 8:
		_b.box(half, height + 0.5, -2.0, 1.3, 1.5, 0.8, stone, "stone")
		_b.box(half, height + 1.3, -2.0, 1.5, 0.16, 1.0, IRON)
	for floor_number in range(1, floors):
		var y := floor_number * storey
		var gallery := (floor_number == 2 or floor_number == floors - 1 and seed % 3 != 1) and width > 4
		if gallery and curved:
			for j in range(seed % 2, bays, 2):
				_bow((j + 0.5) * bay, y, minf(3.0, bay * 0.95), trim, true)
		elif gallery:
			_balcony(half, y, width - 0.38, close)
		elif floor_number > 1:
			_b.box(half, y, 0.04, width, 0.13, 0.14, stone, "stone")
		if not close and floor_number % 2 == 0:
			continue
		for j in bays:
			var x := (j + 0.5) * bay
			if close:
				_b.box(x, y + storey * 0.85, 0.095, 1.66, 0.11, 0.23, STONE, "stone")
				_b.box(x, y + storey * 0.17, 0.09, 1.53, 0.10, 0.24, IVORY, "stone")
			if (seed + j + floor_number * 3) % 5 < 2 and bay > 2.45:
				for side: int in [-1, 1]:
					_b.box(x + side * 0.96, y + storey * 0.51, 0.07, 0.43, storey * 0.62, 0.104, trim)
			if not gallery and (seed + j * 13 + floor_number * 3) % 11 == 2:
				_window_box(x, y + storey * 0.17)
			elif not gallery and close and (j + seed) % 4 == 2 and floor_number % 2 == 1:
				_balcony(x, y + 0.05, 1.96, false)
	if middle.x < -10 and middle.x > -20 and middle.z > 37 and middle.z < 41:
		_b.box(1.22, storey + 0.68, 0.15, 2.0, 0.58, 0.07, IVORY)
		_b.box(1.22, storey + 0.68, 0.195, 1.95, 0.53, 0.04, Color("23405f"))
		_b.sign("GRENOBLE", 1.22, storey + 0.80, 0.22, 1.35, 0.105)
		_b.sign("COURS  LAFONTAINE", 1.22, storey + 0.59, 0.22, 1.73, 0.18)
	if entrance:
		_door(half, storey, stone, trim)
	elif bays >= 2 and metres < 1500.0:
		var school := middle.z > 54.0 and middle.x > -49 and middle.x < 60
		if school:
			_colonnade(bay, bays, storey)
		else:
			var count := ceili(width / 19.0)
			for i in count:
				var shop := 2 + (seed + i * 7) % (Grenoble.SHOPS.size() - 2)
				if middle.x > -21 and middle.x < 8 and middle.z > 34 and middle.z < 42:
					shop = 0 if middle.x < -5 else 1
				_shop(width * (i + 0.5) / count, width / count, storey, shop, seed + i, close)


func _balcony(x: float, y: float, width: float, detailed: bool) -> void:
	_b.box(x, y, 0.39, width, 0.17, 0.91, IVORY, "coping" if width < 3.0 else "stone")
	_b.box(x, y + 1.03, 0.78, width, 0.066, 0.08, IRON)
	_b.box(x, y + 0.22, 0.78, width, 0.055, 0.055, IRON)
	var n := ceili(width / (0.18 if detailed else 0.34))
	for j in n + 1:
		_b.box(x + width * (float(j) / n - 0.5), y + 0.54, 0.78, 0.028, 0.91, 0.038, IRON)
	for side: int in [-1, 1]:
		_b.box(x + side * width * 0.5, y + 1.03, 0.4, 0.065, 0.065, 0.8, IRON)
		_b.box(x + side * width * 0.4, y - 0.17, 0.29, 0.19, 0.29, 0.55, STONE, "stone")


func _door(x: float, height: float, stone: Color, trim: Color) -> void:
	_b.box(x, 1.14, 0.12, 1.48, 2.42, 0.15, trim)
	_b.box(x, 1.35, 0.21, 0.055, 2.14, 0.04, IRON)
	for side: int in [-1, 1]:
		_b.box(x + side * 0.84, 1.18, 0.12, 0.19, 2.57, 0.28, stone, "stone")
		_b.box(x + side * 0.37, 1.54, 0.205, 0.5, 1.18, 0.04, Color("253234"))
	_b.box(x, 2.49, 0.17, 2.15, 0.22, 0.52, IVORY, "stone")
	_b.box(x, height - 0.22, 0.13, 0.29, 0.29, 0.29, STONE)


func _colonnade(bay: float, bays: int, height: float) -> void:
	for i in bays:
		var x := (i + 0.5) * bay
		_b.box(x, height * 0.46, 0.09, bay - 0.18, height + 0.6, 0.24, Color("958373"), "stone")
		_b.box(x, height * 0.45, 0.22, bay * 0.62, height * 0.68, 0.08, Color("354149"))
		_b.box(x, height * 0.45, 0.28, 0.08, height * 0.72, 0.08, STONE)
		_b.box(x, height * 0.62, 0.28, bay * 0.64, 0.065, 0.06, STONE)


func _shop(x: float, width: float, height: float, shop: int, seed: int, close: bool) -> void:
	var paint: Color = PAINT[shop % PAINT.size()]
	var h := minf(3.2, height)
	var glass := h - 0.82
	_b.box(x, h / 2 - 0.38, 0.11, width - 0.1, h + 0.72, 0.28, paint)
	var panes := maxi(3, roundi(width / 1.55))
	var step := (width - 0.52) / panes
	for j in panes:
		var centre := x + (j - (panes - 1) * 0.5) * step
		var sill := 0.1 if j == 1 else 0.46
		_b.box(centre, (glass + sill) / 2, 0.26, step - 0.12, glass - sill, 0.06, Color(0.25 + 0.18 * (seed % 4), 0.28 + 0.23 * (seed % 3), 1.0), "glass")
		_b.box(centre, glass - 0.38, 0.31, step, 0.05, 0.055, paint)
		if close:
			_b.box(centre, sill, 0.31, step, 0.07, 0.14, STONE)
			_b.box(centre, 1.22, 0.31, 0.039, 1.64, 0.055, paint)
	_b.box(x, h - 0.42, 0.28, width, 0.66, 0.25, paint)
	_b.box(x, h - 0.09, 0.38, width, 0.06, 0.16, Color("d8b576"))
	if close or seed % 3 == 1:
		_b.sign(Grenoble.SHOPS[shop], x, h - 0.41, 0.414, width - 1.4, 0.36)
	if (seed % 3 != 0 or shop == 0) and width > 5.0 and (close or seed % 3 == 1):
		var canvas := Color("a63d27") if shop == 0 else paint
		var awning := maxf(h - 0.82, 2.30)
		var stripes := maxi(3, roundi((width - 0.6) / 0.35))
		var stripe := (width - 0.6) / stripes
		for j in stripes:
			var s := x + (j - (stripes - 1) / 2.0) * stripe
			var colour := canvas if j % 2 == 0 or shop % 2 == 1 else IVORY
			_b.box(s, awning, 0.93, stripe, 0.05, 1.39, colour, "trim", 0.27)
			_b.box(s, awning - 0.23, 1.59, stripe, 0.16, 0.048, colour)


## Apartment blocks beside the avenues, workshops along the A480, then smaller houses in the valley.
## Leave the existing doors and gables of the scenery in place.
func outskirts(frame: Transform3D, middle: Vector3, width: float, bays: int, floors: int, storey: float, door: bool, metres: float, distance: float) -> void:
	_b.frame = frame
	var seed := absi(roundi(middle.x * 2.71 + middle.z * 1.53 + floors * 51))
	var trim: Color = WOOD[seed % WOOD.size()]
	var stone: Color = SHADES[seed % SHADES.size()]
	var half := width * 0.5
	var height := storey * floors
	var bay := width / bays
	var house := kind == "facade_house"
	var works := metres > 4700 and metres < 6800 and not house
	var flats := not house and floors > 2
	var near := distance < 30.0
	# Eaves with a shadow gap, rainwater pipes and a darker plinth.
	_b.box(half, height - 0.18, 0.07, width, 0.21, 0.21, trim if house else stone, "stone")
	_b.box(half, height - 0.055, 0.14, width, 0.094, 0.36, IRON if house else IVORY, "stone")
	if not door:
		_b.box(half, 0.05, 0.028, width, 0.68, 0.085, stone.darkened(0.25), "stone")
	if width > 3.8:
		var pipe := 0.17 if seed % 2 else width - 0.17
		_b.post(pipe, height * 0.5 - 0.13, 0.105, 0.13, height, Color("676562"))
		if near:
			_b.post(pipe, 0.54, 0.105, 0.172, 1.29, IRON)
	if works:
		_workshop(width, height, storey, bays, trim, door)
		return
	if door and near and width > 1.85:
		_b.box(half, 2.56, 0.41, minf(width, 2.42), 0.105, 1.16, trim, "bow", 0.16)
		for side: int in [-1, 1]:
			_b.box(half + side * 0.78, 2.32, 0.29, 0.06, 0.08, 0.72, IRON, "trim", -0.56)
	if flats and width > 6:
		_b.box(half, height + 0.21, -0.1, width, 0.5, 0.32, stone, "stone")
		_b.box(half, height + 0.48, -0.1, width, 0.088, 0.56, IVORY)
		for j in range(1, bays, 3 + seed % 3):
			_b.box(bay * j, height * 0.5, 0.108, 0.48, height, 0.26, trim if seed % 3 == 0 else stone, "stone")
	for level in floors:
		var y := level * storey
		if level > 0 and not house and (level % 2 == 0 or seed % 3 == 0):
			_b.box(half, y, 0.065, width, 0.155, 0.24, stone, "stone")
		if level == 0 and door:
			continue
		for j in bays:
			var x := bay * (j + 0.5)
			var n := seed + level * 17 + j * 7
			if flats and level > 0 and bay > 2.45 and bays > 1 and (j + seed) % 3 == 0:
				if seed % 3 != 1:
					_bow(x, y, minf(3.2, bay * 0.94), trim, near)
				else:
					_b.box(x, y, 0.40, bay * 0.94, 0.23, 1.02, IVORY, "coping")
					_b.box(x, y + 0.56, 0.80, bay * 0.90, 0.85, 0.12, stone, "stone")
					_b.box(x, y + 1.03, 0.80, bay * 0.91, 0.07, 0.15, IRON)
			if not near:
				continue
			var sill := y + storey * (0.25 if house else 0.16)
			_b.box(x, sill, 0.084, bay * 0.57, 0.11, 0.24, STONE, "stone")
			if house and bay > 2.6:
				_b.box(x, y + storey * 0.83, 0.054, bay * 0.59, 0.14, 0.19, trim)
				for side: int in [-1, 1]:
					var swing := (0.38 if n % 5 == 0 else 0.06) * side
					var at := Vector3(x + side * bay * 0.321, y + storey * 0.54, 0.087 + absf(swing) * 0.21)
					var panel := Basis(Vector3.UP, swing).scaled_local(Vector3(bay * 0.164, storey * 0.55, 0.094))
					_b.place("trim", Transform3D(panel, at), trim.srgb_to_linear())
				if n % 4 == 0 and distance > 5.5:
					_window_box(x, sill)


func _workshop(width: float, height: float, storey: float, bays: int, trim: Color, door: bool) -> void:
	_b.box(width * 0.5, height - 0.34, 0.15, width, 0.64, 0.36, trim)
	_b.box(width * 0.5, height + 0.08, 0.15, width, 0.18, 0.43, IRON)
	for i in range(0, bays, 2):
		_b.box(i * width / bays + 0.15, height * 0.5, 0.11, 0.26, height, 0.32, trim)
	if width > 7 and not door:
		_b.box(width * 0.5, storey - 0.24, 0.48, width * 0.91, 0.16, 1.1, IRON, "trim", 0.10)
		for i in range(1, bays, 2):
			_b.box(i * width / bays, storey - 0.38, 0.78, 0.082, 0.32, 0.12, trim)


func _bow(x: float, y: float, width: float, paint: Color, detailed: bool) -> void:
	_b.box(x, y, 0.39, width, 0.18, 1.19, IVORY, "bow")
	_b.box(x, y + 0.40, 0.39, width * 0.95, 0.66, 1.095, paint, "rim")
	_b.box(x, y + 1.01, 0.39, width * 0.965, 0.058, 1.12, IRON, "rim")
	for side: int in [-1, 1]:
		_b.post(x + side * width * 0.185, y + 0.85, 0.91, 0.058, 0.34, IRON)
		if detailed:
			_b.post(x + side * width * 0.46, y + 0.85, 0.48, 0.056, 0.34, IRON)
	if detailed:
		_b.post(x, y + 0.85, 0.91, 0.055, 0.34, IRON)


func _window_box(x: float, sill: float) -> void:
	_b.box(x, sill + 0.14, 0.23, 1.12, 0.24, 0.37, Color("9b5335"), "coping")
	for i in [-1, 0, 1]:
		var tuft := Transform3D(Basis.IDENTITY.scaled(Vector3(0.48, 0.36, 0.51)), Vector3(x + 0.32 * i, sill + 0.23, 0.21))
		_b.place("bush", tuft, Color(0.73, 0.76, 0.56, 0.17))
