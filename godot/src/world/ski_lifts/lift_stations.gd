class_name LiftStations
## The two ends of a ski lift: a long cover over the machinery, or a wheel at the top of a mast. In each, +z points away
## from the line, which comes in from -z.

const UNDER := 1.3  ## the covers begin this far under the cable (m)
const MOUTH := 1.5  ## room on each side of the cables, where the cabins come in (m)
const BURIED := 1.5  ## m
const ARCH := 8  ## facets on each side of a vault
const RIB := 1.1  ## between two folds of the metal of a vault (m)
const FRAME := 0.28  ## around the glazed ends (m)
const BAY := 5.0  ## between two posts of a hall (m)
const WINDOWS := Vector2(1.5, 3.4)  ## height of a row, and from one to the next (m)
const HUT := Vector3(2.4, 2.5, 2.6)  ## for the operator (m)
const HUT_ASIDE := 3.4  ## m


static func add(shapes: PaintedShapes, station: Dictionary, gauge: float, small: bool) -> void:
	var at := Transform3D(Basis(Vector3.UP, station.turn), Vector3(station.place[0], station.place[1], station.place[2]))
	var colour := Color(station.colour[0], station.colour[1], station.colour[2])
	var size := Vector3(station.size[0], station.size[1], station.size[2])
	match station.style:
		"none":
			pass
		"drive", "wheel":
			_open(shapes, at, colour, gauge, station.cable, small, station.style == "drive")
		_:
			_covered(shapes, at, colour, size, station, gauge)


static func _open(shapes: PaintedShapes, at: Transform3D, colour: Color, gauge: float, cable: float, small: bool, motor: bool) -> void:
	var wide := 0.4 if small else 0.75
	shapes.steel().box(at * Vector3(0, (cable - BURIED) / 2, 0), Vector3(wide, cable + BURIED, wide), at.basis)
	shapes.use(Color(0.7, 0.71, 0.7), 0.1, 0.5)
	shapes.wheel(at * Vector3(0, cable, 0), gauge / 2)
	if motor:
		var house := Vector3(1.3, 0.8, 1.7) if small else Vector3(2.3, 1.5, 3.4)
		shapes.use(colour, 0.0, 0.45).box(at * Vector3(0, cable + 0.35 + house.y / 2, 0), house, at.basis)
	var hut := at * Vector3(gauge / 2 + HUT_ASIDE, HUT.y / 2 - 0.4, 0)
	shapes.use(PaintedShapes.WOOD, 0.0, 0.8).box(hut, HUT + Vector3(0, 0.8, 0), at.basis)
	shapes.glass().box(hut + Vector3.UP * 0.6, Vector3(HUT.x + 0.04, 0.8, HUT.z * 0.7), at.basis)
	shapes.use(PaintedShapes.DARK, 0.0, 0.7).box(hut + Vector3.UP * (HUT.y / 2 + 0.46), Vector3(HUT.x + 0.7, 0.12, HUT.z + 0.7), at.basis)


## station: see build.py of the workshop. The buildings of the scenery stand inside.
static func _covered(shapes: PaintedShapes, at: Transform3D, colour: Color, size: Vector3, station: Dictionary, gauge: float) -> void:
	var cable: float = station.cable
	var bottom := maxf(cable - UNDER, 1.0)
	var half := size.x / 2
	var hall: bool = station.style == "hall"
	# what is under the cover: open, in the shade
	var foot: float = -float(station.depth) - BURIED
	shapes.use(PaintedShapes.CONCRETE, 0.0, 0.85).box(at * Vector3(0, (foot + 0.5) / 2, 0), Vector3(size.x, 0.5 - foot, size.z), at.basis)
	if hall:
		shapes.use(colour * 0.75, 0.0, 0.7)
	else:
		shapes.use(PaintedShapes.DARK, 0.0, 0.8)
	shapes.box(at * Vector3(0, (bottom + 0.5) / 2, 0), Vector3(size.x - 0.04, bottom - 0.5, size.z - 0.04), at.basis)
	var profile := _profile(station.style, half, bottom, size.y, cable)
	for k in profile.size() - 1:
		var from: Array = profile[k]
		var to: Array = profile[k + 1]
		if from[2]:
			shapes.glass()
		else:
			shapes.use(colour, 0.25, 0.42)
		var z := size.z / 2
		# right side, then the left one
		shapes.polygon([at * Vector3(from[0], from[1], z), at * Vector3(from[0], from[1], -z), at * Vector3(to[0], to[1], -z), at * Vector3(to[0], to[1], z)])
		shapes.polygon([at * Vector3(-from[0], from[1], -z), at * Vector3(-from[0], from[1], z), at * Vector3(-to[0], to[1], z), at * Vector3(-to[0], to[1], -z)])
	_ends(shapes, at, colour, size, profile, station.has("trim"))
	if station.has("trim"):
		_frame(shapes.use(Color(station.trim[0], station.trim[1], station.trim[2]), 0.1, 0.4), at, size, profile)
		_fold(shapes.use(colour * 0.8, 0.25, 0.42), at, size, profile)
	if station.style in ["hall", "glazed"]:
		shapes.glass()
		for band in _bands(size.y, cable):
			shapes.box(at * Vector3(0, (band.x + band.y) / 2, size.z / 2), Vector3(size.x - 0.8, band.y - band.x, 0.08), at.basis)
		_posts(shapes, at, colour, size, 0.3 if hall else 0.16)
	var wide := minf(gauge + MOUTH * 2, size.x - 0.6)
	var top := minf(cable + 0.9, size.y - 0.4)
	var low := 0.6 if hall else bottom - 0.05
	shapes.use(PaintedShapes.DARK * 0.6, 0.0, 0.9)
	shapes.box(at * Vector3(0, (top + low) / 2, -size.z / 2), Vector3(wide, top - low, 0.12), at.basis)


## Right half of the cross-section, from the bottom to the ridge: x, y, whether it is glazed up to the next point.
static func _profile(style: String, half: float, bottom: float, top: float, cable: float) -> Array[Array]:
	var points: Array[Array] = [[half, bottom, false]]
	match style:
		"vault":
			for k in range(1, ARCH + 1):
				var angle := PI / 2 * k / ARCH
				points.append([half * pow(cos(angle), 0.5) if k < ARCH else 0.0, bottom + (top - bottom) * pow(sin(angle), 0.9), k == 1])
		"gable":
			var eave := clampf(top - half * 0.3, bottom + 1.2, top - 0.5)
			points.append([half, eave, false])
			points.append([0.0, top, false])
		_:
			for band in _bands(top, cable):
				points.append([half, band.x, true])
				points.append([half, band.y, false])
			points.append([half, top - 0.45, false])
			points.append([half - 0.6, top, false])
			points.append([0.0, top + 0.05, false])
	return points


## Rows of windows, one above the other: bottom and top of each.
static func _bands(top: float, cable: float) -> Array[Vector2]:
	var bands: Array[Vector2] = []
	var sill := minf(cable - 0.2, top - 2.2)
	while sill < top - 2.1:
		bands.append(Vector2(sill, sill + WINDOWS.x))
		sill += WINDOWS.y
	return bands


static func _ends(shapes: PaintedShapes, at: Transform3D, colour: Color, size: Vector3, profile: Array[Array], glazed: bool) -> void:
	var right: PackedVector3Array = []
	var left: PackedVector3Array = []
	for point in profile:
		right.append(Vector3(point[0], point[1], 0))
		left.append(Vector3(-point[0], point[1], 0))
	left.reverse()
	var outline := right + left.slice(1)
	if glazed:
		shapes.glass()
	else:
		shapes.use(colour * 0.92, 0.25, 0.45)
	var z := Vector3(0, 0, size.z / 2)
	var near: PackedVector3Array = []
	var far: PackedVector3Array = []
	for point in outline:
		near.append(at * (point - z))
		far.append(at * (point + z))
	near.reverse()
	shapes.polygon(far)
	shapes.polygon(near)


## Frames around both ends, with their bars, and a band along each side.
static func _frame(shapes: PaintedShapes, at: Transform3D, size: Vector3, profile: Array[Array]) -> void:
	for side: float in [-1.0, 1.0]:
		for end: float in [-0.5, 0.5]:
			var arch: PackedVector3Array = []
			for point in profile:
				arch.append(at * Vector3(side * point[0], point[1], end * size.z))
			shapes.rod(arch, FRAME)
			shapes.rod([at * Vector3(0, profile[0][1], end * size.z), arch[2]], FRAME * 0.5)
		var edge := Vector3(side * profile[2][0], profile[2][1], 0)
		shapes.box(at * edge, Vector3(FRAME, FRAME * 2.2, size.z), at.basis)
	for end: float in [-0.5, 0.5]:
		shapes.rod([at * Vector3(-size.x / 2, profile[0][1], end * size.z), at * Vector3(size.x / 2, profile[0][1], end * size.z)], FRAME)
		shapes.rod([at * Vector3(0, profile[0][1], end * size.z), at * Vector3(0, size.y, end * size.z)], FRAME * 0.5)


## The metal of the vault is folded: one rib after another, above the band.
static func _fold(shapes: PaintedShapes, at: Transform3D, size: Vector3, profile: Array[Array]) -> void:
	for k in range(1, int(size.z / RIB)):
		var z := k * RIB - size.z / 2
		for side: float in [-1.0, 1.0]:
			var rib: PackedVector3Array = []
			for point in profile.slice(2):
				rib.append(at * Vector3(side * point[0], point[1], z))
			shapes.rod(rib, 0.07, 3)


## Posts all around, which break up its walls.
static func _posts(shapes: PaintedShapes, at: Transform3D, colour: Color, size: Vector3, thickness: float) -> void:
	shapes.use(colour * 0.45, 0.2, 0.5)
	var tall := size.y - 0.5
	for across: bool in [false, true]:
		var wide := size.x if across else size.z
		var bays := roundi(wide / BAY)
		for k in bays + 1:
			var along := (float(k) / bays - 0.5) * wide
			for side: float in [-0.5, 0.5]:
				var foot := Vector3(along, 0, side * size.z) if across else Vector3(side * size.x, 0, along)
				shapes.box(at * (foot + Vector3.UP * tall / 2), Vector3(thickness, tall, thickness), at.basis)
