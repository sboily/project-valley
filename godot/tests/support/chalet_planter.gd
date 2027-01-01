extends RefCounted
## Chooses what grows around the chalet and along the way that climbs there, for chalet_plants.gd: a grove beside the house, trees
## along the stream, the lane and the street, hedges, flowers and high grass. Each plant stands on the ground that is measured under it,
## clear of the houses, the roads and the water. The view from the terrace stays open. Places in the axes of the chalet.

const AREA := Rect2(-70, -75, 175, 220)  ## (m)
const CELL := 0.5  ## of the plan of what is already there (m)
const TILE := 512.0
const TREES := 0  # the layers of chalet_plants.gd
const GARDEN := 1
const BUSHES := 2
const FLOWERS := 3
const GRASS := 4
const ROCKS := 5
const LARCH := 11
const FIR := 0
const PINE := 3
const OAK := 5  ## and ash, and aspen: the three broadleaves of the forests
const ASH := 6
const SPRUCE := 0  ## in the sheet of the gardens, as what follows
const BALL := 2
const BIRCH := 6
const POPLAR := 7
const MAPLE := 8
const WIDE: Array[Dictionary] = [  ## width of each species, as a share of the one of its picture
	{0: 0.72, 1: 0.68, 3: 1.15, 5: 0.82, 6: 0.85, 7: 0.7, 11: 0.66, 12: 0.7}, {0: 0.95, 2: 1.05, 6: 1.0, 7: 1.0, 8: 0.9}]
## Around the house: layer, species, x, z, height (m).
const CHOSEN: Array[Array] = [
	[GARDEN, MAPLE, -11.5, -27.0, 11.0], [TREES, LARCH, -19.0, -14.0, 14.0], [TREES, LARCH, -24.0, -20.0, 16.5], [TREES, FIR, -22.0, -7.0, 12.0],
	[TREES, LARCH, -29.5, -13.0, 15.0], [TREES, PINE, -27.0, -1.5, 9.5], [GARDEN, SPRUCE, -33.0, -6.0, 15.0], [TREES, LARCH, -36.0, -18.0, 17.0],
	[TREES, LARCH, -31.0, -27.0, 13.0], [TREES, PINE, -40.0, -9.0, 11.0], [GARDEN, BIRCH, -23.0, 5.5, 8.5], [TREES, LARCH, -31.0, 9.0, 14.0],
	[TREES, LARCH, -38.0, 3.0, 15.0], [GARDEN, BIRCH, -18.0, -35.0, 10.0], [TREES, LARCH, -25.0, -36.5, 15.0], [GARDEN, SPRUCE, -12.5, -39.0, 11.5],
	[GARDEN, BIRCH, -15.0, -20.5, 9.0], [GARDEN, BIRCH, -3.5, -38.0, 9.5], [TREES, LARCH, 3.0, -43.0, 14.0], [TREES, LARCH, 11.0, -46.5, 16.0],
	[GARDEN, SPRUCE, 18.0, -42.0, 13.0], [TREES, LARCH, 25.5, -44.0, 14.5], [GARDEN, BIRCH, 31.0, -39.5, 9.0], [TREES, LARCH, 37.0, -43.0, 12.5],
	[TREES, FIR, -8.0, -49.0, 14.0], [TREES, LARCH, 21.5, -53.0, 15.5], [TREES, PINE, 33.0, -52.0, 10.5], [TREES, LARCH, -2.0, -56.0, 15.0],
	[GARDEN, MAPLE, 15.5, -14.5, 6.5], [GARDEN, BIRCH, 22.0, -8.0, 9.5], [GARDEN, BIRCH, 24.5, -10.5, 7.5], [TREES, LARCH, 28.5, -3.0, 12.0],
	[TREES, LARCH, 34.0, 2.5, 13.5], [GARDEN, MAPLE, 19.5, 5.5, 6.0], [TREES, LARCH, 37.0, -11.0, 14.0], [TREES, PINE, 31.0, 11.0, 8.5],
	[TREES, OAK, -19.5, 17.0, 7.0], [TREES, ASH, -27.0, 25.0, 9.0], [TREES, OAK, 21.5, 20.0, 7.5], [GARDEN, BIRCH, 14.5, 35.0, 8.0],
	[TREES, ASH, -12.0, 39.0, 8.0], [TREES, OAK, -38.0, 21.0, 9.5], [GARDEN, MAPLE, 2.0, 47.0, 8.0], [TREES, LARCH, -46.0, -2.0, 14.0]]
## The middle of the water.
const STREAM: Array[Vector2] = [
	Vector2(72.7, -75.5), Vector2(67.1, -59.0), Vector2(61.9, -52.2), Vector2(55.9, -35.9), Vector2(53.8, -27.2), Vector2(51.2, -18.8), Vector2(48.4, -10.3),
	Vector2(47.1, 6.4), Vector2(43.5, 14.5), Vector2(39.4, 22.1), Vector2(29.2, 36.3), Vector2(16.9, 49.1), Vector2(1.7, 58.9), Vector2(-12.8, 69.4),
	Vector2(-26.1, 79.0), Vector2(-42.1, 86.6), Vector2(-57.0, 93.7)]
const STREET := "Chemin des Rules"
## Flower beds: middle, half size (m), kinds of clumps (the order of plants.gd).
const BEDS: Array[Array] = [
	[Vector2(-8.3, -6.5), Vector2(0.55, 4.5), [3, 4, 1, 3]], [Vector2(8.3, -6.5), Vector2(0.55, 4.5), [3, 6, 0, 3]],
	[Vector2(10.3, -14.6), Vector2(0.5, 1.9), [4, 5, 3]], [Vector2(-7.9, -24.3), Vector2(3.0, 0.5), [6, 4, 5]]]

var found: Array[Array] = []  ## layer, species, place (the height is the one of the ground), turn, height, width, shade
var _world: Variant
var _own: Array[RID]
var _frame: Transform3D
var _plan: PackedByteArray  ## 1: a house, 2: water
var _size: Vector2i
var _lane: PackedVector2Array  ## in the axes of the chalet, as the next one
var _street: PackedVector2Array
var _random := RandomNumberGenerator.new()
var _standing: Array[Vector2] = []  ## trunks
var _kept: Array[Vector3] = []  ## what stands beside the lane: middle (x, z), radius (m)


## own: the bodies that are not the ground.
func _init(world: Variant, own: Array[RID]) -> void:
	_world = world
	_own = own
	_random.seed = 1091
	_frame = world.chalet.frame()
	var back := _frame.affine_inverse()
	for p: Vector3 in world.chalet.lane():
		_lane.append(_flat(back * p))
	var network: Variant = world.network
	var street: int = network.names.find(STREET)
	for p: Vector3 in network.points.slice(network.starts[street], network.starts[street + 1]):
		_street.append(_flat(back * p))
	_draw_plan()
	_note_trees()
	_note_things()


static func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


func plant() -> void:
	for tree in CHOSEN:
		_add_tree(tree[0], tree[1], Vector2(tree[2], tree[3]), tree[4], 2.0)
	_line_the_lane()
	_line_the_stream()
	_line_the_street()
	_grow_hedges()
	_fill_beds()
	_sow_flowers()
	_sow_grass()
	_lay_rocks()


# ------------------------------------------------------------------ what is there already

## The houses and the water, from the triangles of the scenery.
func _draw_plan() -> void:
	_size = Vector2i(AREA.size / CELL)
	_plan.resize(_size.x * _size.y)
	var to_chalet: Transform3D = _world.chalet.global_transform.affine_inverse()
	for piece: MeshInstance3D in _world.scenery.find_children("*", "MeshInstance3D", true, false):
		var kind := String(piece.name).get_slice("_", 2)
		if not kind in ["buildings", "village", "water"] or piece.mesh == null:
			continue
		var t := to_chalet * piece.global_transform
		var box := t * piece.get_aabb()
		if not Rect2(box.position.x, box.position.z, box.size.x, box.size.z).intersects(AREA):
			continue
		var faces := piece.mesh.get_faces()
		for k in range(0, faces.size(), 3):
			_mark(_flat(t * faces[k]), _flat(t * faces[k + 1]), _flat(t * faces[k + 2]), 2 if kind == "water" else 1)


func _mark(a: Vector2, b: Vector2, c: Vector2, what: int) -> void:
	var box := Rect2(a, Vector2.ZERO).expand(b).expand(c)
	if not box.intersects(AREA) or maxf(box.size.x, box.size.y) > 80.0:
		return
	var from := Vector2i((box.position - AREA.position) / CELL)
	var to := Vector2i((box.end - AREA.position) / CELL)
	for x in range(maxi(from.x, 0), mini(to.x + 1, _size.x)):
		for z in range(maxi(from.y, 0), mini(to.y + 1, _size.y)):
			if Geometry2D.point_is_inside_triangle(AREA.position + (Vector2(x, z) + Vector2.ONE * 0.5) * CELL, a, b, c):
				_plan[z * _size.x + x] = what


## The trees of the scenery.
func _note_trees() -> void:
	var back := _frame.affine_inverse()
	for cell: Vector2i in _tiles():
		var name := _tile_name(cell)
		var file := "res://assets/trees/%s.trees" % name
		if FileAccess.file_exists(file):
			var all := FileAccess.get_file_as_bytes(file).to_float32_array()
			for i in range(0, all.size(), 16):
				var p := _flat(back * (Vector3(all[i + 3], all[i + 7], all[i + 11]) + Vector3(cell.x, 0, -cell.y) * TILE))
				if AREA.has_point(p):
					_standing.append(p)


## What the lane itself puts there: no high grass in front of the board, nothing in the pile of logs.
func _note_things() -> void:
	var track: Variant = _world.chalet.track
	for thing: Array in [
			[track.PILLARS, 2.3, 0.6], [track.PILLARS, -2.3, 0.6], [track.PILLARS + 2.0, -2.35, 1.2], [track.BOARD, 2.9, 1.1], [track.BENCH, 3.1, 1.3],
			[track.PILE + 1.0, 4.1, 1.5], [track.PILE + 2.6, 4.1, 1.5], [track.TROUGH, 3.3, 1.2], [track.TROUGH + 0.9, 3.4, 1.0], [track.TROUGH - 0.9, 3.4, 1.0]]:
		var p: Vector3 = track._beside(thing[0], thing[1])
		_kept.append(Vector3(p.x, p.z, thing[2]))
	for at: float in track.LIGHTS:
		var p: Vector3 = track._beside(at, 2.35)
		_kept.append(Vector3(p.x, p.z, 0.35))
	_kept.append(Vector3(track._spots.signpost[0], track._spots.signpost[2], 0.6))


func _tiles() -> Dictionary:
	var cells := {}
	for x: float in [AREA.position.x, AREA.end.x]:
		for z: float in [AREA.position.y, AREA.end.y]:
			cells[_world.scenery.cell_at(_frame * Vector3(x, 0, z))] = true
	return cells


func _tile_name(cell: Vector2i) -> String:
	return "%d_%d" % [cell.x + int(_world.route.tile_origin[0]), cell.y + int(_world.route.tile_origin[1])]


# ------------------------------------------------------------------ where a plant may stand

## Height of the ground, in the axes of the chalet; NAN where something else than earth is met.
func ground(p: Vector2) -> float:
	var from: Vector3 = _world.chalet.global_transform * Vector3(p.x, 60.0, p.y)
	var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 140.0, 1, _own)
	var hit: Dictionary = _world.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty() or not String(hit.collider.get_parent().name).ends_with("_terrain"):
		return NAN
	return hit.position.y - _world.chalet.global_position.y


## room: free of houses, of water, of roads and of the chalet, at least this far (m).
func _is_free(p: Vector2, room: float) -> bool:
	if not AREA.grow(-1.0).has_point(p) or Rect2(-7.3, -12.3, 14.6, 17.5).grow(room).has_point(p) or Rect2(-7.0, -23.5, 16.0, 11.0).grow(room).has_point(p):
		return false
	if _away_from(_lane, p) < 1.7 + room or _away_from(_street, p) < 1.9 + room:
		return false
	if _kept.any(func(thing: Vector3) -> bool: return p.distance_to(Vector2(thing.x, thing.y)) < thing.z + room * 0.5):
		return false
	var reach := ceili(room / CELL)
	var middle := Vector2i((p - AREA.position) / CELL)
	for x in range(maxi(middle.x - reach, 0), mini(middle.x + reach + 1, _size.x)):
		for z in range(maxi(middle.y - reach, 0), mini(middle.y + reach + 1, _size.y)):
			if _plan[z * _size.x + x] != 0 and Vector2(x - middle.x, z - middle.y).length() * CELL <= room:
				return false
	for k in 4:
		if is_nan(ground(p + Vector2.from_angle(k * PI / 2.0) * room)):
			return false
	return true


static func _away_from(line: PackedVector2Array, p: Vector2) -> float:
	var nearest := INF
	for k in line.size() - 1:
		nearest = minf(nearest, p.distance_to(Geometry2D.get_closest_point_to_segment(p, line[k], line[k + 1])))
	return nearest


## Above the eyes of someone on the terrace, between the two sides of the view.
static func _hides_the_view(p: Vector2, top: float) -> bool:
	return p.y > 3.0 and absf(p.x) < 9.0 + p.y * 0.75 and top > 0.6


func _add_tree(kind: int, species: int, p: Vector2, height: float, room: float, apart := 2.6) -> bool:
	height *= _random.randf_range(0.92, 1.08)
	if not _is_free(p, room) or _standing.any(func(other: Vector2) -> bool: return other.distance_to(p) < apart):
		return false
	if _hides_the_view(p, ground(p) + height):
		return false
	_standing.append(p)
	_add(kind, species, p, height, height * float(WIDE[kind].get(species, 0.8)) * _random.randf_range(0.92, 1.1), 0.14)
	return true


## contrast: between the plants of a kind.
func _add(kind: int, species: int, p: Vector2, height: float, width: float, contrast: float) -> void:
	var foot := ground(p)
	if not is_nan(foot):
		found.append([kind, species, Vector3(p.x, foot, p.y), _random.randf_range(-PI, PI), height, width, _random.randf_range(1.0 - contrast, 1.0 + contrast)])


# ------------------------------------------------------------------ lines of trees

## The places along a line, this far from its middle on each side: place, distance covered, side.
static func _beside(line: PackedVector2Array, every: float, from: float, to: float) -> Array[Array]:
	var places: Array[Array] = []
	var covered := 0.0
	var next := from
	for k in line.size() - 1:
		var length := line[k].distance_to(line[k + 1])
		while next <= minf(covered + length, to):
			var along := (line[k + 1] - line[k]) / length
			places.append([line[k] + along * (next - covered), along.orthogonal(), next])
			next += every
		covered += length
	return places


## Birches and rowans, in turn, on both sides between the bridge and the court.
func _line_the_lane() -> void:
	var side := 1.0
	for place in _beside(_lane, 4.4, 33.0, 60.0):
		side = -side
		var species := BIRCH if _random.randf() < 0.62 else MAPLE
		_add_tree(GARDEN, species, place[0] + place[1] * side * _random.randf_range(3.5, 4.1), _random.randf_range(6.5, 9.0), 1.4, 3.0)


func _line_the_stream() -> void:
	var water := PackedVector2Array(STREAM)
	for side: float in [1.0, -1.0]:
		for place in _beside(water, 4.6, 0.0, 999.0):
			if _random.randf() < 0.16 or _away_from(_lane, place[0]) < 6.5:
				continue
			var p: Vector2 = place[0] + place[1] * side * _random.randf_range(3.0, 5.4) + Vector2.from_angle(_random.randf() * TAU) * 1.2
			var draw := _random.randf()
			var tree: Array = [TREES, ASH] if draw < 0.36 else [TREES, OAK] if draw < 0.62 else [GARDEN, BIRCH] if draw < 0.84 else [GARDEN, POPLAR]
			_add_tree(tree[0], tree[1], p, _random.randf_range(6.0, 11.5) * (1.25 if tree[1] == POPLAR and tree[0] == GARDEN else 1.0), 0.9)
		for place in _beside(water, 1.7, 0.0, 999.0):
			var p: Vector2 = place[0] + place[1] * side * _random.randf_range(2.0, 4.6)
			if _random.randf() < 0.72 and _away_from(_lane, p) > 3.4 and _is_free(p, 0.35):
				_add_bush(_random.randi_range(0, 1), p, _random.randf_range(0.8, 2.4))


## An avenue on the side of the stream, from the crossroads to the last house.
func _line_the_street() -> void:
	for place in _beside(_street, 10.5, 16.0, 150.0):
		for side: float in [1.0, -1.0]:
			var water := PackedVector2Array(STREAM)
			if _away_from(water, place[0] + place[1] * side * 4.0) < _away_from(water, place[0]):
				_add_tree(GARDEN, MAPLE, place[0] + place[1] * side * 4.3, _random.randf_range(7.0, 9.5), 1.3)


# ------------------------------------------------------------------ shrubs and flowers

func _add_bush(species: int, p: Vector2, height: float) -> void:
	_add(BUSHES, species, p, height, height * _random.randf_range(0.95, 1.3), 0.15)


func _grow_hedges() -> void:
	for side: float in [1.0, -1.0]:
		for place in _beside(_lane, 1.5, 2.0, 62.0):  # hazels along the lane, in clumps
			var clump := sin(place[2] * 0.42 + side * 1.3) > 0.35
			var p: Vector2 = place[0] + place[1] * side * _random.randf_range(3.2, 4.6)
			if clump and _is_free(p, 0.5):
				_add_bush(_random.randi_range(0, 1), p, _random.randf_range(0.7, 1.7))
		for place in _beside(_street, 1.6, 6.0, 150.0):
			var clump := sin(place[2] * 0.3 + side * 2.0) > 0.45
			var p: Vector2 = place[0] + place[1] * side * _random.randf_range(3.0, 4.4)
			if clump and _is_free(p, 0.6):
				_add_bush(_random.randi_range(0, 1), p, _random.randf_range(0.7, 1.6))
	for k in 150:  # under the trees of the grove
		var p := Vector2(_random.randf_range(-48, 42), _random.randf_range(-58, 30))
		var shaded := _standing.any(func(trunk: Vector2) -> bool: return trunk.distance_to(p) < 4.0)
		if shaded and _is_free(p, 0.8) and not _hides_the_view(p, ground(p) + 1.6):
			_add_bush(_random.randi_range(0, 3), p, _random.randf_range(0.6, 1.6))
	for x: float in [-6.6, 8.6]:  # clipped, at the corners of the court
		_add(GARDEN, BALL, Vector2(x, -24.25), 0.95, 1.0, 0.05)


func _fill_beds() -> void:
	for bed in BEDS:
		var half: Vector2 = bed[1]
		for k in ceili(half.x * half.y * 4.0 * 3.4):
			var p: Vector2 = bed[0] + Vector2(_random.randf_range(-half.x, half.x), _random.randf_range(-half.y, half.y))
			_add_clump(bed[2][k % bed[2].size()], p)


## Natural heights: see "workshop gardens".
func _add_clump(species: int, p: Vector2) -> void:
	var height: float = [0.44, 0.46, 0.43, 0.62, 1.05, 1.0, 0.95, 0.47, 1.25, 0.65][species] * _random.randf_range(0.8, 1.15)
	_add(FLOWERS, species, p, height, height * _random.randf_range(0.95, 1.1), 0.12)


## Of the meadows, in patches, thicker near the lane.
func _sow_flowers() -> void:
	for k in 9000:
		var p := Vector2(_random.randf_range(-60, 98), _random.randf_range(-70, 140))
		var patch := sin(p.x * 0.21 + 1.7 * sin(p.y * 0.13)) * sin(p.y * 0.19 + 0.8)
		var near := minf(_away_from(_lane, p), _away_from(_street, p))
		if patch > (0.25 if near < 6.0 else 0.62) and _random.randf() < (0.9 if near < 6.0 else 0.35) and _is_free(p, 0.15):
			_add_clump(7 if _random.randf() < 0.62 else 9 if _random.randf() < 0.7 else 8, p)


# ------------------------------------------------------------------ grass and stones

func _sow_grass() -> void:
	for k in 36000:
		var p := Vector2(_random.randf_range(-62, 100), _random.randf_range(-70, 142))
		var near := minf(_away_from(_lane, p), _away_from(_street, p))
		var share := 1.0 if near < 7.0 or Rect2(-7.3, -23.5, 16.3, 28.5).grow(4.0).has_point(p) else 0.8 if near < 30.0 else 0.42
		if _random.randf() < share and _is_free(p, 0.08):
			_add_tuft(p, 1.0)
	for line: PackedVector2Array in [_lane, _street]:  # high, against the edge
		for side: float in [1.0, -1.0]:
			for place in _beside(line, 0.34, 0.6, 999.0):
				var p: Vector2 = place[0] + place[1] * side * (1.9 + absf(_random.randfn(0.0, 0.75)))
				if _is_free(p, 0.06):
					_add_tuft(p, 1.18)
	for place in _beside(_lane, 0.5, 3.0, 67.0):  # short, between the wheels
		if (place[2] < 17.0 or place[2] > 33.0) and _random.randf() < 0.8:
			var p: Vector2 = place[0] + place[1] * _random.randf_range(-0.22, 0.22)
			found.append([GRASS, 0, Vector3(p.x, _lane_height(p) - 0.02, p.y), _random.randf_range(-PI, PI), _random.randf_range(0.26, 0.5), 0.45, 1.0])


func _add_tuft(p: Vector2, scale: float) -> void:
	var height := clampf(_random.randfn(0.92, 0.22), 0.6, 1.5) * scale
	_add(GRASS, 0, p, height, clampf(_random.randfn(0.97, 0.18), 0.65, 1.4), 0.0)


func _lane_height(p: Vector2) -> float:
	var line: PackedVector3Array = _world.chalet.lane()
	var nearest := 0
	for k in _lane.size():
		if _lane[k].distance_to(p) < _lane[nearest].distance_to(p):
			nearest = k
	return line[nearest].y - _frame.origin.y


func _lay_rocks() -> void:
	for side: float in [1.0, -1.0]:  # in the bed of the stream and on its banks
		for place in _beside(PackedVector2Array(STREAM), 1.3, 0.0, 999.0):
			if _random.randf() < 0.6:
				var size := _random.randf_range(0.25, 0.75)
				_add(ROCKS, _random.randi_range(6, 11), place[0] + place[1] * side * _random.randf_range(1.2, 2.6), size, size * 1.15, 0.12)
	for place in _beside(_lane, 2.3, 3.0, 60.0):  # the large ones hold the edge of the lane, outside the bends
		for side: float in [1.0, -1.0]:
			var p: Vector2 = place[0] + place[1] * side * _random.randf_range(2.15, 2.5)
			if _random.randf() < 0.45 and _away_from(PackedVector2Array(STREAM), p) > 4.5 and _is_free(p, 0.35):
				var size := _random.randf_range(0.34, 0.6)
				_add(ROCKS, _random.randi_range(6, 11), p, size, size * 1.2, 0.12)


# ------------------------------------------------------------------ the file

## By tile and by layer, packed as chalet_plants.gd reads them.
func packed() -> PackedByteArray:
	var rows := {}
	for plant_found in found:
		var p: Vector3 = _frame * (plant_found[2] as Vector3)
		var cell: Vector2i = _world.scenery.cell_at(p)
		var from_middle := Vector2(p.x - (cell.x + 0.5) * TILE, p.z + (cell.y + 0.5) * TILE)
		var layers: Dictionary = rows.get_or_add(_tile_name(cell), {})
		var row := PackedByteArray()
		row.resize(16)
		var values: Array = [
			from_middle.x * 100.0, (p.y - _frame.origin.y) * 100.0, from_middle.y * 100.0, plant_found[3] * 1000.0, plant_found[4] * 1000.0,
			plant_found[5] * 1000.0, plant_found[1], plant_found[6] * 1000.0]
		for k in values.size():
			row.encode_s16(k * 2, roundi(values[k]))
		layers.get_or_add(plant_found[0], PackedByteArray())
		layers[plant_found[0]].append_array(row)
	var raw := var_to_bytes(rows)
	var out := PackedByteArray()
	out.resize(4)
	out.encode_u32(0, raw.size())
	out.append_array(raw.compress(FileAccess.COMPRESSION_ZSTD))
	return out
