class_name ChaletLane
extends Node3D
## The lane that climbs to the chalet from the last house of the hamlet: two ruts of packed gravel with grass between them
## (track.gdshader), a timber bridge over the stream, and what stands beside it: pillars and a gate where it begins, fences, water
## bars, lanterns, a hollowed trunk where water runs, a bench. Same axes as chalet_house.gd. "Right" is for someone who drives up.

const HALF_WIDTH := 1.7  ## (m)
const FOOT := 2.45  ## of the banks, from the middle (m)
const SECTION: Array[Vector2] = [  ## across: distance from the middle, height over the lane (m)
	Vector2(-1.7, 0.0), Vector2(-1.1, 0.006), Vector2(-0.78, -0.026), Vector2(-0.44, 0.012), Vector2(0, 0.032), Vector2(0.44, 0.012), Vector2(0.78, -0.026),
	Vector2(1.1, 0.006), Vector2(1.7, 0.0)]
const MELTS := Vector2(0.10, 0.20)  ## a bank lower than this leaves room for the meadow, one higher does not (m)
const DECK := 0.16  ## thickness of the bridge (m)
const SIDE := 1.55  ## its railings, from the middle (m)
const FENCE := 2.65  ## from the middle (m)
const PILLARS := 3.2  ## where they stand, along the lane (m), as what follows
const BOARD := 1.3
const BARS: Array[float] = [10.0, 37.5, 45.0, 53.0]
const LIGHTS: Array[float] = [14.5, 34.0, 43.0, 52.0]
const TROUGH := 57.0
const PILE := 37.0
const BENCH := 16.0
const GRAVEL := Color(0.205, 0.178, 0.138)
const PLANK := Color(0.21, 0.125, 0.07)
const SETTS := Color(0.34, 0.32, 0.29)
const WORN := Color(0.120, 0.085, 0.058)  ## wood that has been out in all weathers

var lanterns := ChaletLanterns.new()
var _line: PackedVector3Array  ## the middle, every metre
var _bridge: Vector2i  ## its first and last points
var _verges: Array  ## height of the ground at the foot of the banks, left then right, at each point (m)
var _spots: Dictionary  ## name of a thing that stands elsewhere -> where


## line: the middle, in the axes of the chalet; table: see chalet_site.gd.
func _init(line: PackedVector3Array, table: Dictionary) -> void:
	_line = line
	_bridge = Vector2i(int(table.bridge[0]), int(table.bridge[1]))
	_verges = table.verges
	_spots = table.spots
	var body := StaticBody3D.new()
	body.collision_layer = Car.GROUND_LAYER
	body.collision_mask = 0
	add_child(body)
	var track := _show(_track()).mesh
	var shapes := TexturedShapes.new()
	_add_bridge(shapes)
	for run in _fences():
		ChaletCarpentry.add_fence(shapes, run)
		for k in run.size() - 1:
			ChaletCarpentry.add_barrier(body, run[k], run[k + 1], 1.0, 0.14)
	_add_entrance(shapes, body)
	_add_bars(shapes)
	_add_pile(shapes, body)
	_add_trough(shapes, body)
	_add_bench(shapes)
	_add_signpost(shapes)
	_show(shapes.mesh())
	for at in LIGHTS:
		lanterns.add_on_post(_beside(at, 2.35), 0.62, 0.75, 6.5)
	lanterns.build()
	add_child(lanterns)
	_carry_the_cars(body, track)


func _show(mesh: Mesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.visibility_range_end = ChaletSite.SEEN
	add_child(node)
	return node


# ------------------------------------------------------------------ places along the lane

## Towards the right, level.
func _aside(k: int) -> Vector3:
	return _along(k).cross(Vector3.UP)


func _along(k: int) -> Vector3:
	return ((_line[mini(k + 1, _line.size() - 1)] - _line[maxi(k - 1, 0)]) * Vector3(1, 0, 1)).normalized()


## The middle of the lane, this far from its beginning (m).
func _middle(at: float) -> Vector3:
	var k := clampi(floori(at), 0, _line.size() - 2)
	return _line[k].lerp(_line[k + 1], at - k)


## On the ground beside the lane, to the right or to the left (negative).
func _beside(at: float, distance: float) -> Vector3:
	var k := clampi(floori(at), 0, _line.size() - 2)
	var side := int(distance > 0.0)
	var place := _middle(at) + _aside(roundi(at)) * distance
	place.y = lerpf(_verges[k][side], _verges[k + 1][side], at - k)
	return place


## There, with +z along the lane, upwards.
func _frame_at(at: float, distance: float) -> Transform3D:
	return Transform3D(Basis.looking_at(-_along(roundi(at))), _beside(at, distance))


# ------------------------------------------------------------------ the ground

func _track() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in _line.size() - 1:
		if k >= _bridge.x and k < _bridge.y:
			continue
		var here := _across(k)
		var next := _across(k + 1)
		for i in here.size() - 1:
			var corners: Array[Array] = [here[i], next[i], next[i + 1], here[i + 1]]
			for n: int in [0, 1, 2, 0, 2, 3]:  # clockwise, seen from above
				surface.set_color(corners[n][2])
				surface.set_uv(corners[n][1])
				surface.add_vertex(corners[n][0])
	surface.index()
	surface.generate_normals()
	var mesh := surface.commit()
	mesh.surface_set_material(0, Materials.named("track"))
	return mesh


## The points of a section, from left to right: place, then UV and colour as track.gdshader wants them. At both ends of the
## lane and by the bridge, it is flat.
func _across(k: int) -> Array[Array]:
	var flat := mini(mini(k, _line.size() - 1 - k), mini(absi(k - _bridge.x), absi(k - _bridge.y)))
	var worn := clampf((flat - 0.5) / 2.5, 0.0, 1.0)
	var aside := _aside(k)
	var points: Array[Array] = []
	for p in SECTION:
		points.append([_line[k] + aside * p.x + Vector3.UP * p.y * worn, Vector2(p.x, 0.0), GRAVEL])
	for side: int in [0, 1]:
		var sign_ := side * 2 - 1
		var foot := _line[k] + aside * FOOT * sign_
		foot.y = minf(_verges[k][side], _line[k].y) - 0.07
		var high := smoothstep(MELTS.x, MELTS.y, _line[k].y - _verges[k][side])
		points[-side][2] = Color(GRAVEL, high)
		var end := [foot, Vector2(FOOT * sign_, 1.0), Color(GRAVEL, high)]
		if side == 0:
			points.push_front(end)
		else:
			points.append(end)
	return points


# ------------------------------------------------------------------ the bridge

func _add_bridge(shapes: TexturedShapes) -> void:
	for k in range(_bridge.x, _bridge.y):
		var along := _line[k + 1] - _line[k]
		for plank in 5:
			var middle := _line[k] + along * (plank + 0.5) / 5.0 + Vector3.DOWN * DECK / 2.0
			var aside := _aside(k) * (HALF_WIDTH + 0.05)
			var shade := 0.85 + 0.3 * fposmod((k * 5 + plank) * 0.618, 1.0)
			shapes.beam("v_wood", middle - aside, middle + aside, Vector2(0.185, DECK), PLANK * shade)
	var from := _line[_bridge.x]
	var to := _line[_bridge.y]
	for side: float in [-1.15, 0.0, 1.15]:  # the trunks that carry it
		var shift := _aside(_bridge.x) * side + Vector3.DOWN * (DECK + 0.21)
		shapes.beam("v_wood", from + shift, to + shift, Vector2(0.36, 0.42), ChaletHouse.BROWN)
	for end: int in [_bridge.x, _bridge.y]:
		_add_abutment(shapes, end)


func _add_abutment(shapes: TexturedShapes, end: int) -> void:
	var out := (_line[end] - _line[(_bridge.x + _bridge.y) / 2]).normalized() * Vector3(1, 0, 1)
	var aside := _aside(end) * (HALF_WIDTH + 0.25)
	var near := _line[end] - out * 0.25 + Vector3.DOWN * (DECK + 0.02)
	var far := _line[end] + out * 0.9 + Vector3.DOWN * (DECK - 0.1)
	var corners: Array[Vector3] = [near - aside, near + aside, far + aside, far - aside]
	if end == _bridge.y:
		corners = [near + aside, near - aside, far - aside, far + aside]
	for k in 4:
		var a := corners[k]
		var b := corners[(k + 1) % 4]
		shapes.face("v_stone", [b + Vector3.DOWN * 2.6, a + Vector3.DOWN * 2.6, a, b], ChaletHouse.STONE * 0.85)
		shapes.face("v_stone", [a + Vector3.DOWN * 2.6, b + Vector3.DOWN * 2.6, b, a], ChaletHouse.STONE * 0.85)
	shapes.face("v_stone", [corners[3], corners[2], corners[1], corners[0]], ChaletHouse.STONE)
	shapes.face("v_stone", corners, ChaletHouse.STONE)


# ------------------------------------------------------------------ what stands beside it

## Along the bridge, above the stream before it, and on the side of the valley after it.
func _fences() -> Array[PackedVector3Array]:
	var runs: Array[PackedVector3Array] = []
	for side: float in [1.0, -1.0]:
		var run := PackedVector3Array()
		for k in range(maxi(_bridge.x - 3, 0), mini(_bridge.y + 4, _line.size())):
			run.append(_line[k] + _aside(k) * side * (SIDE if k >= _bridge.x and k <= _bridge.y else SIDE + 0.25))
		runs.append(run)
	for stretch: Vector2 in [Vector2(7.0, 15.0), Vector2(36.0, 62.0)]:
		var run := PackedVector3Array()
		for n in roundi((stretch.y - stretch.x) / 2.0) + 1:
			run.append(_beside(stretch.x + n * 2.0, -FENCE))
		runs.append(run)
	return runs


## Setts where the asphalt ends, two dry-stone pillars, a gate that stays open, and the name of the place.
func _add_entrance(shapes: TexturedShapes, body: StaticBody3D) -> void:
	var from := _middle(0.15) + Vector3.UP * 0.018
	var to := _middle(1.55) + Vector3.UP * 0.018
	var aside := _aside(0) * (HALF_WIDTH + 0.12)
	shapes.lay("setts", [from - aside, from + aside, to + aside, to - aside], SETTS, aside.normalized() * 0.55)
	for side: float in [-1.0, 1.0]:
		var place := _frame_at(PILLARS, side * 2.3)
		_add_pillar(shapes, place)
		ChaletCarpentry.add_barrier(body, place * Vector3(0, 0, -0.3), place * Vector3(0, 0, 0.3), 1.3, 0.6)
		lanterns.add(place * Vector3(0, 1.62, 0), Vector3(0, 0.3, 0), 1.0, 7.0)
	var gate := _frame_at(PILLARS + 0.5, -2.35)
	for height: float in [0.35, 0.62, 0.89, 1.16]:
		ChaletCarpentry.add_log(shapes, gate * Vector3(0, height, 0), gate * Vector3(0, height, 3.0), 0.035, WORN)
	for z: float in [0.05, 2.95]:
		ChaletCarpentry.add_log(shapes, gate * Vector3(0, 0.22, z), gate * Vector3(0, 1.3, z), 0.045, WORN)
	ChaletCarpentry.add_log(shapes, gate * Vector3(0.05, 0.36, 2.9), gate * Vector3(0.05, 1.16, 0.1), 0.03, WORN)
	_add_board(shapes)


static func _add_pillar(shapes: TexturedShapes, place: Transform3D) -> void:
	var half := 0.31
	var outline: Array[Vector3] = [Vector3(-half, 0, half), Vector3(half, 0, half), Vector3(half, 0, -half), Vector3(-half, 0, -half)]
	var deep := Vector3.DOWN * 0.5
	var high := Vector3.UP * 1.32
	for k in 4:
		var a := outline[k]
		var b := outline[(k + 1) % 4]
		shapes.face("v_stone", [place * (a + deep), place * (b + deep), place * (b + high), place * (a + high)], ChaletHouse.STONE * 0.95)
	shapes.beam("v_stone", place * Vector3(0, 1.37, -0.38), place * Vector3(0, 1.37, 0.38), Vector2(0.76, 0.10), ChaletHouse.STONE * 1.1)


## The name, on a board hung under a small roof, facing those who drive up.
func _add_board(shapes: TexturedShapes) -> void:
	var place := _frame_at(BOARD, 2.9).rotated_local(Vector3.UP, PI)
	for x: float in [-0.72, 0.72]:
		ChaletCarpentry.add_log(shapes, place * Vector3(x, -0.4, 0), place * Vector3(x, 1.72, 0), 0.06)
	shapes.beam("v_wood", place * Vector3(-0.64, 1.18, 0.02), place * Vector3(0.64, 1.18, 0.02), Vector2(0.05, 0.42), ChaletHouse.BROWN)
	ChaletCarpentry.add_log(shapes, place * Vector3(-0.95, 1.66, 0), place * Vector3(0.95, 1.66, 0), 0.05)
	for side: float in [-1.0, 1.0]:  # the two slopes of the roof
		var ridge := [place * Vector3(-1.0, 1.84, 0), place * Vector3(1.0, 1.84, 0)]
		var eaves := [place * Vector3(-1.0, 1.66, 0.30 * side), place * Vector3(1.0, 1.66, 0.30 * side)]
		var slope: Array = [eaves[0], eaves[1], ridge[1], ridge[0]]
		for turned: bool in [false, true]:
			shapes.face("v_shingle", slope if turned == (side < 0.0) else [slope[3], slope[2], slope[1], slope[0]], Color(0.20, 0.15, 0.11))
	var words := ChaletCarpentry.letters(ChaletSite.NAME, 0.17)
	words.transform = place.translated_local(Vector3(0, 1.18, 0.05))
	add_child(words)


## Two logs sunk across the lane send the rain into the ditch.
func _add_bars(shapes: TexturedShapes) -> void:
	for at in BARS:
		for shift: float in [0.0, 0.2]:
			var middle := _middle(at + shift) + Vector3.DOWN * 0.03
			var aside := (_aside(roundi(at)) + _along(roundi(at)) * 0.22) * (HALF_WIDTH - 0.05)
			ChaletCarpentry.add_log(shapes, middle - aside, middle + aside, 0.07, WORN)


## Trunks that wait for the saw.
func _add_pile(shapes: TexturedShapes, body: StaticBody3D) -> void:
	var place := _frame_at(PILE, 4.1)
	for row in 3:
		for n in 4 - row:
			var x := (n - (3 - row) / 2.0) * 0.41
			var start := 0.12 * sin(row * 5.0 + n * 2.3)
			var y := 0.16 + row * 0.345
			var bark := ChaletCarpentry.BARK * (0.85 + 0.12 * (n + row))
			ChaletCarpentry.add_log(shapes, place * Vector3(x, y, start), place * Vector3(x, y, 3.6 + start * 0.7), 0.2, bark, 11)
	ChaletCarpentry.add_barrier(body, place * Vector3(0, 0, 0.1), place * Vector3(0, 0, 3.6), 1.0, 1.6)


## A trunk made hollow, and the water of a spring that runs into it.
func _add_trough(shapes: TexturedShapes, body: StaticBody3D) -> void:
	var place := _frame_at(TROUGH, 3.5)
	var length := 1.35
	for z: float in [-0.85, 0.85]:
		shapes.beam("v_stone", place * Vector3(-0.36, 0.05, z), place * Vector3(0.36, 0.05, z), Vector2(0.34, 0.42), ChaletHouse.STONE)
	shapes.beam("v_wood", place * Vector3(0, 0.32, -length), place * Vector3(0, 0.32, length), Vector2(0.62, 0.12), ChaletHouse.BROWN)
	for x: float in [-0.3, 0.3]:
		ChaletCarpentry.add_log(shapes, place * Vector3(x, 0.45, -length), place * Vector3(x, 0.45, length), 0.11, WORN)
		ChaletCarpentry.add_log(shapes, place * Vector3(x, 0.60, -length), place * Vector3(x, 0.60, length), 0.08, WORN)
	for z: float in [-length + 0.05, length - 0.05]:
		shapes.beam("v_wood", place * Vector3(-0.3, 0.5, z), place * Vector3(0.3, 0.5, z), Vector2(0.1, 0.36), ChaletHouse.BROWN)
	ChaletCarpentry.add_log(shapes, place * Vector3(0.62, -0.3, -0.9), place * Vector3(0.62, 1.25, -0.9), 0.12, WORN, 9)
	ChaletCarpentry.add_log(shapes, place * Vector3(0.70, 1.02, -0.9), place * Vector3(0.12, 0.96, -0.9), 0.04, WORN)
	var water := PaintedShapes.new()
	water.use(Color(0.03, 0.045, 0.045), 0.3, 0.05).polygon([
		place * Vector3(-0.24, 0.58, length - 0.1), place * Vector3(0.24, 0.58, length - 0.1), place * Vector3(0.24, 0.58, -length + 0.1),
		place * Vector3(-0.24, 0.58, -length + 0.1)])
	water.use(Color(0.55, 0.62, 0.65), 0.0, 0.1).tube(place * Vector3(0.10, 0.95, -0.9), place * Vector3(0.05, 0.57, -0.9), 0.014, 0.02, 6)
	var surface := _show(water.mesh(ChaletRooms.paint()))
	surface.visibility_range_end = ChaletSite.SMALL
	ChaletCarpentry.add_barrier(body, place * Vector3(0, 0, -length), place * Vector3(0, 0, length), 0.7, 0.8)


## Half a trunk, in front of the stream.
func _add_bench(shapes: TexturedShapes) -> void:
	var place := _frame_at(BENCH, 3.3)
	shapes.beam("v_wood", place * Vector3(0, 0.44, -0.85), place * Vector3(0, 0.44, 0.85), Vector2(0.40, 0.09), WORN * 1.3)
	shapes.beam("v_wood", place * Vector3(0.24, 0.80, -0.85), place * Vector3(0.24, 0.80, 0.85), Vector2(0.05, 0.26), WORN * 1.3)
	for z: float in [-0.6, 0.6]:
		ChaletCarpentry.add_log(shapes, place * Vector3(-0.05, -0.2, z), place * Vector3(-0.05, 0.42, z), 0.11, WORN)
		ChaletCarpentry.add_log(shapes, place * Vector3(0.28, -0.2, z), place * Vector3(0.28, 0.94, z), 0.05, WORN)


## At the crossroads at the bottom of the street: an arrow towards the chalet, read from both sides.
func _add_signpost(shapes: TexturedShapes) -> void:
	var spot: Array = _spots.signpost
	var place := Transform3D(Basis(Vector3.UP, float(spot[3])), Vector3(spot[0], spot[1], spot[2]))
	ChaletCarpentry.add_log(shapes, place * Vector3(0, -0.4, 0), place * Vector3(0, 2.15, 0), 0.06)
	var arrow: Array[Vector2] = [Vector2(-0.80, 1.86), Vector2(-0.62, 1.69), Vector2(0.55, 1.69), Vector2(0.55, 2.03), Vector2(-0.62, 2.03)]
	for side: float in [1.0, -1.0]:
		var face := PackedVector3Array()
		for p in arrow:
			face.append(place * Vector3(p.x, p.y, 0.095 if side > 0.0 else 0.055))
		if side < 0.0:
			face.reverse()
		shapes.face("v_wood", face, ChaletHouse.BROWN)
		var words := ChaletCarpentry.letters(ChaletSite.NAME, 0.13)
		words.transform = place * Transform3D(Basis(Vector3.UP, 0.0 if side > 0.0 else PI), Vector3(-0.05, 1.86, 0.10 if side > 0.0 else 0.05))
		add_child(words)


# ------------------------------------------------------------------ what carries the cars

func _carry_the_cars(body: StaticBody3D, track: Mesh) -> void:
	var faces := track.get_faces()
	for k in range(_bridge.x, _bridge.y):
		var a := _aside(k) * (HALF_WIDTH + 0.05)
		var b := _aside(k + 1) * (HALF_WIDTH + 0.05)
		faces.append_array([_line[k] - a, _line[k + 1] - b, _line[k + 1] + b, _line[k] - a, _line[k + 1] + b, _line[k] + a])
	var floor_shape := CollisionShape3D.new()
	floor_shape.shape = ConcavePolygonShape3D.new()
	floor_shape.shape.backface_collision = true
	floor_shape.shape.set_faces(faces)
	body.add_child(floor_shape)
