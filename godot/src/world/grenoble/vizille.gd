class_name Vizille
## The roundabout and the direct slip road share the same approach. Work in a horizontal
## frame at the narrowest part of the ring: the planted centre is not on the route axis.
const STATION := 17064
const CENTRE := Vector3(3.47, 0, -17.04)
const LEAVES := [Color(0.52, 0.61, 0.42, 0.18), Color(0.78, 0.77, 0.56, 0.31), Color(0.48, 0.57, 0.46, 0.15)]
# Outer painted edge at six-metre intervals from 17 028 m. The roadway is made
# from two meshes, the latter extending up to 5.5 m past the route's nominal edge.
const OUTSIDE := [3.55, 4.12, 4.90, 5.89, 7.01, 8.32, 9.16, 8.49, 6.88, 5.28, 4.03, 3.55]
const BYPASS := Vector2i(17004, 17142)
var _b: StreetBlocks


static func edge(m: float) -> float:
	var t := clampf((m - 17028.0) / 6.0, 0.0, OUTSIDE.size() - 1.001)
	return lerpf(OUTSIDE[int(t)], OUTSIDE[int(t) + 1], t - int(t))


static func slip_lane(m: float) -> float:
	return edge(m) - 1.77


## The direct lane is outside the nominal width of the roundabout mesh.
## Keep assisted driving, jumps and traffic on the same side of the island.
static func align(path: RoadPath) -> void:
	var offsets := PackedFloat32Array()
	for m in range(BYPASS.x, BYPASS.y + 1, 6):
		var blend := smoothstep(BYPASS.x, 17028, m) * (1.0 - smoothstep(17100, BYPASS.y, m))
		offsets.append(lerpf(path.offset_at(RoadPath.OUTBOUND, m / path.spacing), slip_lane(m), blend))
	path.refit(path.axis, roundi(BYPASS.x / path.spacing), offsets, RoadPath.OUTBOUND)


func draw(blocks: StreetBlocks, road: Transform3D) -> void:
	_b = blocks
	_b.frame = road.translated_local(CENTRE)
	_apron()
	# Keep the chevrons around the apron visible over the low outer planting.
	for j in 35:
		var a := j * TAU / 35
		var r := 9.2 + sin(j * 3.8) * 0.55
		var at := Vector3(cos(a) * r, 0, sin(a) * r)
		at.y = _level(at) - 0.21
		_shrub(at, j, 1.15 + 0.3 * cos(j * 3.3))
	for j in 12:
		var a := j * 0.34 - 1.8
		var at := Vector3(5.3 * cos(a), 0, 5.3 * sin(a))
		at.y = _level(at) - 0.25
		_shrub(at, j, 2.45 + sin(j * 2.3) * 0.56)
	for tree: Vector3 in [Vector3(2.3, 10.1, -3.1), Vector3(4.5, 7.6, 1.6), Vector3(-2.2, 6.3, -5.2)]:
		var at := Vector3(tree.x, 0, tree.z)
		at.y = _level(at) - 0.48
		var size := Vector3(0.57, 1, 0.57) * tree.y
		var shape := Basis(Vector3.UP, tree.x).scaled(size)
		_b.place("tree", Transform3D(shape, at), Color(0.77, 0.78, 0.63, 0.68))
	# A low stone wall faces the arriving driver, above the rising lawn.
	_b.frame *= Transform3D(Basis(Vector3.UP, -0.84), Vector3(-3.87, 0, 3.85))
	for j in range(-5, 6):
		var x := j * 0.96
		var y := 1.41 - x * x * 0.016
		var z := -x * x * 0.051
		var local := _b.frame
		_b.frame = local.translated_local(Vector3(x, 0, z)).rotated_local(Vector3.UP, atan(x * 0.102))
		_b.box(0, y - 0.79, 0, 1.05, 1.50, 0.82, Color("817a69").lightened(0.035 * (j % 3)), "stone")
		_b.box(0, y, 0, 1.03, 0.14, 0.94, Color("c2b9a2"), "coping")
		_b.frame = local
	_b.box(0, 1.35, -0.77, 8.82, 0.39, 0.89, Color("485653"), "coping")
	_b.sign("VIZILLE", 0, 2.24, -0.52, 8.6, 1.53)
	# Face the pointed end of the splitter with a reflector on a flexible bollard.
	_b.frame = road.translated_local(Vector3(-2.51, 0, 4.97))
	_b.post(0, 0.27, 0, 0.36, 0.23, Color("585950"))
	_b.post(0, 0.71, 0, 0.22, 0.91, Color("387d67"))
	for y: float in [0.83, 1.05]:
		_b.post(0, y, 0, 0.23, 0.14, StreetBlocks.IVORY)
	# A second marker and a narrow bed of grasses follow the raised refuge.
	_b.frame = road.translated_local(Vector3(3.51, 0.06, 4.92))
	_b.post(0, 0.53, 0, 0.18, 0.87, StreetBlocks.IRON)
	_b.post(0, 0.83, 0, 0.19, 0.19, StreetBlocks.IVORY)
	for j in 9:
		var shape := Basis(Vector3.UP, j * 1.43).scaled(Vector3(0.94, 0.41 + 0.08 * sin(j), 0.53))
		var at := Vector3(-1.95 + j * 0.55, 0.08, 4.99)
		_b.frame = road
		_b.place("bush", Transform3D(shape, at), LEAVES[j % 3])
	_b.frame = road


## The surveyed island slopes down towards the houses, with a low mound in the middle.
func _level(p: Vector3) -> float:
	return 1.45 + p.x * 0.018 + p.z * 0.032 - 0.151 * p.length()


func _shrub(at: Vector3, j: int, h: float) -> void:
	var shape := Basis(Vector3.UP, j * 0.78).scaled(Vector3(2.37, h, 2.18))
	_b.place("bush", Transform3D(shape, at), LEAVES[j % LEAVES.size()])


## The original pavement has long chords on the inside of the bend. The stone lip
## follows a circle and the changing height of the surveyed rim, below the signs.
func _apron() -> void:
	var levels := [0.12, 0.21, 0.21, 0.17, 0.11, 0.02, -0.15, -0.33, -0.41, -0.55, -0.65, -0.63, -0.54, -0.39, -0.24, -0.05, 0.12]
	var origin := _b.frame
	for j in 96:
		var angle := TAU * j / 96.0
		var i := j / 6
		var h := lerpf(levels[i], levels[i + 1], (j % 6) / 6.0)
		var point := Vector3(0.35 + cos(angle) * 13.25, h, 0.17 + sin(angle) * 13.25)
		_b.frame = origin.translated_local(point).rotated_local(Vector3.UP, PI * 0.5 - angle)
		_b.frame.basis.x.y = (levels[i] - levels[i + 1]) / 5.2
		_b.box(0, -0.13, 0, 0.91, 0.38, 0.86, Color("a69784"), "slab")
		_b.box(0, -0.09, 0.43, 0.907, 0.30, 0.19, Color("dcd5c4"), "coping")
	_b.frame = origin
