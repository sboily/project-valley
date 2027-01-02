extends "res://tests/support/game_test.gd"
## How the cars look: number plates, paint, their choice in the garage, and every model of the traffic.
## GAME_TEST=1 TRAFFIC=2 Godot --headless --fixed-fps 60 --path godot --script res://tests/looks.gd -- FOLDER ("-": no pictures)

const Bodywork := preload("res://tests/support/bodywork.gd")
const CLOSEST := -0.008  ## from the back of the plates to the bodywork (m)
const FURTHEST := 0.06

var plates: Variant = load("res://src/car/number_plate.gd")
var car: Variant


func run() -> void:
	folder = picture_folder()
	_check_the_texts()
	open_world(92.0)
	car = world.car
	await wait_for_scenery()
	await _check_the_plates_of_the_cars()
	await _check_the_rear_lamps()
	await _repaint()
	await _write_a_plate_with_the_keyboard()
	await _write_a_plate_with_the_gamepad()
	_check_the_traffic()
	_check_the_beams()


# ------------------------------------------------------------------ plates

func _check_the_texts() -> void:
	verify("a plate only keeps letters, figures, hyphens and spaces", plates.tidy("été-42 !x") == "T-42 X")
	verify("and nine characters at most", plates.tidy("GR-091-LM-38").length() == 9)
	verify("a department that does not exist is refused", plates.tidy_department("96", "38") == "38" and plates.tidy_department("00", "05") == "05")
	verify("those of Corsica are known", plates.tidy_department("2a", "38") == "2A")
	var numbers := RandomNumberGenerator.new()
	var pattern := RegEx.create_from_string("^[A-HJ-NP-TV-Z]{2}-\\d{3}-[A-HJ-NP-TV-Z]{2}$")
	var drawn := {}
	for i in 200:
		drawn[plates.random(numbers)] = true
	verify("the plates drawn at random look like those given by the state", drawn.keys().all(func(text: String) -> bool: return pattern.search(text) != null))
	verify("and they are not twice the same", drawn.size() > 195)


## Both plates of each car: in front of the bodywork, and not far from it.
func _check_the_plates_of_the_cars() -> void:
	for i in load("res://src/car/garage.gd").MODELS.size():
		car.change_to(i)
		await frames(3)
		var key: String = car.spec.key
		var bodywork := Bodywork.new(car._body)
		var gaps: Array[float] = []
		for place: Transform3D in plates.on_car(car.spec.plates):
			var gap := INF
			for x: float in [-0.2, 0.0, 0.2]:
				for y: float in [-0.04, 0.0, 0.04]:
					gap = minf(gap, bodywork.distance(place * Vector3(x, y, 0.6), -place.basis.z) - 0.6)
			gaps.append(gap)
		var measured := "%.0f mm in front, %.0f mm behind" % [gaps[0] * 1000.0, gaps[1] * 1000.0]
		verify("%s: both plates lie on the bodywork (%s)" % [key, measured], gaps.min() > CLOSEST and gaps.max() < FURTHEST)
	car.change_to(0)
	verify("the plates show the number of the player", car._body._plate_text == settings.value("plate") + settings.value("department"))


## Every car brakes with a light on both sides, close to its bodywork; so does the traffic.
func _check_the_rear_lamps() -> void:
	car.set_physics_process(false)
	for i in load("res://src/car/garage.gd").MODELS.size():
		car.change_to(i)
		await frames(3)
		var body: Variant = car._body
		var bodywork := Bodywork.new(body)
		var furthest := 0.0
		for lamp: Vector3 in car.spec.rear_lamps:
			for side: float in [-1.0, 1.0]:
				furthest = maxf(furthest, absf(bodywork.distance(lamp * Vector3(side, 1, 1) - Vector3(0, 0, 1.0), Vector3(0, 0, 1)) - 1.0))
		body.light_up(false, false)
		var off: bool = not body.rear_lights.visible and _red_surfaces(body).all(func(one: Material) -> bool: return not _shines(one))
		body.light_up(true, false)
		var on: bool = body.rear_lights.visible and not _red_surfaces(body).is_empty() and _red_surfaces(body).all(_shines)
		body.light_up(false, false)
		verify("%s: its brake lights come on, all of them (%.2f m from the bodywork at most)" % [car.spec.key, furthest], off and on and furthest < 0.25)
	car.change_to(0)
	car.set_physics_process(true)


## The materials of this car that shine under braking.
func _red_surfaces(body: Node) -> Array:
	var found := []
	var pictured: Variant = body.get("_lamp_units")  # surfaces with a picture of the lamps
	for part: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		for i in part.mesh.get_surface_count() if part.mesh else 0:
			var source := part.mesh.surface_get_material(i)
			var material := part.get_surface_override_material(i)
			if source and source.resource_name in ["stop", "Brakelight"] or pictured and material in pictured:
				found.append(material)
	return found


static func _shines(material: ShaderMaterial) -> bool:
	var strength: Variant = material.get_shader_parameter("lamp_strength")
	return strength > 3.0 if strength != null else material.get_shader_parameter("stop") == 1.0


# ------------------------------------------------------------------ garage

func _repaint() -> void:
	var before: Vector3 = car.global_position
	var gear: Variant = car.running_gear
	settings.adjust("paint", 6)
	await frames(3)
	var chosen: Color = load("res://src/car/paint.gd").LIST[6][1]
	verify("the paint chosen in the garage is that of the car", car._body._varnished_parts[0].get_shader_parameter("tint") == chosen)
	verify("the car keeps its wheels and its place", car.running_gear == gear and car.global_position.distance_to(before) < 0.1)
	settings.adjust("paint", 0)
	await frames(3)
	verify("and finds its first colour again", car._body._varnished_parts[0].get_shader_parameter("tint") == car.spec.tint)


func _open_the_garage() -> Button:
	var menu: Variant = world.menu
	if not menu.is_open:
		menu.open("pause")
	menu.show_settings("Car")
	await frames(3)
	var editor: Button = menu.page.find_child("plate", true, false)
	editor.grab_focus()
	return editor


func _write_a_plate_with_the_keyboard() -> void:
	await _open_the_garage()
	await photo("garage")
	await gestures.tap_key(KEY_ENTER)
	for i in 9:
		await _type(" ")
	await gestures.tap_key(KEY_LEFT)  # from the department, back to the last character
	for i in 9:
		await gestures.tap_key(KEY_LEFT)
	for c: String in ["v", "a", "-", "&", "2", "3", "-", "l", "k", "7", "3"]:  # "&": the key of the 1 on a French keyboard
		await _type(c)
	await photo("plate")
	verify("the page stays open while typing", world.menu.is_open and world.menu.page_name == "settings")
	await gestures.tap_key(KEY_ESCAPE)
	await frames(3)
	verify("the plate typed is saved (%s)" % settings.value("plate"), settings.value("plate") == "VA-123-LK")
	verify("and the department", settings.value("department") == "73")
	verify("Esc only left the plate", world.menu.is_open and world.menu.page_name == "settings")
	verify("the car wears it", car._body._plate_text == "VA-123-LK73")


func _type(c: String) -> void:
	for pressed: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = {" ": KEY_SPACE, "-": KEY_MINUS, "&": KEY_1}.get(c, OS.find_keycode_from_string(c.to_upper()))
		e.physical_keycode = e.keycode
		e.unicode = c.unicode_at(0) if pressed else 0
		e.pressed = pressed
		Input.parse_input_event(e)
		await frames(2)


func _write_a_plate_with_the_gamepad() -> void:
	await _open_the_garage()
	await gestures.tap_button(JOY_BUTTON_A)
	await gestures.tap_button(JOY_BUTTON_DPAD_UP)
	await gestures.tap_button(JOY_BUTTON_DPAD_RIGHT)
	await gestures.tap_button(JOY_BUTTON_DPAD_DOWN)
	await gestures.tap_button(JOY_BUTTON_B)
	await frames(3)
	verify("the gamepad changes the characters (%s)" % settings.value("plate"), settings.value("plate") == "W -123-LK")
	verify("B only left the plate", world.menu.is_open and world.menu.page_name == "settings")
	world.menu.close()


# ------------------------------------------------------------------ traffic

func _check_the_traffic() -> void:
	var models: Array = load("res://src/road/traffic_models.gd").LIST
	var random := RandomNumberGenerator.new()
	var drawn := {}
	for i in 3000:
		drawn[load("res://src/road/traffic_models.gd").pick(random)] = true
	verify("every model of the traffic is met (%d of %d)" % [drawn.size(), models.size()], drawn.size() == models.size())
	for i in models.size():
		var other: Variant = load("res://src/road/traffic_car.gd").new(i, random)
		world.add_child(other)
		var box: AABB = other._body.mesh.get_aabb()
		var model: Dictionary = models[i]
		var close: bool = absf(box.size.z - model.length) < 0.35 and absf(box.end.y - model.height) < 0.12 and other._wheels[0].mesh != null
		verify("traffic %d: the model has the size written in the table (%.2f m, %.2f m high)" % [i, box.size.z, box.end.y], close)
		other.free()


# ------------------------------------------------------------------ beams

## A lamp that throws a picture without casting shadows gives no light on a Mac, and blackens the screen with other graphics cards.
func _check_the_beams() -> void:
	var headlights: GDScript = load("res://src/car/headlights.gd")
	var place: Vector3 = car.headlights._place
	var random := RandomNumberGenerator.new()
	var others: Array[Node] = [headlights.new(place, true), load("res://src/road/traffic_car.gd").new(0, random)]
	for other in others:
		root.add_child(other)
	for shadows in settings.SHADOWS.size():
		settings.adjust("shadows", shadows)
		var pictured := root.find_children("*", "SpotLight3D", true, false).filter(func(lamp: SpotLight3D) -> bool: return lamp.light_projector != null)
		verify("shadows %s: the %d beams with a picture have their shadows, and the mirrors leave them out" % [settings.SHADOWS[shadows][0], pictured.size()],
			pictured.size() == 2 and pictured.all(func(lamp: SpotLight3D) -> bool: return lamp.shadow_enabled and lamp.layers == headlights.PICTURED_LAYER))
	for other in others:
		other.queue_free()
