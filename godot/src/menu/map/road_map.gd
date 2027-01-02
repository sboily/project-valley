class_name RoadMap
extends MenuPage
## Map seen from the sky, to pick the starting point: the list of villages on the left, the chosen place at the bottom.
##
## Mouse: drag, wheel to zoom, click to pick, double-click to go. Gamepad or arrows: the map moves under a crosshair,
## and the start is on the road nearest to it.

const PANEL := 262.0  ## width of the list (pixels)
const EDGE := 16.0  ## around the panels
const BESIDE := EDGE + PANEL + EDGE  ## left side of what is next to the list
const BEFORE_STATION := 0.13  ## the start is this far before a filling station, to see it coming (km)
const CLICK := 5.0  ## a mouse that moved further than this drags the map (pixels)

var choice: StartChoice
var view: AerialMap

var _mouse := Vector2.ZERO
var _press := Vector2.INF  ## where the button went down
var _dragging := false
var _bottom := PanelContainer.new()
var _title := Look.label("", 20, Look.TEXT, true)
var _detail := Look.label("", 15, Look.MUTED)
var _help := Look.label("", 14, Look.WHITE)
var _guide: Button
var _destination := ""
var _direction: Button
var _go: Button
var _list := VBoxContainer.new()


func _init(menu: Menu) -> void:
	super(menu)
	clip_contents = true
	focus_mode = Control.FOCUS_NONE
	view = AerialMap.new(_world)
	add_child(view)
	_add_list()
	_add_bottom()
	_add_help_banner()


func open() -> void:
	for b in _list.get_children():
		var open_here := _world.closures.is_open(b.get_meta("start")) if b.has_meta("start") else _world.closures.point_open(b.get_meta("point"))
		b.modulate.a = 1.0 if open_here else 0.45
	var p := _world.world_position()
	var local := _can_guide()
	view.jump_to(Vector2(p.x, p.z), 0.32 if local else 0.05)
	if local:
		(_list.get_parent() as ScrollContainer).set_deferred("scroll_vertical", int(_list.size.y))
	view.crosshair = Settings.devices.gamepad_active
	if local and not view.crosshair:
		var line := _world.players[0].directions.line
		if line.size() > 1:
			# Keep both ends of the trip clear of the list and the two banners.
			var bounds := Rect2(line[0], Vector2.ZERO)
			for point in line:
				bounds = bounds.expand(point)
			var space := (size - Vector2(BESIDE + 170, 265)).max(Vector2(100, 100))
			var fit := space / bounds.size.max(Vector2.ONE)
			var scale_here := clampf(minf(fit.x, fit.y), AerialMap.ZOOM_LIMITS.x, 0.45)
			view.jump_to(bounds.get_center() - Vector2(BESIDE * 0.5, -12) / scale_here, scale_here)
	view.shows_cars = not _menu.at_home
	_choose(_world.network.nearest(p, 500.0, true, _world.car.global_basis.z))
	if _menu.at_home and Settings.last_position.is_empty():
		view.show_whole_route(290.0)


# ------------------------------------------------------------------ panels

func _add_list() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Look.panel(10))
	panel.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	panel.offset_left = EDGE
	panel.offset_top = EDGE
	panel.offset_bottom = -EDGE
	panel.offset_right = EDGE + PANEL
	add_child(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)
	column.add_child(Look.label(tr("Towns and villages"), 18, Look.TEXT, true))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 3)
	scroll.add_child(_list)
	for place: Dictionary in _places():
		_list.add_child(_place_button(place))
	var back := Look.button(tr("Back"), _menu.come_back, 17, 8)
	back.focus_mode = Control.FOCUS_NONE
	column.add_child(back)


## Towns, villages, filling stations and the chalet, in route order.
func _places() -> Array:
	var places: Array = _world.route.places.duplicate()
	for station: Dictionary in _world.route.get("stations", []):
		var point := roundi((float(station.km) - BEFORE_STATION) * 1000.0 / float(_world.route.step))
		places.append({name = tr("Fuel station: ") + station.name, type = "station", km = station.km, point = point})
	places.append({name = ChaletSite.NAME, type = "chalet", km = ChaletSite.KM, start = _world.chalet.start()})
	places.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.km < b.km)
	if _world.route.has("briancon"):
		for title: String in AerialMap.BRIANCON:
			var heading := Vector3.FORWARD if title == "Gare de Briançon" else Vector3.ZERO
			var start := _world.network.nearest(AerialMap.BRIANCON[title], 24.0, false, heading)
			if not start.is_empty():
				places.append({name = title, type = "street", start = start})
	return places


func _place_button(place: Dictionary) -> Button:
	var small: bool = place.type in ["hamlet", "station", "street", "chalet"]
	var b := Look.button(place.name, go_to_place.bind(place), 14 if small else 17, 5)
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.custom_minimum_size.y = 26 if small else 32
	if place.has("start"):
		b.set_meta("start", place.start.position)
	else:
		b.set_meta("point", int(place.point))
	if place.type == "street":
		return b
	var km := Look.label("%d" % roundi(place.km), 13, Look.MUTED)
	km.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	km.offset_left = -40
	km.offset_right = -8
	km.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	b.add_child(km)
	if place.type == "station":
		b.name = "station_%d" % roundi(place.km)
		b.draw.connect(func() -> void: Pictograms.fuel(b, Vector2(b.size.x - 52.0, b.size.y / 2.0), 15.0, Color("7db9ff")))
	elif place.type == "chalet":
		b.name = "chalet"
		b.draw.connect(func() -> void: Pictograms.chalet(b, Vector2(b.size.x - 52.0, b.size.y / 2.0), 16.0, Look.ACCENT))
	return b


func _add_bottom() -> void:
	_bottom.add_theme_stylebox_override("panel", Look.panel(12))
	_bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_bottom.offset_left = BESIDE
	_bottom.offset_right = -EDGE
	_bottom.offset_bottom = -EDGE
	add_child(_bottom)
	var row := _add_row(_bottom, 10)
	var texts := _add_column(row, 0)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for label: Label in [_title, _detail]:
		label.clip_text = true
		texts.add_child(label)
	_guide = Look.button("", _navigate, 17, 10)
	_direction = Look.button("", _reverse, 17, 10)
	_go = Look.primary(Look.button("", _leave, 19, 10), 10)
	for b: Button in [_guide, _direction, _go]:
		b.focus_mode = Control.FOCUS_NONE
		row.add_child(b)


func _add_help_banner() -> void:
	var banner := StyleBoxFlat.new()
	banner.bg_color = Color(0.06, 0.07, 0.08, 0.82)
	banner.set_corner_radius_all(6)
	banner.set_content_margin_all(8)
	_help.add_theme_stylebox_override("normal", banner)
	_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_help.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_help.offset_left = BESIDE
	_help.offset_right = -EDGE
	_help.offset_top = EDGE
	add_child(_help)


# ------------------------------------------------------------------ choosing

func go_to_place(place: Dictionary) -> void:
	var start: Dictionary
	if place.has("start"):
		start = place.start
	else:
		start = _world.placement.on_route(int(place.point))
		start.road = 0
	_choose(start, place.name if place.get("type") == "street" else "")
	var zoom := maxf(view.zoom, 0.35)
	var beside_list := Vector2.ZERO if view.crosshair else Vector2(140.0 / zoom, 0)
	view.glide_to(Vector2(start.position.x, start.position.z) - beside_list, zoom)


func _can_guide() -> bool:
	return (not _menu.at_home and not _world.race.active() and not _world.two_players() and not _world.players[0].aloft()
			and _world.route.has("briancon") and Player.Directions.covers(_world.world_position()))


func _navigate() -> void:
	if not choice or not _guide.visible or _guide.disabled:
		return
	var guide := _world.players[0].directions
	var here := _world.world_position()
	if choice.position.distance_to(here) < 16:
		guide.clear()
	else:
		var title := _destination if _destination != "" else choice.title().get_slice(" – ", 0)
		if not guide.guide(_world.network, here, choice.position, title):
			_detail.text = tr("No driving route found")
			return
	_menu.close()


## place: see RoadNetwork.nearest(); {} when there is no road.
func _choose(place: Dictionary, destination := "") -> void:
	_destination = destination
	choice = StartChoice.new(_world, place) if not place.is_empty() else null
	_describe()


func _reverse() -> void:
	if choice and not choice.one_way():
		choice.reversed = not choice.reversed
		_describe()


func _describe() -> void:
	view.choice = choice
	view.queue_redraw()
	_bottom.visible = choice != null
	if choice == null:
		_guide.hide()
		return
	var is_reachable := choice.is_open()
	var nearby := choice.position.distance_to(_world.world_position()) < 16
	_guide.visible = (_can_guide() and is_reachable and Player.Directions.covers(choice.position)
			and (not nearby or _world.players[0].directions.active()))
	_guide.text = tr("Stop guidance") if nearby else tr("Drive here")
	_title.text = _destination if _destination != "" else choice.title()
	_detail.text = choice.detail() if is_reachable else tr("Road closed: scenery not downloaded")
	_go.text = tr("Start here") if is_reachable else tr("Download…")
	_direction.disabled = choice.one_way()
	_direction.text = choice.direction()


func _leave() -> void:
	if choice == null:
		return
	if choice.is_open():
		_menu.close()
		_menu.skip(_world.placement.set_down.bind(choice.place()))
	else:
		_menu.show_page("scenery")


## Next or previous village along the route.
func _change_village(step: int) -> void:
	view.crosshair = true
	var km := choice.km if choice else _world.nearest_point(Vector3(view.center.x, 0, view.center.y), true) * float(_world.route.step) / 1000.0
	var villages := _world.villages().duplicate()
	if step < 0:
		villages.reverse()
	for village: Dictionary in villages:
		if (village.km - km) * step > 0.3:
			go_to_place(village)
			return


# ------------------------------------------------------------------ mouse, keys, gamepad

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		view.crosshair = false
		if e.button_index == MOUSE_BUTTON_LEFT:
			_click(e)
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_UP:
			view.zoom_by(1.0 + 0.18 * maxf(e.factor, 0.2), e.position)
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			view.zoom_by(1.0 / (1.0 + 0.18 * maxf(e.factor, 0.2)), e.position)
	elif e is InputEventMouseMotion:
		view.crosshair = false
		_move_mouse(e)
	elif e is InputEventMagnifyGesture:
		view.zoom_by(e.factor, e.position)
	elif e is InputEventPanGesture:
		view.move_by(e.delta * 12.0 / view.zoom)


func _click(e: InputEventMouseButton) -> void:
	if e.pressed:
		_press = e.position
		_dragging = false
		if e.double_click:
			_leave()
		return
	if _press.is_finite() and not _dragging:
		var road := view.road_below(e.position, 40.0)
		if not road.is_empty():
			_choose(road)
	_press = Vector2.INF


func _move_mouse(e: InputEventMouseMotion) -> void:
	_mouse = e.position
	if not _press.is_finite():
		view.hovered = view.road_below(e.position, 30.0)
		view.queue_redraw()
	elif _dragging or e.position.distance_to(_press) > CLICK:
		_dragging = true
		view.move_by(-e.relative / view.zoom)


func _unhandled_input(e: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if _guide.visible and (_is_button(e, [JOY_BUTTON_Y]) or e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_G):
		_navigate()
	elif e.is_action_pressed("ui_accept"):
		_leave()
	elif _is_button(e, [JOY_BUTTON_X, JOY_BUTTON_Y]) or e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_TAB:
		_reverse()
	elif _is_button(e, [JOY_BUTTON_RIGHT_SHOULDER]) or e is InputEventKey and e.pressed and e.keycode == KEY_PAGEDOWN:
		_change_village(1)
	elif _is_button(e, [JOY_BUTTON_LEFT_SHOULDER]) or e is InputEventKey and e.pressed and e.keycode == KEY_PAGEUP:
		_change_village(-1)
	else:
		return
	get_viewport().set_input_as_handled()


static func _is_button(e: InputEvent, buttons: Array) -> bool:
	return e is InputEventJoypadButton and e.pressed and e.button_index in buttons


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_help.text = _help_text()
	var movement := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down", 0.15)
	var zoom := _zoom_request()
	var zooms := absf(zoom) > 0.05
	if zooms:
		view.zoom_by(exp(zoom * delta * 1.6), size / 2.0 if view.crosshair or movement != Vector2.ZERO else _mouse)
	if movement != Vector2.ZERO:
		view.crosshair = true
		view.move_by(movement * delta * 520.0 / view.zoom)
	if view.crosshair and (zooms or movement != Vector2.ZERO):
		var road := view.road_below(size / 2.0, 90.0)
		if not road.is_empty():
			_choose(road)


## From the keys + and -, the triggers and the right stick: positive to come closer.
static func _zoom_request() -> float:
	var closer := Input.is_physical_key_pressed(KEY_EQUAL) or Input.is_key_pressed(KEY_KP_ADD)
	var further := Input.is_physical_key_pressed(KEY_MINUS) or Input.is_key_pressed(KEY_KP_SUBTRACT)
	var request := float(closer) - float(further)
	for device in Settings.devices.gamepads():
		var stick := Input.get_joy_axis(device, JOY_AXIS_RIGHT_Y)
		request += (-stick if absf(stick) > 0.2 else 0.0) + Input.get_joy_axis(device, JOY_AXIS_TRIGGER_RIGHT) - Input.get_joy_axis(device, JOY_AXIS_TRIGGER_LEFT)
	return request


func _help_text() -> String:
	if _guide.visible and choice:
		var key := ControlNames.gamepad("b3") if Settings.devices.gamepad_active else "G"
		return tr("%s for guidance · Select your current position to cancel guidance.") % key
	if not Settings.devices.gamepad_active:
		return tr("Click a road to choose the start, double-click to leave at once. Drag to move the map, wheel to zoom.")
	var names := ["b0", "b2", "b9", "b10", "b1"].map(func(code: String) -> String: return ControlNames.gamepad(code))
	return tr("Left stick: move    Triggers: zoom    %s: start    %s: change direction    %s / %s: village    %s: back") % names
