class_name DepartureFilm
extends Control
## Opening sequence for an explicit Grenoble departure. The car stays parked while the city moves.
## Use the player's actual vehicle, sound buses, weather and light. Nothing in this sequence is saved.

var elapsed := 0.0
var _menu: Menu
var _city: Array[Node]
var _started := false
var _starter: AudioStreamPlayer
var _idle: AudioStreamPlayer
var _wind: AudioStreamPlayer
var _location: Label
var _line: Label
var _title: Control
var _skip: Button


func _init(menu: Menu) -> void:
	_menu = menu
	set_anchors_preset(PRESET_FULL_RECT)
	hide()
	var world := menu.world
	_city = [world.passers_by, world.traffic, world.road_sounds]
	_wind = Voice.create("wind", "Ambience")
	_starter = Voice.create("starter", "Engine")
	var engine: String = world.car.spec.sound
	var idle := Voice.engine_speeds(engine).front() as int
	_idle = Voice.create("%s_%d_off" % [engine, idle], "Engine")
	for source: AudioStreamPlayer in [_wind, _starter, _idle]:
		add_child(source)
	_location = Look.label("", 23, Look.ACCENT, true)
	_line = Look.label("", 24, Look.TEXT, true)
	for label: Label in [_location, _line]:
		label.add_theme_color_override("font_shadow_color", Color.BLACK)
		label.add_theme_constant_override("shadow_offset_y", 2)
		add_child(label)
	_title = MainPage.Heading.new(true, "Grenoble   →   Serre Chevalier")
	add_child(_title)
	_skip = Look.button(tr("Skip"), menu.close, 16, 8)
	_skip.icon = MenuIcons.icon(MenuIcons.START)
	_skip.focus_mode = Control.FOCUS_NONE
	add_child(_skip)


func _process(delta: float) -> void:
	if _menu.loading.active:
		return
	if not _started:
		_started = true
		for part in _city:
			part.process_mode = PROCESS_MODE_ALWAYS
		_location.text = "GRENOBLE     /     " + _menu.world.day_cycle.text()
		show()
	var before := elapsed
	elapsed += delta
	if elapsed >= DepartureShots.END:
		_menu.close()
		return
	if before < DepartureShots.IGNITION and elapsed >= DepartureShots.IGNITION:
		_starter.play()
	Voice.hold(_wind, 0.115 * (1.0 - smoothstep(5, 14, elapsed)), 0.68)
	var firing := elapsed - DepartureShots.IGNITION
	Voice.hold(_idle, smoothstep(0.5, 0.88, firing) * 0.72, 1.0 + 0.74 * (1.0 - smoothstep(0.9, 2.8, firing)))
	_captions()
	queue_redraw()


func stop() -> void:
	for part in _city:
		part.process_mode = PROCESS_MODE_PAUSABLE
	_wind.stop()
	_starter.stop()
	_idle.stop()
	hide()
	queue_free()


func _fade(start: float, end: float) -> float:
	return smoothstep(start, start + 0.6, elapsed) * (1.0 - smoothstep(end - 0.6, end, elapsed))


func _captions() -> void:
	_location.position = Vector2(64, size.y - 153)
	_location.modulate.a = _fade(0.9, 6.6)
	_title.position = Vector2(64, 112)
	_title.modulate.a = _fade(21.0, 25.9)
	_skip.position = size - _skip.size - Vector2(32, 10)
	_skip.visible = elapsed < 32.5
	if elapsed < 7:
		_caption(tr("The boot barely closed. Our holiday starts here."), 1.6, 6.6)
	elif elapsed < 14:
		_caption(tr("The keys to the chalet are waiting for us in Serre Chevalier."), 7.35, 13.55)
	elif elapsed < 20:
		_caption(tr("First the Oisans valley, then over the Col du Lautaret."), 14.25, 19.8)
	else:
		_caption(tr("Next stop, the mountains."), 28.1, 32.35)


func _caption(words: String, start: float, end: float) -> void:
	_line.text = words
	_line.position = Vector2(64, size.y - 116)
	_line.modulate.a = _fade(start, end)


func _draw() -> void:
	var bars := 1.0 - smoothstep(32.4, DepartureShots.END, elapsed)
	var h := 58.0 * bars
	draw_rect(Rect2(0, 0, size.x, h), Color.BLACK)
	draw_rect(Rect2(0, size.y - h, size.x, h), Color.BLACK)
	var logo := _title.modulate.a
	if logo > 0:
		for i in 62:
			var alpha := 1.0 - smoothstep(20, 62, i)
			draw_rect(Rect2(i * 12, h, 12, size.y - h * 2), Color(0.02, 0.05, 0.09, alpha * logo * 0.73))
	var shade := maxf(_line.modulate.a, _location.modulate.a)
	for i in 48:
		var opacity := pow(1.0 - i / 48.0, 2.0)
		draw_rect(Rect2(0, size.y - h - 5 * (i + 1), size.x, 5), Color(0, 0, 0, 0.78 * shade * opacity))
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 1.0 - smoothstep(0.0, 0.9, elapsed)))
