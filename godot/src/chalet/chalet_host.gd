class_name ChaletHost
extends MeshInstance3D
## The person who waits for the player at the door of the chalet, and hands them the keys. Looks towards +z. Their shape and
## their motions are made by the workshop (tools/workshop/people/host.py) and come with the game itself.

enum {STAND, WAVE, WALK, TALK, GIVE}  ## in the order of the workshop
const FOLDER := "res://people/"
const NAME := "host"
const BLEND := 0.35  ## from one motion to the next (s)
const LOOPED: Array[int] = [STAND, WALK, TALK]
const BRASS := Color(0.50, 0.33, 0.09)
const TAG := Color(0.33, 0.03, 0.025)

static var _figure: Figures.Figure

var _motion := STAND
var _row := 0.0  ## of the picture of the motion
var _previous := 0.0  ## the one that the previous motion ended with
var _blend := 0.0
var _keys := MeshInstance3D.new()


func _init() -> void:
	if _figure == null:
		var figures := Figures.new()
		figures.read(FOLDER, NAME)
		_figure = figures.all[0]
	mesh = _figure.meshes[0]
	_keys.mesh = _draw_keys()
	_keys.scale = Vector3.ONE * 1.25
	add_child(_keys)
	play(STAND)
	live(0.0)


func play(motion: int) -> void:
	_previous = _row
	_blend = 1.0
	_motion = motion
	_row = _figure.motions[motion].first


func is_playing(motion: int) -> bool:
	return _motion == motion


## Some motions begin again and again, the others end with their last picture.
func live(delta: float) -> void:
	var motion := _figure.motions[_motion]
	_row += motion.rate * delta
	if _motion in LOOPED:
		_row = motion.first + fposmod(_row - motion.first, motion.last - motion.first)
	_row = minf(_row, motion.last)
	_blend = move_toward(_blend, 0.0, delta / BLEND)
	set_instance_shader_parameter("pose", Vector4(_row, _previous, _blend, 1.0))
	_keys.visible = _motion == GIVE
	if _keys.visible:
		var k := _row - motion.first
		_keys.position = motion.grips[int(k)].lerp(motion.grips[mini(int(k) + 1, motion.grips.size() - 1)], fposmod(k, 1.0))


## A ring, two keys and a tag of wood, hanging from the fingers.
static func _draw_keys() -> ArrayMesh:
	var shapes := PaintedShapes.new()
	shapes.use(PaintedShapes.STEEL, 0.9, 0.25)
	var ring := PackedVector3Array()
	for k in 15:
		ring.append(Vector3(sin(TAU * k / 14.0) * 0.016, cos(TAU * k / 14.0) * 0.016 - 0.012, 0))
	shapes.rod(ring, 0.0014, 5)
	for k in 2:
		var turned := Basis(Vector3.BACK, -0.35 + 0.5 * k)
		var foot := Vector3(0, -0.026, 0.004 * k)
		shapes.use(BRASS if k else PaintedShapes.STEEL, 0.85, 0.3)
		shapes.tube(foot + turned * Vector3(0, -0.008, -0.001), foot + turned * Vector3(0, -0.008, 0.001), 0.011, 0.011, 12)
		shapes.box(foot + turned * Vector3(0, -0.034, 0), Vector3(0.006, 0.036, 0.0022), turned)
		for tooth in 3:
			shapes.box(foot + turned * Vector3(0.005, -0.034 - tooth * 0.007, 0), Vector3(0.006, 0.0035, 0.002), turned)
	shapes.use(TAG, 0.0, 0.6).box(Vector3(0.004, -0.062, -0.006), Vector3(0.034, 0.06, 0.007), Basis(Vector3.BACK, 0.1))
	return shapes.mesh(ChaletRooms.paint())
