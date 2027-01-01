class_name PhotoFamily
extends Node3D
## The family in front of the car: a woman and a man of the scenery's passers-by, and the girl who comes with the program
## (tools/workshop/people/child.py). They look towards +z, and stand around the origin.

enum {STAND, WAVE, CHEER}  ## motions of the girl, in the order of the workshop
const FOLDER := "res://people/"
const CHILD := "child"
## Who they are: the same for the whole journey. [dressed for the winter, dressed for the summer]: numbers in the cast of the workshop
## (tools/workshop/people/cast.py).
const MOTHER: Array[int] = [0, 5]
const FATHER: Array[int] = [8, 14]
const PLACES: Array[Vector3] = [Vector3(-0.72, 0, 0.0), Vector3(0.66, 0, -0.12), Vector3(-0.02, 0, 0.42)]  ## the mother, the father, the girl (m)
const TURNS: Array[float] = [0.12, -0.02, 0.0]  ## towards each other (rad)
const BLEND := 0.35  ## from one motion to the next (s)

static var _child: Figures.Figure

var _people: Array[MeshInstance3D] = []
var _motions: Array[Figures.Motion] = []  ## what each one does
var _rows := PackedFloat32Array()  ## picture of this motion
var _before := Vector2.ZERO  ## the girl: picture that her previous motion ended with, and what is left of it


## figures: those of the passers-by; nobody but the girl if the scenery has none.
func _init(figures: Figures, winter: bool) -> void:
	if _child == null:
		var shipped := Figures.new()
		shipped.read(FOLDER, CHILD)
		_child = shipped.all[0]
	for k in 2:
		var number: int = [MOTHER, FATHER][k][0 if winter else 1]
		if number < figures.all.size():
			_add(figures.all[number], Figures.IDLE, k)
	_add(_child, STAND, 2)
	live(0.0)


func _add(figure: Figures.Figure, motion: int, place: int) -> void:
	var person := MeshInstance3D.new()
	person.mesh = figure.meshes[0]
	person.position = PLACES[place]
	person.rotation.y = TURNS[place]
	add_child(person)
	_people.append(person)
	_motions.append(figure.motions[motion])
	_rows.append(figure.motions[motion].first)


## Each one on the ground under their feet. ground: world height at a place of the scene, or NAN if there is none.
func stand_on(ground: Callable) -> void:
	for person in _people:
		var height: float = ground.call(person.global_position)
		if not is_nan(height):
			person.global_position.y = height


func girl_does(motion: int) -> void:
	_before = Vector2(_rows[-1], 1.0)
	_motions[-1] = _child.motions[motion]
	_rows[-1] = _motions[-1].first


func live(delta: float) -> void:
	_before.y = move_toward(_before.y, 0.0, delta / BLEND)
	for k in _people.size():
		var motion := _motions[k]
		_rows[k] = motion.first + fposmod(_rows[k] + motion.rate * delta - motion.first, motion.last - motion.first)
		var girl := k == _people.size() - 1
		_people[k].set_instance_shader_parameter("pose", Vector4(_rows[k], _before.x if girl else 0.0, _before.y if girl else 0.0, 1.0))
