class_name CarBody
extends Node3D
## The visible part of a car: body, wheels, steering wheel, windows and lights. The physics is in car.gd, the figures
## in garage.gd. This is what all the models have in common; how each one is put together: concept_body.gd and
## garage_body.gd.

const DOUBLE_SIDED := GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
const SHADOWS_ONLY := GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
const NO_SHADOW := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

var pivots: Array[Node3D] = []  ## one per wheel (front left, front right, rear left, rear right): goes up and down and steers
var wheels: Array[Node3D] = []  ## turn in their pivot, around x
var steering_column: Node3D  ## steering wheel in the cockpit, y axis
var column_rest: Basis

var reversing_lights: ReversingLights
var rear_lights: RearLights
var flap: FuelFlap  ## of a player's car
var _spec: Dictionary
var _layer := 1
var _paint: Paint
var _varnished_parts: Array[ShaderMaterial] = []
var _plates := MeshInstance3D.new()
var _plate_text := ""  ## and its department
var _plate: Array[String] = ["", ""]  ## text, department
var _dents: Dents  ## of a player's car
var _signal_lamps: Array[ShaderMaterial] = []  ## materials that carry a turn signal
var _inside_out: Array[ShaderMaterial] = []  ## materials that give way to the detailed cockpit, see cabin.gdshaderinc
var _bending: Array[ShaderMaterial] = []  ## materials that collisions deform, see dents.gd
var _replaced: Dictionary[MeshInstance3D, int] = {}  ## whole parts that give way to it as well -> their original shadow


static func create(spec: Dictionary) -> CarBody:
	return ConceptBody.new() if spec.key == "concept" else GarageBody.new()


## Builds the car described by an entry of Garage, on its player's render layer. screen: picture of the small screen of
## the Car Concept.
func assemble(spec: Dictionary, screen: Texture2D, layer: int, paint: Paint) -> void:
	_spec = spec
	_layer = layer
	_paint = paint
	for i in 4:
		var axle := i / 2
		var pivot := Node3D.new()
		pivot.position = Vector3(spec.track_width * _side(i), spec.radii[axle], spec.axles[axle])
		add_child(pivot)
		pivots.append(pivot)
	_mount(screen)
	for part: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		part.layers = layer
		if part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
			part.cast_shadow = DOUBLE_SIDED  # otherwise light goes through the bodywork
	_block_sunlight()
	_add_contact_shadow()
	_plates.name = "Plates"
	_plates.layers = layer
	_plates.cast_shadow = NO_SHADOW
	_plates.visibility_range_end = 150.0
	add_child(_plates)
	reversing_lights = ReversingLights.new(spec, layer)
	add_child(reversing_lights)
	rear_lights = RearLights.new(spec.rear_lamps)
	add_child(rear_lights)


## Adds the parts of the model, its wheels and its steering column.
func _mount(_screen: Texture2D) -> void:
	pass


## 1 for the wheels on the left, -1 on the right.
static func _side(wheel: int) -> float:
	return 1.0 if wheel % 2 == 0 else -1.0


## Invisible floor: sunlight coming in through the windows does not come out as bright patches on the road.
func _block_sunlight() -> void:
	var half_size: Vector2 = _spec.half_size
	_add_opaque_box(Vector3(half_size.x * 1.75, 0.03, half_size.y * 1.8), Vector3(0.0, _spec.radii.x * 0.85, _spec.middle))


## A box that cannot be seen but stops the light.
func _add_opaque_box(size: Vector3, place: Vector3) -> void:
	var box := MeshInstance3D.new()
	box.mesh = BoxMesh.new()
	(box.mesh as BoxMesh).size = size
	box.position = place
	box.cast_shadow = SHADOWS_ONLY
	box.layers = _layer
	add_child(box)


func _add_contact_shadow() -> void:
	var half_size: Vector2 = _spec.half_size
	var shadow := Props.contact_shadow(Vector4(half_size.x - 0.03, half_size.y, _spec.axles.x - _spec.middle, _spec.axles.y - _spec.middle), _spec.track_width)
	shadow.position.z = _spec.middle
	shadow.layers = _layer
	add_child(shadow)


## Varnished paint of the body, in the colour chosen in the garage.
func _varnished() -> ShaderMaterial:
	return _painted()


## The same without any picture of the bodywork.
func _painted() -> ShaderMaterial:
	var material := _shaded(preload("res://shaders/car_body.gdshader"))
	_paint.apply(material)
	_varnished_parts.append(material)
	return material


func repaint(paint: Paint) -> void:
	_paint = paint
	for material in _varnished_parts:
		paint.apply(material)


## Number plates, at both ends.
func show_plates(text: String, department: String) -> void:
	if text + department == _plate_text:
		return
	_plate_text = text + department
	_plate = [text, department]
	_fix_plates()


## At their place on the bodywork, wherever it is now.
func _fix_plates() -> void:
	var places := NumberPlate.on_car(_spec.plates)
	if _dents and not _dents.list.is_empty():
		places.assign(places.map(func(place: Transform3D) -> Transform3D: return NumberPlate.on_dented(place, _dents)))
	_plates.mesh = NumberPlate.mesh(_plate[0], _plate[1], places)


## From now on, collisions can deform the car: everything but its wheels.
func let_bend() -> void:
	var spared: Array[Node3D] = pivots.duplicate()
	spared.append(steering_column)
	spared.append(_plates)
	_bending = Dents.materials_of(self, spared)


## Fuel can be put into the car.
func add_flap() -> void:
	var bodywork := _varnished_parts.duplicate()
	flap = FuelFlap.new(_spec, _painted(), bodywork, _layer)
	add_child(flap)



func show_damage(damage: Damage) -> void:
	damage.dents.show_on(_bending, damage.broken_lamps)
	_dents = damage.dents
	if flap:
		flap.follow(_dents)
	if _plate_text != "":
		_fix_plates()


static func _window_pane() -> ShaderMaterial:
	return _shaded(preload("res://shaders/car_glass.gdshader"))


static func _shaded(shader: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	return material


## View from the driver's seat: the detailed cockpit (cockpit.gd) takes the place of the model's own. With two players,
## the other one still sees the whole car.
func see_from_inside(yes: bool, seat: int) -> void:
	for material in _inside_out:
		material.set_shader_parameter("indoor", Camera.VIEW_LAYERS[seat] if yes else 0)
	for part in _replaced:
		if Settings.devices.two_players:
			part.visible = true
			part.cast_shadow = _replaced[part] as GeometryInstance3D.ShadowCastingSetting
			part.layers = Camera.VIEW_LAYERS[1 - seat] if yes else _layer
			continue
		part.layers = _layer
		if String(part.name).begins_with("BodyRearPanels"):  # the rear keeps its shadow; the rest has its own in the cockpit
			part.cast_shadow = (SHADOWS_ONLY if yes else _replaced[part]) as GeometryInstance3D.ShadowCastingSetting
		else:
			part.visible = not yes


# ------------------------------------------------------------------ lights

## Rear lights: dim with the headlights, bright under braking.
func light_up(braking: bool, headlights: bool) -> void:
	rear_lights.update(braking, headlights)


## Turn signal flashes: left, right.
func blink(flashes: Vector2) -> void:
	for material in _signal_lamps:
		material.set_shader_parameter("blinking", flashes)


## Tells a material where the turn signals of the car are.
func _place_signals(material: ShaderMaterial) -> void:
	for i in 2:
		var place: Vector3 = _spec.turn_signals[i]
		var lens: Vector2 = _spec.lenses[i]
		material.set_shader_parameter(["front_signal", "rear_signal"][i], Vector4(place.x, place.y, lens.x, lens.y))
	_signal_lamps.append(material)


static func _tell_lights(material: ShaderMaterial, braking: bool, headlights: bool) -> void:
	material.set_shader_parameter("stop", 1.0 if braking else 0.0)
	material.set_shader_parameter("lights", 1.0 if headlights else 0.0)
