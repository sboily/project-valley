class_name BusStops
extends Node3D
## The posts of the bus stops, with their names and their timetables, and the yellow lines where nobody may park. The
## shelters belong to the scenery (tools/workshop/village/).

const SEEN := 500.0  ## (m)
const LEGIBLE := 160.0  ## the timetables are only in memory this close (m)
const BETWEEN_REVIEWS := 0.5  ## (s)
const POST := Vector2(0.10, 2.86)  ## thickness, height (m)
const CASE := Rect2(-0.25, 1.10, 0.50, 0.75)  ## of the timetable (m)
const PLATE := Rect2(-0.42, 2.58, 0.84, 0.1575)  ## of the name: same shape as the top of the picture (m)
const HEADER := 0.125  ## share of the picture that says the name of the stop
const WOOD := Color(0.27, 0.17, 0.10)
const METAL := Color(0.16, 0.18, 0.21)
const YELLOW := Vector3(0.62, 0.40, 0.02)
const LINE := 0.06  ## half its width (m)

static var _post: ArrayMesh
static var _faces: ArrayMesh  ## the name on both sides, the timetable

var _world: World
var _stands: Dictionary[BusLines.Stop, Node3D] = {}
var _wait := 0.0


func install(world: World) -> void:
	_world = world
	for stop in world.traffic.buses.lines.stops:
		if stop.is_served():
			_stands[stop] = _stand(stop)
			_paint_line(stop)
	Packs.mounted.connect(func(_key: String) -> void: _review_scenery())
	_review_scenery()


## Nothing stands where the scenery is missing.
func _review_scenery() -> void:
	for stop in _stands:
		_stands[stop].visible = _world.closures.is_open(stop.post)


## The stop beside which this place is; nothing if there is none.
func near(place: Vector3, reach: float) -> BusLines.Stop:
	for stop in _stands:
		if stop.post.distance_to(place) < reach and _stands[stop].visible:
			return stop
	return null


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = BETWEEN_REVIEWS
	for stop in _stands:
		var close := _world.players.any(func(player: Player) -> bool: return player.world_position().distance_to(stop.post) < LEGIBLE)
		var faces: MeshInstance3D = _stands[stop].get_node("faces")
		if stop.has_timetable and close != (faces.material_override != null):
			faces.material_override = _printed(BusLines.POSTER % stop.rank) if close else null
			faces.visible = close


# ------------------------------------------------------------------ the post

func _stand(stop: BusLines.Stop) -> Node3D:
	if _post == null:
		_post = _post_mesh()
		_faces = _faces_mesh()
	var stand := Node3D.new()
	stand.transform = Transform3D(Basis(Vector3.UP, stop.facing), stop.post)
	var post := MeshInstance3D.new()
	post.mesh = _post
	post.visibility_range_end = SEEN
	stand.add_child(post)
	var faces := MeshInstance3D.new()
	faces.name = "faces"
	faces.mesh = _faces
	faces.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	faces.visible = false
	stand.add_child(faces)
	add_child(stand)
	return stand


static func _post_mesh() -> ArrayMesh:
	var shapes := TexturedShapes.new()
	var half := POST.x / 2.0
	shapes.box("v_wood", Vector3(-half, 0, -half), Vector3(half, POST.y, half), WOOD)
	for board: Rect2 in [PLATE, CASE]:
		var edge := board.grow(0.018)
		shapes.box("light_pole", Vector3(edge.position.x, edge.position.y, half), Vector3(edge.end.x, edge.end.y, half + 0.035), METAL)
	var back := PLATE.grow(0.018)
	shapes.box("light_pole", Vector3(back.position.x, back.position.y, -half - 0.02), Vector3(back.end.x, back.end.y, -half), METAL)
	return shapes.mesh()


## Parts of the picture of the timetable: its top on both sides of the plate, all of it in the case.
static func _faces_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var front := POST.x / 2.0 + 0.037
	_add_picture(tool, PLATE, front, 1.0, HEADER)
	_add_picture(tool, PLATE, POST.x / 2.0 + 0.022, -1.0, HEADER)
	_add_picture(tool, CASE, front, 1.0, 1.0)
	return tool.commit()


## way: 1 to be seen from the front, -1 from the back; height: share of the picture, from its top.
static func _add_picture(tool: SurfaceTool, board: Rect2, z: float, way: float, height: float) -> void:
	var corners: Array[Vector2] = [board.position, Vector2(board.end.x, board.position.y), board.end, Vector2(board.position.x, board.end.y)]
	for k: int in [0, 2, 1, 0, 3, 2]:
		var corner := corners[k]
		tool.set_normal(Vector3(0, 0, way))
		tool.set_uv(Vector2(inverse_lerp(board.position.x, board.end.x, corner.x), inverse_lerp(board.end.y, board.position.y, corner.y) * height))
		tool.add_vertex(Vector3(corner.x * way, corner.y, z * way))


static func _printed(file: String) -> Material:
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/plain.gdshader")
	if ResourceLoader.exists(file):
		material.set_shader_parameter("image", load(file))
	material.set_shader_parameter("tint", Color(0.8, 0.8, 0.8))
	material.set_shader_parameter("roughness", 0.35)
	material.set_shader_parameter("reflector", 0.25)
	return material


# ------------------------------------------------------------------ the yellow line

func _paint_line(stop: BusLines.Stop) -> void:
	if stop.zigzag.size() < 2:
		return
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_color(Color(LINE / 0.5, 0, 0))
	tool.set_normal(Vector3.UP)
	var margin := LINE + 0.04
	for k in stop.zigzag.size() - 1:
		var from := stop.zigzag[k] - stop.zigzag[0]
		var to := stop.zigzag[k + 1] - stop.zigzag[0]
		var along := (to - from).normalized()
		var right := along.cross(Vector3.UP).normalized() * margin
		from -= along * LINE * 0.6  # the corners are filled
		to += along * LINE * 0.6
		var corners: Array[Vector3] = [from + right, to + right, to - right, from - right]
		for corner: int in [0, 2, 1, 0, 3, 2]:
			tool.set_uv(Vector2(margin if corner < 2 else -margin, 0.0))
			tool.add_vertex(corners[corner] + Vector3.UP * 0.012)
	var line := MeshInstance3D.new()
	line.mesh = tool.commit()
	line.material_override = _yellow()
	line.position = stop.zigzag[0]
	line.visibility_range_end = 250.0
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(line)


static func _yellow() -> Material:
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/road_paint.gdshader")
	material.set_shader_parameter("colour", YELLOW)
	return material
