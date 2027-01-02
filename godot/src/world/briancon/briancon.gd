extends RefCounted
## Detail pass for the tile workers. Only prepare() loads materials and typesets lettering.

const Station := preload("res://src/world/briancon/station.gd")
const Forecourt := preload("res://src/world/briancon/forecourt.gd")
const Railway := preload("res://src/world/briancon/railway.gd")
const StationRoad := preload("res://src/world/briancon/station_road.gd")
const Central := preload("res://src/world/briancon/central.gd")
const Parks := preload("res://src/world/briancon/parks.gd")
const Directions := preload("res://src/world/briancon/directions.gd")
const STATION := Vector3(49782.15, 1203.35, 15226.5)
const FRONT := Vector3(0.93, 0, 0.368)
const INK := Color("213640")
const CREAM := Color("eee3cb")
const COPPER := Color("b76b3e")
const BLUE := Color("183a58")
const TEAL := Color("218577")
const FINISHES := [Color("36575c"), Color("7a2c2d"), Color("47513c"), Color("283449"), Color("694437"), Color("95623a")]
const CAFES := ["BAR", "CAFÉ", "RESTAURANT", "BOULANGERIE", "GLACIER", "PÂTISSERIE"]
# Centres of the raised lawns, with the radius available inside the paved apron.
const GARDENS := [
	Vector4(49869.2, 1214.83, 14468.9, 3.2),  # Place de l'Europe
	Vector4(49738.9, 1207.31, 14565.5, 2.8),  # Sainte-Catherine
	Vector4(50053.4, 1211.39, 14638.4, 3.6),  # Queyras
	Vector4(49889.2, 1205.01, 15292.7, 2.2),
	Vector4(49809, 1213.70, 15789.9, 1.8),
	Vector4(48865.2, 1188.12, 16226.1, 7.5),  # Route de Gap
	Vector4(49834.2, 1216.69, 15521.3, 3.9),
	Vector4(49796, 1205.56, 14757.4, 3.8),  # Avenue du Général de Gaulle
	Vector4(49809.1, 1219.81, 14235.7, 5.2),  # Square de Narvik
]
var _parts := {}
var _tiles := {}
var _park_materials: Array[Material] = []


static func add_lamps(world: World, lights: PackedFloat32Array) -> void:
	if not world.route.has("briancon"):
		return
	StationRoad.lights(world.route.briancon.get("station_road", {}), lights)
	var spaces: Array = world.route.briancon.get("central", [])
	for i in spaces.size():
		if i in Central.LANTERNS:
			var bulb := Central.frame(spaces[i]) * Central.LIGHT
			lights.append_array(PackedFloat32Array([bulb.x, bulb.y, bulb.z, 1]))
	var normal := FRONT.normalized()
	var frame := Transform3D(Basis(Vector3.UP.cross(normal), Vector3.UP, normal), STATION)
	for x in Station.LAMPS:
		var p := frame * Vector3(x, 5.77, 9.32)
		lights.append_array(PackedFloat32Array([p.x, p.y, p.z, 0]))
	for x in [-8, 0, 8]:
		var p := frame * Vector3(x, 3.94, 6.08)
		lights.append_array(PackedFloat32Array([p.x, p.y, p.z, 2]))
	for stop: Array in world.route.briancon.stops:
		var p: Array = stop[0]
		var facing: Array = stop[1]
		lights.append_array(PackedFloat32Array([p[0] + facing[0] * 0.65, p[1] + 4.35, p[2] - facing[1] * 0.65, 0]))


func prepare(world: World, tree: Mesh, bush: Mesh, vehicles: Array[Mesh], clearings: Dictionary) -> void:
	if not world.route.has("briancon"):
		return
	var town: Dictionary = world.route.briancon
	_shapes()
	_park_materials = Parks.materials()
	_lettering("BRIANÇON")
	for title: String in Directions.PLACES:
		if Directions.is_park(title):
			_lettering(title)
	_parts.tree = tree
	_parts.bush = bush
	_parts.coach = vehicles[14]
	_parts.taxi = vehicles[5]
	for title: String in Station.LETTERS + Forecourt.LETTERS + ["BUS", "FEU ROUGE", "ARRÊT ABSOLU", "P"]:
		_lettering(title)
	var spaces: Array = town.get("central", [])
	for i in spaces.size():
		var bay: Array = spaces[i]
		var space := Central.frame(bay)
		_add(world, space.origin, space.basis.z, "bay", [i, bay[1][1] - bay[0][1], i == spaces.size() - 1])
		_clear_strip(space, Rect2(-3.2, -6.3, 6.4, 10.6), world, clearings)
	var normal := FRONT.normalized()
	_add(world, STATION, normal, "station", [world.day_cycle])
	var frame := Transform3D(Basis(Vector3.UP.cross(normal), Vector3.UP, normal), STATION)
	Railway.clear_yard(world, frame, clearings)
	var add := func(p: Vector3, normal_to_street: Vector3, kind: String, data: Array) -> void:
		_add(world, p, normal_to_street, kind, data)
	Railway.lay(frame, add)
	StationRoad.lay(town.get("station_road", {}), add, _clear_strip.bind(world, clearings))
	for i in GARDENS.size():
		var lawn: Vector4 = GARDENS[i]
		_add(world, Vector3(lawn.x, lawn.y, lawn.z), Vector3.BACK, "garden", [lawn.w, i])
	for kind: String in ["shops", "stops"]:
		for item: Array in town[kind]:
			var p: Array = item[0]
			var facing: Array = item[1]
			_lettering(item[3] if kind == "shops" else item[2])
			var position := Vector3(p[0], p[1], p[2])
			var data := item
			if kind == "shops":
				var road := world.network.nearest(position, 12.0)
				data = item + [road.is_empty() or road.distance - road.half_width > 1.4]
			_add(world, position, Vector3(facing[0], 0, -facing[1]).normalized(), kind, data)


func _clear_strip(t: Transform3D, area: Rect2, world: World, clearings: Dictionary) -> void:
	var cell := Scenery.cell_at(t.origin)
	if world.scenery.names.has(cell):
		var corner := Vector3(cell.x, 0, -cell.y) * Scenery.TILE
		var strip: Array[Rect2] = [area]
		clearings.get_or_add(world.scenery.names[cell], []).append(Clearing.new(t.translated(-corner), strip))


func _add(world: World, p: Vector3, normal: Vector3, kind: String, data: Array) -> void:
	var cell := Scenery.cell_at(p)
	var corner := Vector3(cell.x, 0, -cell.y) * Scenery.TILE
	var frame := Transform3D(Basis(Vector3.UP.cross(normal), Vector3.UP, normal), p - corner)
	var name: String = world.scenery.names.get(cell, "")
	var entries: Array = _tiles.get_or_add(name, [])
	entries.append([frame, kind, data])


func _shapes() -> void:
	var shop := ShaderMaterial.new()
	shop.shader = preload("res://shaders/shop_window.gdshader")
	shop.set_shader_parameter("displays", true)
	var paving := ShaderMaterial.new()
	paving.shader = preload("res://shaders/city_paving.gdshader")
	paving.set_shader_parameter("stone", load(Materials.PHOTOS + "pavement_c.jpg"))
	var lobby := ShaderMaterial.new()
	lobby.shader = preload("res://shaders/concourse.gdshader")
	var lacquer := Materials.named("v_lacquer")
	_parts.coping = StreetShapes.slab(0.14, Materials.named("v_plaster"))
	_parts.masonry = StationRoad.masonry()
	_parts.tyre = Forecourt.tyre()
	for kind: String in ["post", "disc"]:
		var shape := CylinderMesh.new()
		shape.radial_segments = 48 if kind == "disc" else 10
		shape.height = 1.0
		shape.material = lacquer
		_parts[kind] = shape
	var finishes := {lobby = lobby, stone = Materials.named("v_plaster"), trim = lacquer, glass = shop, pane = Materials.named("v_glass"), slab = paving}
	for kind: String in finishes:
		var box := BoxMesh.new()
		box.material = finishes[kind]
		_parts[kind] = box


func _lettering(title: String) -> void:
	if _parts.has(title):
		return
	var letters := TextMesh.new()
	letters.font = Look.bold(800)
	letters.font_size = 56
	letters.text = title
	letters.depth = 0.0
	letters.material = Materials.named("v_lacquer")
	letters.get_aabb()
	_parts[title] = letters


func build(tile: Node3D, name: String) -> void:
	if _park_materials.is_empty():
		return
	var paths := "res://assets/parks/%s.parks" % name
	var park := FileAccess.file_exists(paths)
	if not _tiles.has(name) and not park:
		return
	var district := Node3D.new()
	district.name = "Briancon"
	tile.add_child(district)
	var blocks := StreetBlocks.new(district, _parts)
	if park:
		Parks.draw(blocks, district, FileAccess.open(paths, FileAccess.READ), _park_materials)
	for item: Array in _tiles.get(name, []):
		blocks.frame = item[0]
		var data: Array = item[2]
		match item[1]:
			"station":
				Forecourt.draw(blocks)
				Station.new().draw(blocks, district, data[0])
			"rail":
				Railway.track(blocks, data[0], data[1], data[2], data[3])
			"underpass":
				Railway.underpass(blocks)
			"buffer":
				Railway.buffer(blocks)
			"crossing":
				Railway.crossing(blocks)
			"garden":
				_garden(blocks, data[0], data[1])
			"bay":
				Central.draw(blocks, data[0], data[1], data[2])
			"parking":
				Central.mark_bay(blocks, data[0], data[1])
			"wall":
				StationRoad.draw(blocks, data[0], data[1], data[2], data[3], data[4])
			"shops":
				_shop(blocks, data[2], data[3], data[4])
			"stops":
				_stop(blocks, data[2], data[3])
	blocks.finish()


func _garden(b: StreetBlocks, radius: float, index: int) -> void:
	# Keep the approaches visible over a low perimeter of shrubs.
	var count := ceili(radius * 4.5)
	for j in count:
		var angle := TAU * j / count
		var spread := radius * (0.57 + 0.14 * sin(3 * angle + index))
		var p := Vector3(cos(angle) * spread, -0.26, sin(angle) * spread)
		var size := 1.28 + 0.22 * sin(5 * angle)
		var colour := Color(0.63, 0.72, 0.41, 0.34) if j % 3 else Color(0.84, 0.52, 0.37, 0.64)
		b.place("bush", Transform3D(Basis.IDENTITY.scaled(Vector3(size, size * 0.72, size)), p), colour)
	if radius > 4.0 or index == 0:
		var size := radius * 0.86
		b.place("tree", Transform3D(Basis.IDENTITY.scaled(Vector3(size, size * 1.6, size)), Vector3.DOWN * 0.42), Color(0.7, 0.8, 0.54, 0.67))
	elif index % 2:
		for i in 9:
			var height := 1.77 + 0.58 * sin(i * 0.84 + index) - 0.23 * absf(i - 4.0)
			b.box((i - 4) * 0.24, height / 2 - 0.31, 0, 0.2, height, 0.27, COPPER if i % 2 else INK, "coping")


# The blue component selects the display in shop_window.gdshader, after conversion to linear RGB.
func _display(title: String) -> float:
	match title:
		"BOULANGERIE", "PÂTISSERIE", "CONFISERIE", "CHOCOLATERIE":
			return 0.38
		"RESTAURANT", "CAFÉ", "BAR", "SNACK", "GLACIER", "HÔTEL":
			return 0.56
		"SPORTS", "MONTAGNE", "SKI":
			return 0.73
		"CYCLES":
			return 0.82
		"PHARMACIE", "LIBRAIRIE", "PRESSE", "PAPETERIE":
			return 0.88
		"PRÊT-À-PORTER":
			return 0.94
		"BANQUE", "COIFFURE", "INSTITUT", "LA POSTE", "GARAGE":
			return 1.0
	return 0.0


func _shop(b: StreetBlocks, width: float, title: String, has_room: bool) -> void:
	var variant := absi(roundi(b.frame.origin.x * 91 + b.frame.origin.z * 57))
	var colour: Color = FINISHES[variant % FINISHES.size()]
	if title == "PHARMACIE":
		colour = Color("17654f")
	var left := -width / 2
	var bays := clampi(roundi(width / 1.55), 2, 6)
	var span := width / bays
	var door := variant % bays
	var display := _display(title)
	b.box(0, 1.22, 0.066, width, 3.64, 0.21, colour)
	for i in bays:
		var x := left + (i + 0.5) * span
		var bottom := 0.04 if i == door else 0.38
		var pane := Color(0.22 + i * 0.1, 0.33 + 0.12 * (variant % 5), 1.0 if i == door else display)
		b.box(x, (2.48 + bottom) / 2, 0.184, span - 0.11, 2.48 - bottom, 0.045, pane, "glass")
		b.box(x - span / 2, 1.15, 0.21, 0.084, 2.83, 0.1, colour)
		b.box(x, 2.19, 0.228, span, 0.052, 0.053, colour)
		if i == door:
			b.box(x + span * 0.33, 1.11, 0.291, 0.038, 0.54, 0.09, CREAM)
			b.box(x, 0.03, 0.23, span, 0.12, 0.42, StreetBlocks.KERB, "stone")
		else:
			b.box(x, 0.34, 0.24, span - 0.05, 0.078, 0.16, CREAM, "stone")
			b.box(x, 0.19, 0.192, span - 0.17, 0.18, 0.072, colour.lightened(0.08))
	b.box(0, 2.78, 0.22, width + 0.04, 0.63, 0.18, colour)
	b.box(0, 3.14, 0.18, width + 0.16, 0.082, 0.39, CREAM)
	b.box(0, 2.49, 0.3, width, 0.036, 0.06, COPPER)
	b.sign(title, 0, 2.81, 0.33, width - 0.54, 0.39)
	if not has_room:
		return
	if title in CAFES:
		var folds := ceili(width / 0.31)
		for n in folds:
			var x := left + (n + 0.5) * width / folds
			var fabric: Color = CREAM if variant % 3 and n % 2 == 0 else colour
			b.box(x, 2.36, 0.72, width / folds + 0.002, 0.056, 1.03, fabric, "trim", 0.24)
			b.box(x, 2.16, 1.205, width / folds, 0.17, 0.041, fabric)
	elif title == "PHARMACIE":
		b.box(left + 0.32, 2.63, 0.4, 0.087, 0.088, 0.44, INK)
		b.box(left + 0.32, 2.63, 0.81, 0.14, 0.79, 0.28, TEAL)
		b.box(left + 0.32, 2.63, 0.81, 0.14, 0.28, 0.79, TEAL)
	elif title in ["HÔTEL", "PRESSE", "LIBRAIRIE", "SPORTS", "PRÊT-À-PORTER", "SOUVENIRS", "CYCLES"]:
		var wall := b.frame
		b.box(left + 0.23, 3.02, 0.79, 0.064, 0.066, 1.1, INK)
		b.box(left + 0.23, 2.66, 0.86, 0.098, 0.64, 0.94, CREAM)
		for side in [-1, 1]:
			b.frame = wall * Transform3D(Basis(Vector3.UP, side * PI / 2), Vector3(left + 0.23, 2.66, 0.86))
			b.box(0, 0, 0.052, 0.882, 0.58, 0.021, colour)
			b.sign(title, 0, 0, 0.069, 0.81, 0.19)
		b.frame = wall


func _stop(b: StreetBlocks, title: String, shelter: bool) -> void:
	b.post(0, 2.12, 0, 0.11, 4.75, INK)
	b.box(0, 4.45, 0.37, 0.11, 0.11, 0.81, INK)
	b.box(0, 4.43, 0.65, 0.39, 0.13, 0.7, BLUE, "coping")
	b.box(0, 4.35, 0.65, 0.3, 0.04, 0.58, CREAM)
	b.box(0, 2.61, 0, 1.58, 0.58, 0.121, BLUE)
	b.box(0, 2.88, 0, 1.58, 0.085, 0.14, TEAL)
	b.sign(title, 0, 2.59, 0.076, 1.41, 0.213)
	b.box(0, 1.56, 0.05, 0.51, 0.83, 0.125, CREAM)
	b.box(0, 1.85, 0.12, 0.49, 0.2, 0.04, TEAL)
	b.sign("BUS", 0, 1.85, 0.151, 0.33, 0.12)
	for i in 6:
		b.box(0, 1.68 - i * 0.073, 0.122, 0.39, 0.018, 0.01, BLUE)
	if not shelter:
		return
	b.box(0, -0.07, -0.91, 4.12, 0.32, 1.94, StreetBlocks.KERB, "slab")
	b.box(0, 2.44, -0.92, 4.11, 0.12, 1.93, INK, "trim", -0.059)
	b.box(0, 2.45, -1.02, 4.14, 0.055, 1.97, TEAL, "trim", -0.059)
	for side in [-1, 1]:
		for z in [-1.72, -0.24]:
			b.post(side * 1.87, 1.16, z, 0.084, 2.59, INK)
		for i in 10:
			b.box(side * 1.87, 1.22, -0.32 - i * 0.143, 0.081, 2.25, 0.074, Color("956849"))
		b.box(side * 0.98, 0.33, -1.23, 0.09, 0.51, 0.45, INK)
	b.box(0, 0.59, -1.23, 2.76, 0.09, 0.48, COPPER)
	b.box(0, 0.85, -1.45, 2.76, 0.32, 0.072, COPPER)
	b.box(0, 1.26, -1.73, 3.72, 2.24, 0.076, Color("7e96b4"), "pane")
