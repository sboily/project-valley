class_name Grenoble
extends RefCounted
## From Place Victor Hugo to the end of Péage-de-Vizille. Use the actual wall panels of the installed
## scenery: the drawings follow the shape, height and window grid of each building, even across tile edges.

const Forecourts := preload("res://src/world/grenoble/forecourts.gd")
const LENGTH := 21000.0
const SHOPS := ["CAFÉ  LAFONTAINE", "BOULANGERIE", "LIBRAIRIE", "LES  CIMES", "BRASSERIE", "FLEURS", "PHARMACIE", "VÉLOS", "LE  COMPTOIR", "HÔTEL", "ÉPICERIE"]
const PLAQUES := ["JARRIE", "GRENOBLE", "COURS  LAFONTAINE", "SISTERON", "BRIANÇON", "VIZILLE", "A 480", "N 85", "D 1091"]
var _meshes := {}
var _tiles := {}  ## name -> offset of the tile relative to the beginning of the route
var _axis := PackedVector3Array()
var _step: float
var _materials := {}
var _width := PackedFloat32Array()
var _crossings := {}
var _works := {}


## On the main thread. Tile workers share the meshes and never create materials.
func prepare(world: World, tree: Mesh, bush: Mesh, cars: Array[Mesh], clearings: Dictionary) -> void:
	Vizille.align(world.road_path)
	Forecourts.register(world)
	_step = world.route.step
	var origin := world.points[0]
	for k in mini(world.points.size(), ceili(LENGTH / _step) + 1):
		var p := world.points[k]
		_axis.append(p - origin)
		_width.append(world.route.width[k] * 0.5)
		for dx: float in [-88.0, 88.0]:
			for dz: float in [-88.0, 88.0]:
				var c := Scenery.cell_at(p + Vector3(dx, 0, dz))
				var name: String = world.scenery.names.get(c, "")
				if name != "":
					_tiles[name] = Vector3(c.x * Scenery.TILE, 0, -c.y * Scenery.TILE) - origin
	# Replace the scattered saplings in front of the café with the planted strip, clear of the terrace.
	var forward := (_axis[17] - _axis[10]).normalized()
	var along := Basis(forward, Vector3.UP, forward.cross(Vector3.UP).normalized())
	var site := Jarrie.frame(_axis, _step)
	var square := Rect2(0, -Scenery.TILE, Scenery.TILE, Scenery.TILE)
	for name: String in _tiles:
		var yard := site
		yard.origin -= _tiles[name]
		var centre := yard * Vector3(Jarrie.SITE.get_center().x, 0, Jarrie.SITE.get_center().y)
		if square.grow(Jarrie.SITE.size.length() * 0.5).has_point(Vector2(centre.x, centre.z)):
			_works[name] = yard
			var land: Array[Rect2] = [Jarrie.SITE]
			clearings.get_or_add(name, []).append(Clearing.new(yard, land))
		for m: int in Forecourts.SITES:
			var pumps := Forecourts.frame(_axis, _step, m, _tiles[name])
			if square.grow(40).has_point(Vector2(pumps.origin.x, pumps.origin.z)):
				var lot: Array[Rect2] = [Rect2(-27, -10, 54, 22)]
				clearings.get_or_add(name, []).append(Clearing.new(pumps, lot))
		var garden := StreetBlocks.road_frame(_axis, roundi(Vizille.STATION / _step), _tiles[name]).translated_local(Vizille.CENTRE)
		if square.grow(14).has_point(Vector2(garden.origin.x, garden.origin.z)):
			var bed: Array[Rect2] = [Rect2(-11, -11, 22, 22)]
			clearings.get_or_add(name, []).append(Clearing.new(garden, bed))
		for run: Vector4i in LaneMarkings.SLIPS + [LaneMarkings.INSERT]:
			var middle := roundi((run.x + run.w) * 0.5 / _step)
			var ramp := StreetBlocks.road_frame(_axis, middle, _tiles[name])
			if square.grow(110).has_point(Vector2(ramp.origin.x, ramp.origin.z)):
				var strip: Array[Rect2] = [Rect2(run.x - middle * _step, 4.8, run.w - run.x, 6.6)]
				clearings.get_or_add(name, []).append(Clearing.new(ramp, strip))
		# Grass in the scenery pack still follows the old, shallow cutting.
		var lower := Rondeau.Cutting.frame(StreetBlocks.road_frame(_axis, roundi(Rondeau.Cutting.STATION / _step), _tiles[name]))
		if square.grow(Rondeau.Cutting.REACH).has_point(Vector2(lower.origin.x, lower.origin.z)):
			var trench: Array[Rect2] = []
			for x in range(-160, 81, 10):
				var z := Rondeau.Cutting.median(x + 5)
				var edge := -0.6 if x < -10 else z + 13.0
				trench.append(Rect2(x, z - 13, 10, edge - z + 13))
			clearings.get_or_add(name, []).append(Clearing.new(lower, trench))
			var join := StreetBlocks.road_frame(_axis, roundi(Rondeau.Cutting.STATION / _step), _tiles[name])
			var lane: Array[Rect2] = [Rect2(-4, -8, 24, 8), Rect2(20, -6.4, 12, 6), Rect2(32, -4.7, 18, 5)]
			clearings.get_or_add(name, []).append(Clearing.new(join, lane))
		var turn := StreetBlocks.road_frame(_axis, roundi(4506 / _step), _tiles[name])
		if square.grow(30).has_point(Vector2(turn.origin.x, turn.origin.z)):
			var apron: Array[Rect2] = [Rect2(12, -16, 11, 9)]
			clearings.get_or_add(name, []).append(Clearing.new(turn, apron))
		var junction := StreetBlocks.road_frame(_axis, roundi(Rondeau.Junction.STATION / _step), _tiles[name])
		if square.grow(52).has_point(Vector2(junction.origin.x, junction.origin.z)):
			var corner: Array[Rect2] = [Rect2(14, -7.7, 14, 7), Rect2(16, 5, 11, 12.5),
				Rect2(27, -8.5, 14, 18), Rect2(31, 9.5, 5.6, 4.5)]
			clearings.get_or_add(name, []).append(Clearing.new(junction, corner))
		var crossings := PedestrianCrossings.plan(_axis, _step, _tiles[name])
		if not crossings.is_empty():
			_crossings[name] = crossings
			for m: int in crossings:
				var edges: Array = PedestrianCrossings.KERBS[m]
				var path: Array[Rect2] = [Rect2(-1.65, edges[0] - 0.5, 3.3, edges[-1] - edges[0] + 1)]
				clearings.get_or_add(name, []).append(Clearing.new(crossings[m], path))
		var frame := Transform3D(along, _axis[10] - _tiles[name])
		if frame.origin.length() < 800:
			var bounds: Array[Rect2] = [Rect2(0, 2, 60, 6.5), Rect2(0, -13.6, 60, 6)]
			clearings.get_or_add(name, []).append(Clearing.new(frame, bounds))
	# Keep these materials local to the approach. Other scenery packs share the original shaders.
	for key: String in ["facade_house", "facade_old", "facade_modern", "roadway"]:
		var look: ShaderMaterial = Materials.named(key).duplicate()
		if key == "roadway":
			look.set_shader_parameter("repairs", true)
		else:
			look.set_shader_parameter("patina", load(Materials.PHOTOS + "tun_sprayed_c.jpg"))
			look.set_shader_parameter("exposure", 0.74 if key == "facade_modern" else 0.91)
		_materials[key] = look
	_meshes = {"tree": tree, "bush": bush}
	for i in 4:
		_meshes["car%d" % i] = cars[i]
	var paving := ShaderMaterial.new()
	paving.shader = preload("res://shaders/city_paving.gdshader")
	paving.set_shader_parameter("stone", load(Materials.PHOTOS + "pavement_c.jpg"))
	var glass := ShaderMaterial.new()
	glass.shader = preload("res://shaders/shop_window.gdshader")
	for kind: String in ["trim", "stone", "glass", "post", "slab"]:
		var shape: PrimitiveMesh = BoxMesh.new()
		if kind == "post":
			var pole := CylinderMesh.new()
			pole.radial_segments = 10
			pole.height = 1.0
			shape = pole
		shape.material = {"glass": glass, "slab": paving, "stone": Materials.named("v_plaster")}.get(kind, Materials.named("v_lacquer"))
		_meshes[kind] = shape
	var reflector := BoxMesh.new()
	reflector.material = Materials.named("delineator")
	_meshes["reflector"] = reflector
	_meshes["coping"] = StreetShapes.slab(0.13, Materials.named("v_plaster"))
	_meshes["bow"] = StreetShapes.slab(0.30, Materials.named("v_plaster"))
	_meshes["rim"] = StreetShapes.slab(0.30, Materials.named("v_lacquer"), true)
	_meshes["island"] = StreetShapes.slab(0.46, paving)
	_meshes["landing"] = StreetShapes.slab(0.19, paving)
	Jarrie.prepare(_meshes, _materials)
	for title: String in SHOPS + PLAQUES + DirectionSigns.LABELS + Forecourts.LABELS:
		var letters := TextMesh.new()
		letters.font = Look.bold(800)
		letters.font_size = 56
		letters.text = title
		letters.depth = 0.0
		letters.material = Materials.named("v_lacquer")
		letters.get_aabb()
		_meshes[title] = letters


func buildings(tile: String, mesh: ArrayMesh) -> ArrayMesh:
	return Jarrie.clad(mesh, _works[tile]) if _works.has(tile) else mesh


func material(tile: String, kind: String) -> Material:
	if _tiles.has(tile) and _materials.has(kind):
		return _materials[kind]
	return Materials.named(kind)


func build(tile: Node3D, name: String) -> void:
	if not _tiles.has(name):
		return
	var corner: Vector3 = _tiles[name]
	var district := Node3D.new()
	district.name = "Grenoble"
	tile.add_child(district)
	var blocks := StreetBlocks.new(district, _meshes)
	if _works.has(name):
		Jarrie.new().draw(blocks, _works[name])
	for m: int in Forecourts.SITES:
		var site := Forecourts.frame(_axis, _step, m, corner)
		if Rect2(0, -Scenery.TILE, Scenery.TILE, Scenery.TILE).has_point(Vector2(site.origin.x, site.origin.z)):
			Forecourts.new().draw(tile, blocks, site, m)
	var fronts := CityFronts.new(blocks)
	var nearby := _segments(corner)
	for part: MeshInstance3D in tile.find_children("*buildings", "MeshInstance3D", true, false):
		var mesh: ArrayMesh = part.mesh
		for surface in mesh.get_surface_count():
			var kind := mesh.surface_get_name(surface)
			if kind.begins_with("facade_"):
				fronts.kind = kind
				_walls(TileShapes.arrays(mesh, surface), corner, nearby, fronts)
	if nearby.has(roundi(Rondeau.Junction.STATION / _step)):
		RoadCrossings.new().junction(tile, StreetBlocks.road_frame(_axis, roundi(Rondeau.Junction.STATION / _step), corner))
	if _crossings.has(name):
		PedestrianCrossings.new().draw(tile, _crossings[name], blocks)
	GrenobleRoad.new(blocks).draw(tile, _axis, _width, _step, corner, nearby)
	blocks.finish()


## Only the part beside this tile, measured in metres from Place Victor Hugo.
func _segments(corner: Vector3) -> PackedInt32Array:
	var segments := PackedInt32Array()
	for i in range(0, _axis.size() - 5, 5):
		var p := _axis[i] - corner
		if p.x > -100 and p.x < 612 and p.z > -612 and p.z < 100:
			segments.append(i)
	return segments


## workshop/buildings/walls.py gives each run of windows a rectangle, four bays and four storeys per UV unit.
## Of the two triangles use just the one with the horizontal lower edge.
func _walls(arrays: Array, corner: Vector3, nearby: PackedInt32Array, fronts: CityFronts) -> void:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		if vertices[a].y > vertices[b].y + 2.25 and absf(vertices[b].y - vertices[c].y) < 0.02:
			_front(fronts, vertices[b], vertices[c], vertices[a].y, uv[b], uv[c], uv[a], corner, nearby)
		elif vertices[b].y > vertices[c].y + 2.25 and absf(vertices[c].y - vertices[a].y) < 0.02:
			_front(fronts, vertices[c], vertices[a], vertices[b].y, uv[c], uv[a], uv[b], corner, nearby)
		elif vertices[c].y > vertices[a].y + 2.25 and absf(vertices[a].y - vertices[b].y) < 0.02:
			_front(fronts, vertices[a], vertices[b], vertices[c].y, uv[a], uv[b], uv[c], corner, nearby)


func _front(fronts: CityFronts, a: Vector3, b: Vector3, top: float, u: Vector2, v: Vector2, high: Vector2, corner: Vector3, nearby: PackedInt32Array) -> void:
	var floors := roundi((u.y - high.y) * 4)
	var bays := roundi(absf(v.x - u.x) * 4)
	# Ignore the mirrored plain parts of the texture under a window, or up in a gable.
	if floors < 1 or bays < 1 or absf((u.y - high.y) * 4 - floors) > 0.035 or absf(u.y * 4 - roundf(u.y * 4)) > 0.035:
		return
	var left := a if u.x < v.x else b
	var edge := (b - a) if u.x < v.x else (a - b)
	var out := edge.normalized().cross(Vector3.UP)
	var middle := (a + b) * 0.5 + corner
	var distance := 58.0
	var street := -1
	for k in nearby:
		var towards := Geometry3D.get_closest_point_to_segment(middle, _axis[k], _axis[k + 5]) - middle
		towards.y = 0.0
		if towards.length_squared() < distance * distance:
			street = k
			distance = towards.length()
	if street < 0 or distance < 3.2 or out.dot((_axis[street] + _axis[street + 5]) * 0.5 - middle) < 1.0:
		return
	var storey := (top - a.y) / floors
	var skip := roundi((1.0 - u.y) * 4)
	if skip < 0 or skip > 1 or storey < 2 or storey > 5:
		return
	var foot := left - Vector3.UP * storey * skip
	var frame := Transform3D(Basis(edge.normalized(), Vector3.UP, out), foot)
	var metres := street * _step
	if metres < 1500 and floors == 1 and skip == 0:
		return
	if metres >= 1500 or distance > 34.0:
		fronts.outskirts(frame, middle, edge.length(), bays, floors + skip, storey, skip == 1, metres, distance)
	else:
		fronts.draw(frame, middle, edge.length(), bays, floors + skip, storey, skip == 1, metres)
