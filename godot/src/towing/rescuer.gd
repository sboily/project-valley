class_name Rescuer
extends MeshInstance3D
## The person who comes with the breakdown lorry, a jerrycan in the right hand. Looks towards +z. Their shape, their
## motions and where these take the jerrycan are made by the workshop (tools/workshop/people/rescuer.py) and come with
## the game itself, not with the scenery.

enum {CARRY, POUR, WAVE}  ## in the order of the workshop
const FOLDER := "res://people/"
const NAME := "rescuer"
const BLEND := 0.35  ## from one motion to the next (s)
const TIPPED := 0.85  ## the fuel flows when the jerrycan is tipped further than this (rad)
const SPOUT := 0.012  ## radius (m)
const SPOUT_LENGTHS := 16
const IN_NECK := 0.03  ## the spout goes this far into it (m)
const HANGING := Vector3(0, -0.17, 0.075)  ## where the end of the spout hangs, from the mouth, along the jerrycan (m)

static var _figure: Figures.Figure

var neck := Transform3D()  ## end of the filler neck, in the frame of the figure: z is the way out
var _motion := CARRY
var _row := 0.0  ## of the picture of the motion
var _previous := 0.0  ## the one that the previous motion ended with
var _blend := 0.0
var _tip := 0.0  ## of the jerrycan (rad)
var _jerrycan := MeshInstance3D.new()
var _spout := MeshInstance3D.new()


func _init() -> void:
	if _figure == null:
		var figures := Figures.new()
		figures.read(FOLDER, NAME)
		_figure = figures.all[0]
	mesh = _figure.meshes[0]
	_row = _figure.motions[CARRY].first
	_jerrycan.mesh = Jerrycan.mesh()
	add_child(_jerrycan)
	_spout.material_override = PumpHose.rubber()
	add_child(_spout)
	live(0.0)


func play(motion: int) -> void:
	_previous = _row
	_blend = 1.0
	_motion = motion
	_row = _figure.motions[motion].first


## How fast they go when their feet do not slip (m/s).
static func pace() -> float:
	return _figure.motions[CARRY].pace


## How long a motion lasts (s).
static func duration(motion: int) -> float:
	var of := _figure.motions[motion]
	return (of.last - of.first) / of.rate


func is_pouring() -> bool:
	return _tip > TIPPED


## The first motion begins again and again, the others end with their last picture.
func live(delta: float) -> void:
	var motion := _figure.motions[_motion]
	_row += motion.rate * delta
	if _motion == CARRY:
		_row = motion.first + fposmod(_row - motion.first, motion.last - motion.first)
	_row = minf(_row, motion.last)
	_blend = move_toward(_blend, 0.0, delta / BLEND)
	set_instance_shader_parameter("pose", Vector4(_row, _previous, _blend, 1.0))
	var held := _held(_row).lerp(_held(_previous), _blend)
	_tip = held.w
	_jerrycan.transform = Transform3D(Basis(Vector3.RIGHT, _tip), Vector3(held.x, held.y, held.z))
	_draw_spout()


## Where the jerrycan is in this picture, and how far it is tipped.
static func _held(row: float) -> Vector4:
	for motion in _figure.motions:
		if row <= motion.last:
			var k := int(row - motion.first)
			var next := mini(k + 1, motion.grips.size() - 1)
			var share := row - motion.first - k
			var place := motion.grips[k].lerp(motion.grips[next], share)
			return Vector4(place.x, place.y, place.z, lerpf(motion.tips[k], motion.tips[next], share))
	return Vector4.ZERO


## A flexible one: it hangs along the jerrycan, then reaches for the tank.
func _draw_spout() -> void:
	var mouth := _jerrycan.transform * Jerrycan.MOUTH
	var out := _jerrycan.basis * Jerrycan.OUT
	var end := _jerrycan.transform * (Jerrycan.MOUTH + HANGING)
	var into := _jerrycan.basis * Vector3.DOWN
	var share := smoothstep(0.35, TIPPED, _tip)
	end = end.lerp(neck * Vector3(0, 0, -IN_NECK), share)
	into = into.lerp(-neck.basis.z, share).normalized()
	var reach := mouth.distance_to(end) * 0.45
	var axis: Array[Vector3] = []
	for k in SPOUT_LENGTHS + 1:
		axis.append(mouth.bezier_interpolate(mouth + out * reach, end - into * reach, end, float(k) / SPOUT_LENGTHS))
	_spout.mesh = PumpHose.tube(axis, SPOUT)
