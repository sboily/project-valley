extends "res://tests/support/game_test.gd"
## How the cars look: number plates, paint, their choice in the garage, and every model of the traffic.
## GAME_TEST=1 TRAFFIC=2 Godot --headless --fixed-fps 60 --path godot --script res://tests/looks.gd -- FOLDER ("-": no pictures)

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
	await _repaint()
	await _write_a_plate_with_the_keyboard()
	await _write_a_plate_with_the_gamepad()
	_check_the_traffic()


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
		var shapes := _shapes_of(car._body)
		var gaps: Array[float] = []
		for place: Transform3D in plates.on_car(car.spec.plates):
			var gap := INF
			for x: float in [-0.2, 0.0, 0.2]:
				for y: float in [-0.04, 0.0, 0.04]:
					gap = minf(gap, _nearest(shapes, place * Vector3(x, y, 0.6), -place.basis.z) - 0.6)
			gaps.append(gap)
		var measured := "%.0f mm in front, %.0f mm behind" % [gaps[0] * 1000.0, gaps[1] * 1000.0]
		verify("%s: both plates lie on the bodywork (%s)" % [key, measured], gaps.min() > CLOSEST and gaps.max() < FURTHEST)
	car.change_to(0)
	verify("the plates show the number of the player", car._body._plate_text == settings.value("plate") + settings.value("department"))


## The visible parts of a car, as [triangles, place in the car].
func _shapes_of(body: Node3D) -> Array[Array]:
	var found: Array[Array] = []
	for part: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		var only_shadow := part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		if not part.mesh or not part.is_visible_in_tree() or part.name == "Plates" or only_shadow or part.material_override:
			continue
		var triangles := part.mesh.generate_triangle_mesh()
		if triangles:
			found.append([triangles, body.global_transform.affine_inverse() * part.global_transform])
	return found


func _nearest(shapes: Array[Array], from: Vector3, way: Vector3) -> float:
	var nearest := INF
	for shape in shapes:
		var inside: Transform3D = (shape[1] as Transform3D).affine_inverse()
		var hit: Dictionary = shape[0].intersect_ray(inside * from, (inside.basis * way).normalized())
		if hit:
			nearest = minf(nearest, ((shape[1] as Transform3D) * (hit.position as Vector3)).distance_to(from))
	return nearest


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
