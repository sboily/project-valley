class_name MessageBoards
extends Node3D
## The electronic boards beside the road, which announce the state of the passes, the weather and advice. The scenery holds
## their black panels (tools/workshop/village/furniture/landmarks.py) and says where they are: "message_boards" of route.json.
## They speak French whatever the language of the game, as everything written along the road.

const LAMPS := Vector2i(93, 37)  ## of a whole board
const SEEN := 700.0  ## (m)
const TURN := 4.5  ## how long each message stays (s)
const LAUTARET := 88.2  ## km of the pass on the route
const WHITE_ROAD := 0.35  ## share of snow from which the winter equipment is compulsory
const WET := 0.12  ## rain from which one must slow down
const THICK := 0.35  ## fog from which one must slow down

var _world: World
var _materials: Array[ShaderMaterial] = []
var _shown := PackedStringArray()
var _wait := 0.0
var _rank := 0


func install(world: World) -> void:
	_world = world
	for described: Dictionary in world.route.get("message_boards", []):
		_materials.append(_add(described))


func _add(described: Dictionary) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/message_board.gdshader")
	material.set_shader_parameter("lamps", Vector2(LAMPS))
	var face := QuadMesh.new()
	face.size = Vector2(described.size[0], described.size[1])
	face.material = material
	var screen := MeshInstance3D.new()
	screen.mesh = face
	screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	screen.visibility_range_end = SEEN
	# the face of a QuadMesh looks towards +z, that is to the south
	screen.transform = Transform3D(Basis(Vector3.UP, PI - deg_to_rad(float(described.heading))),
			Vector3(described.place[0], described.place[1], described.place[2]))
	add_child(screen)
	return material


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or _materials.is_empty():
		return
	_wait = TURN
	var messages := messages_of_the_day()
	_rank = (_rank + 1) % messages.size()
	if messages[_rank] == _shown:
		return
	_shown = messages[_rank]
	var picture := ImageTexture.create_from_image(DotLetters.write(_shown, LAMPS))
	for material in _materials:
		material.set_shader_parameter("message", picture)


## What the boards say in turn: at the most 15 letters per line.
func messages_of_the_day() -> Array[PackedStringArray]:
	var pass_place := _world.points[roundi(LAUTARET * 1000.0 / float(_world.route.step))]
	var weather := _world.weather.at(LAUTARET)
	var snow := _world.season.road_snow(pass_place) if _world.season.winter else 0.0
	var messages: Array[PackedStringArray] = []
	if snow > WHITE_ROAD:
		messages.append(PackedStringArray(["COL DU LAUTARET", "EQUIPEMENTS", "OBLIGATOIRES"]))
	else:
		messages.append(PackedStringArray(["COL DU LAUTARET", "", "OUVERT"]))
	messages.append(PackedStringArray(["COL DU GALIBIER", "", "FERME" if _world.season.winter else "OUVERT"]))
	if weather.storm > 0.0:
		messages.append(PackedStringArray(["ORAGES", "SOYEZ PRUDENTS"]))
	elif weather.rain > WET:
		var snowing := _world.season.frozen(pass_place.y) > 0.5
		messages.append(PackedStringArray(["CHUTES DE NEIGE", "AU COL", "PRUDENCE"] if snowing else ["PLUIE", "", "RALENTISSEZ"]))
	elif weather.fog > THICK:
		messages.append(PackedStringArray(["BROUILLARD", "", "RALENTISSEZ"]))
	elif not _world.season.winter:
		messages.append(PackedStringArray(["PARTAGEONS", "LA ROUTE", "AVEC LES VELOS"]))
	messages.append(PackedStringArray(["LE DEPARTEMENT", "INVESTIT POUR", "LES MOBILITES"]))
	return messages
