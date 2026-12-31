extends RefCounted
## Briançon terminus and the single track towards Gap. The coordinates are metres east, altitude
## at the rail head and metres south, from the IGN rail survey and the aerial view of the sidings.
## Break long runs up by tile, keeping sleepers, ballast and rail joints in the same frame.

const STEEL := Color("928d85")
const WEB := Color("635047")
const BALLAST := Color("786f65")
const SLEEPERS := [Color("67544b"), Color("786154"), Color("594b45"), Color("67564f")]
const IRON := Color("29363b")
const RED := Color("b82e24")
const WHITE := Color("efece1")
const RAIL_OFFSET := (1.435 + 0.07) / 2  # track gauge plus one rail head
const PLATFORMS := [-17.3, -33.55]
const TRACKS := [-22.97, -27.77, -39.22, -44.02]
const NORTH_END := 45.5
const SOUTH_END := -83.5
const PLATFORM_HEIGHT := 0.78
const END := Vector3(49791.2, 1204.44, 14784.4)
const CROSSING := Vector3(49816.9, 1203.55, 14871.94)
const TURNOUT := Vector3(49823.9, 1203.81, 14940.2)
const THROAT := Vector3(49615.4, 1204.13, 15589.4)
const UNDERPASS := Vector3(49424, 1202.74, 15956.2)
const LINE := [
	END, Vector3(49802.3, 1204.03, 14823), Vector3(49810.8, 1203.85, 14849),
	Vector3(49814, 1203.69, 14861.1), CROSSING, Vector3(49819.9, 1203.72, 14883.1),
	Vector3(49822.2, 1203.83, 14897.2), Vector3(49823.8, 1203.82, 14918.1), TURNOUT,
	Vector3(49823.7, 1203.84, 14970.2), Vector3(49822.8, 1203.93, 15006.2),
	Vector3(49819.1, 1204.11, 15031.1), Vector3(49808.1, 1204.23, 15072.4),
	Vector3(49793.1, 1204.245, 15134.2),
]
const SOUTH := [
	Vector3(49714, 1204.43, 15336.3), Vector3(49690, 1204.42, 15398.4),
	Vector3(49656.8, 1204.35, 15482.7), Vector3(49640.7, 1204.31, 15530.6),
	Vector3(49627.2, 1204.21, 15566.5), THROAT, Vector3(49603.3, 1204.04, 15613.5),
	Vector3(49571, 1203.99, 15676.9), Vector3(49525.1, 1204.01, 15762.6),
	Vector3(49482.7, 1203.51, 15842.3), Vector3(49441.1, 1202.82, 15922.6),
	UNDERPASS, Vector3(49391.4, 1202.98, 16018.3),
	Vector3(49369.4, 1203.74, 16060.7), Vector3(49322, 1204.74, 16153.8),
	Vector3(49293.7, 1204.94, 16207.6), Vector3(49241.9, 1205.92, 16309.2),
	Vector3(49222, 1205.68, 16345.2), Vector3(49187.6, 1204.26, 16407.2),
	Vector3(49168.4, 1203.11, 16442.5), Vector3(49125.9, 1200.84, 16518.7),
	Vector3(49084.1, 1199.92, 16597.8), Vector3(49029.1, 1199.24, 16702.7),
	Vector3(48989.4, 1199.87, 16766.3), Vector3(48940.1, 1200.08, 16827),
	Vector3(48878.5, 1196.17, 16882.8), Vector3(48787.7, 1193.39, 16957.5),
	Vector3(48686.2, 1191.52, 17042.7), Vector3(48570.2, 1188.78, 17138),
	Vector3(48359.4, 1183.95, 17313.8), Vector3(48030.3, 1179.92, 17586.1),
]
const SIDING := [
	TURNOUT, Vector3(49820.1, 1203.86, 14956.3), Vector3(49806.5, 1203.95, 14990.5),
	Vector3(49790.2, 1204.05, 15014.1), Vector3(49762.6, 1204.22, 15046.2),
	Vector3(49718.2, 1204.28, 15084),
]


## The laser survey includes young trees on the former sidings. Reserve the yard and
## the single track on either side of the road before the tile workers plant anything.
static func clear_yard(world: World, station: Transform3D, clearings: Dictionary) -> void:
	var yard: Array[Rect2] = [Rect2(-106, -47, 192, 27), Rect2(86, -90, 73, 33)]
	var cell := Scenery.cell_at(station.origin)
	var corner := Vector3(cell.x, 0, -cell.y) * Scenery.TILE
	if world.scenery.names.has(cell):
		clearings.get_or_add(world.scenery.names[cell], []).append(Clearing.new(station.translated(-corner), yard))
	for ends: Array in [[END, CROSSING], [CROSSING, LINE[6]], [LINE[6], TURNOUT]]:
		var a: Vector3 = ends[0]
		var b: Vector3 = ends[1]
		var along := (b - a).slide(Vector3.UP).normalized()
		var strip: Array[Rect2] = [Rect2(-2.2, 0, 4.4, a.distance_to(b))]
		for tile: Vector2i in {Scenery.cell_at(a): true, Scenery.cell_at(b): true}:
			if not world.scenery.names.has(tile):
				continue
			corner = Vector3(tile.x, 0, -tile.y) * Scenery.TILE
			var track := Transform3D(Basis(Vector3.UP.cross(along), Vector3.UP, along), a - corner)
			clearings.get_or_add(world.scenery.names[tile], []).append(Clearing.new(track, strip))


static func lay(station: Transform3D, add: Callable) -> void:
	var north: Array[Vector3] = []
	var south: Array[Vector3] = []
	# A short straight beyond each platform keeps the curves tangent to the rails at the joint.
	var lead := station.basis.x * 5
	for track in TRACKS:
		north.append(station * Vector3(NORTH_END, PLATFORM_HEIGHT + 0.115, track))
		south.append(station * Vector3(SOUTH_END, PLATFORM_HEIGHT + 0.115, track))
	_run(LINE + [north[0] + lead, north[0]], add)
	_run(SIDING, add)
	_run([LINE[9], Vector3(49816.1, 1203.97, 15005), Vector3(49803, 1204.16, 15066), north[1] + lead, north[1]], add)
	_run([SIDING[3], Vector3(49776.1, 1204.14, 15045), Vector3(49771, 1204.22, 15122), north[2] + lead, north[2]], add)
	_run([SIDING[4], Vector3(49751, 1204.21, 15094), Vector3(49759, 1204.24, 15143), north[3] + lead, north[3]], add)
	_run([south[0], south[0] - lead] + SOUTH, add)
	_run([south[1], south[1] - lead, Vector3(49684.7, 1204.42, 15398), Vector3(49648.3, 1204.35, 15498), SOUTH[3]], add)
	_run([south[2], south[2] - lead, Vector3(49676.4, 1204.42, 15398), Vector3(49640, 1204.32, 15501), THROAT], add)
	_run([south[3], south[3] - lead, Vector3(49671, 1204.43, 15396), Vector3(49645, 1204.37, 15466), Vector3(49640, 1204.32, 15501)], add)
	add.call(END, (LINE[1] - END).slide(Vector3.UP).normalized(), "buffer", [])
	add.call(SIDING[-1], (SIDING[-2] - SIDING[-1]).slide(Vector3.UP).normalized(), "buffer", [])
	add.call(UNDERPASS, Vector3(-0.455, 0, 0.89).normalized(), "underpass", [])
	add.call(CROSSING, Vector3(0.26, 0, 0.966).normalized(), "crossing", [])


static func _run(points: Array, add: Callable) -> void:
	var line := Curve3D.new()
	line.bake_interval = 0.8
	for i in points.size():
		var a: Vector3 = points[maxi(i - 1, 0)]
		var p: Vector3 = points[i]
		var b: Vector3 = points[mini(i + 1, points.size() - 1)]
		var tangent := (b - a).normalized()
		line.add_point(p, -tangent * p.distance_to(a) / 3.0, tangent * p.distance_to(b) / 3.0)
	var length := line.get_baked_length()
	var steps := ceili(length / 3.85)
	var a: Vector3 = points[0]
	for k in steps:
		var b := line.sample_baked(length * (k + 1) / steps)
		var mid := (a + b) * 0.5
		var forward := (b - a).slide(Vector3.UP).normalized()
		var bridge := absf(mid.z - 15605.5) < 10.2 or absf(mid.z - UNDERPASS.z) < 10.5
		var level := mid.distance_to(CROSSING) < 5.3
		var span := a.distance_to(b)
		add.call(mid, forward, "rail", [span, asin((a.y - b.y) / span), bridge, level])
		a = b


static func track(b: StreetBlocks, length: float, pitch: float, bridge: bool, level: bool) -> void:
	b.frame = b.frame.rotated_local(Vector3.RIGHT, pitch)
	var span := length + 0.065
	if not level:
		var bed := b.frame
		b.box(0, -0.51, 0, 3.54, 0.48, span, BALLAST, "stone")
		if not bridge:
			for side in [-1, 1]:
				b.frame = bed.translated_local(Vector3(side * 2.45, -1.02, 0)).rotated_local(Vector3.BACK, -side * 0.58)
				b.box(0, 0, 0, 2.37, 0.39, span, BALLAST, "stone")
			b.frame = bed
			b.box(0, -2.73, 0, 5.23, 4.04, span, Color("7a735d"), "stone")
		else:
			_bridge(b, span)
		for j in 6:
			b.box(0, -0.202, (j - 2.5) * length / 6, 2.62, 0.162, 0.221, SLEEPERS[j % 4])
	for side in [-1, 1]:
		var x: float = side * RAIL_OFFSET
		b.box(x, -0.095, 0, 0.112, 0.11, span, WEB)
		b.box(x, -0.022, 0, 0.07, 0.046, span, STEEL)


static func _bridge(b: StreetBlocks, length: float) -> void:
	b.box(0, -0.85, 0, 5.33, 0.47, length, Color("9e9991"), "stone")
	for side in [-1, 1]:
		b.box(side * 2.32, -0.57, 0, 0.66, 0.5, length, Color("8c8983"), "stone")
		b.box(side * 1.93, -0.96, 0, 0.22, 0.96, length, IRON)
		for y in [-1.4, -0.49]:
			b.box(side * 1.93, y, 0, 0.48, 0.084, length, IRON)
		for j in 2:
			b.post(side * 2.51, 0.19, (j - 0.5) * length / 2, 0.066, 1.12, IRON)
		for y in [0.26, 0.71]:
			b.box(side * 2.51, y, 0, 0.064, 0.069, length, IRON)


## The Maisons Blanches road passes under the line. Leave a footway between each
## abutment and the asphalt, and flare the wing walls back into the banks.
static func underpass(b: StreetBlocks) -> void:
	var site := b.frame
	var masonry := Color("928778")
	var cap := Color("bfb6a3")
	for side: int in [-1, 1]:
		b.frame = site.translated_local(Vector3(0, 0, side * 6.85))
		b.box(0, -3.27, 0, 5.19, 3.94, 7.41, masonry, "stone")
		b.box(0, -1.32, 0, 5.32, 0.56, 7.57, cap, "stone")
		b.solid(Vector3(0, -3.27, 0), Vector3(5.19, 3.94, 7.41))
		for edge: int in [-1, 1]:
			b.frame = site.translated_local(Vector3(edge * 2.4, 0, side * 3.48))
			b.frame = b.frame.rotated_local(Vector3.UP, -edge * side * 0.54)
			for k in 4:
				var top := -1.41 - k * 0.54
				var x := edge * (0.53 + k * 1.06)
				b.box(x, top - 1.94, 0, 1.07, 3.9, 0.68, masonry, "stone")
				b.box(x, top, 0, 1.09, 0.16, 0.78, cap, "stone")
			b.box(edge * 0.44, -2.84, -side * 0.38, 0.36, 1.53, 0.12, WHITE)
			for n in 3:
				b.box(edge * 0.44, -2.33 - n * 0.51, -side * 0.39, 0.37, 0.22, 0.13, RED)
			# One continuous footway, with the same two percent grade as the asphalt.
			b.frame = site.rotated_local(Vector3.BACK, 0.02)
			b.box(edge * 3.64, -4.43, side * 2.45, 7.3, 0.42, 1.48, masonry, "stone")
			b.box(edge * 3.64, -4.28, side * 1.86, 7.3, 0.16, 0.22, cap, "stone")


static func buffer(b: StreetBlocks) -> void:
	for side in [-1, 1]:
		b.box(side * 0.76, 0.43, 0, 0.17, 1.18, 0.15, IRON, "trim", -0.32)
		b.box(side * 0.76, 0.39, 0.33, 0.15, 1.05, 0.12, IRON, "trim", 0.43)
	b.box(0, 0.97, 0, 2.54, 0.32, 0.29, RED)
	b.box(0, 0.98, 0, 1.04, 0.33, 0.31, WHITE)


## A service track, with the barriers raised. The tyres ride on the continuous road collision.
static func crossing(b: StreetBlocks) -> void:
	var site := b.frame
	var rubber := Color("35373a")
	# A low fence and hedge separate the gardens from the siding north of the crossing.
	for j in 17:
		var z := -7.0 - j * 2.15
		var h := 1.12 + 0.23 * sin(1.7 * j)
		b.post(-2.51, 0.32, z, 0.066, 1.49, IRON)
		if j < 16:
			for y in [0.29, 0.93]:
				b.box(-2.51, y, z - 1.075, 0.045, 0.055, 2.18, IRON)
			var shrub := Transform3D(Basis.IDENTITY.scaled(Vector3(2.94, h + 0.66, 2.94)), Vector3(-3.74, -0.35, z))
			b.place("bush", shrub, Color(0.58, 0.67, 0.43, 0.24))
	# Equipment cabinet and the concrete trough along the track towards the station.
	b.box(-2.51, 0.44, 7.94, 0.62, 1.53, 1.03, Color("878987"), "stone")
	b.box(-2.51, 1.24, 7.94, 0.76, 0.086, 1.17, STEEL)
	for j in 2:
		b.box(-2.84, 0.57, 7.7 + 0.49 * j, 0.055, 1.14, 0.46, Color("afb2ac"))
		b.box(-2.88, 0.62, 7.85 + 0.49 * j, 0.046, 0.21, 0.032, IRON)
	for j in 9:
		b.box(-2.04, -0.086, 6.46 + j * 1.26, 0.36, 0.14, 1.235, Color("b1aba0"), "stone")
	# Rubber panels on each side of the flangeways follow the slight crossfall of the street.
	b.frame = site.rotated_local(Vector3.BACK, 0.01)
	for x in [-1.23, 0.0, 1.23]:
		for i in range(-5, 5):
			b.box(x, -0.084, (i + 0.5) * 1.1, 1.26 if x == 0 else 0.84, 0.136, 1.08, rubber)
	for side in [-1, 1]:
		b.box(side * 0.7, -0.07, 0, 0.18, 0.1, 11.06, IRON)
		b.box(side * 0.75, -0.018, 0, 0.072, 0.044, 11.12, STEEL)
	for side in [-1, 1]:
		var post := site.translated_local(Vector3(side * 3.03, side * 0.03, -side * 4.65))
		post = post.rotated_local(Vector3.UP, side * PI / 2 + 0.28)
		b.frame = post
		b.box(0, 0.48, 0, 0.56, 1.14, 0.54, Color("777b7e"), "coping")
		b.box(0, 0.96, 0, 0.58, 0.18, 0.56, RED)
		b.solid(Vector3(0, 0.48, 0), Vector3(0.56, 1.14, 0.54))
		# Each arm protects the incoming lane. The hinge is on the outside of the bend.
		b.frame = post.translated_local(Vector3(0, 1.09, 0.21)).rotated_local(Vector3.BACK, -0.152)
		for j in 9:
			b.box(0, 0.21 + j * 0.42, 0, 0.145, 0.42, 0.12, WHITE if j % 2 else RED)
		b.frame = post
		b.post(-0.49, 1.43, -0.32, 0.1, 3.21, STEEL)
		for ring in [[0.59, -0.32, WHITE], [0.55, -0.29, IRON], [0.34, -0.24, Color("551b19")]]:
			var disc := Basis(Vector3.RIGHT, PI / 2).scaled_local(Vector3(ring[0], 0.07, ring[0]))
			b.place("disc", Transform3D(disc, Vector3(-0.49, 2.98, ring[1])), ring[2].srgb_to_linear())
		b.box(-0.49, 3.18, -0.11, 0.41, 0.052, 0.37, IRON, "trim", 0.09)
		b.box(-0.49, 2.35, -0.30, 0.68, 0.35, 0.059, WHITE)
		b.box(-0.49, 2.35, -0.26, 0.64, 0.31, 0.045, RED)
		b.sign("FEU ROUGE", -0.49, 2.42, -0.23, 0.55, 0.105)
		b.sign("ARRÊT ABSOLU", -0.49, 2.29, -0.23, 0.56, 0.1)
