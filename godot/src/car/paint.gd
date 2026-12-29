class_name Paint
extends RefCounted
## The paint of a car: its colour, how metallic it is, and whether it is matt. The first choice of the list is the one
## that each model has by itself (garage.gd).

const LIST: Array[Array] = [  ## name, colour, metal, matt
	["As delivered", Color.BLACK, 0.5, 0.0],
	["Mountain white", Color(0.90, 0.91, 0.90), 0.0, 0.0],
	["Silver", Color(0.66, 0.68, 0.70), 1.0, 0.0],
	["Slate grey", Color(0.30, 0.32, 0.35), 0.9, 0.0],
	["Black", Color(0.055, 0.057, 0.065), 0.6, 0.0],
	["Matt grey", Color(0.36, 0.37, 0.39), 0.0, 1.0],
	["Red", Color(0.72, 0.03, 0.03), 0.1, 0.0],
	["Burgundy", Color(0.34, 0.03, 0.08), 0.9, 0.0],
	["Orange", Color(0.90, 0.36, 0.02), 0.3, 0.0],
	["Larch yellow", Color(0.93, 0.68, 0.05), 0.0, 0.0],
	["Fir green", Color(0.03, 0.22, 0.12), 0.7, 0.0],
	["Glacier blue", Color(0.36, 0.60, 0.72), 0.7, 0.0],
	["Racing blue", Color(0.03, 0.16, 0.55), 0.6, 0.0],
	["Sand", Color(0.62, 0.55, 0.42), 0.3, 0.0],
]

var color: Color
var metal := 0.5
var matt := 0.0


func _init(its_color: Color, its_metal := 0.5, how_matt := 0.0) -> void:
	color = its_color
	metal = its_metal
	matt = how_matt


## The one chosen by a player. other: both players have the same car in the same colour.
static func chosen_by(seat: int, model: Dictionary, other: bool) -> Paint:
	var choice: Array = LIST[Settings.of_player("paint", seat)]
	if Settings.of_player("paint", seat) == 0:
		return Paint.new(model.tint_2 if other else model.tint)
	return Paint.new(choice[1], choice[2], choice[3])


func same_as(another: Paint) -> bool:
	return another != null and color == another.color and metal == another.metal and matt == another.matt


## Dresses a material of car_body.gdshader.
func apply(material: ShaderMaterial) -> void:
	material.set_shader_parameter("tint", color)
	material.set_shader_parameter("metal", metal)
	material.set_shader_parameter("dull", matt)
