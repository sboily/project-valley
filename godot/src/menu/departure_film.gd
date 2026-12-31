class_name DepartureFilm
extends Control
## Opening sequence of a departure, as its story tells it. The car stays parked while everything around it moves.
## Use the player's actual vehicle, sound buses, weather and light. Nothing in this sequence is saved.

var story: DepartureStory
var elapsed := 0.0
var _menu: Menu
var _surroundings: Array[Node]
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
	_surroundings = [world.passers_by, world.traffic, world.road_sounds]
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
	story = DepartureStory.at(world)
	_title = MainPage.Heading.new(true, story.goal)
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
		for part in _surroundings:
			part.process_mode = PROCESS_MODE_ALWAYS
		_menu.world.traffic.held_back = true
		_location.text = "     /     ".join([story.place.to_upper(), _menu.world.day_cycle.text()].filter(func(x: String) -> bool: return x != ""))
		show()
	var before := elapsed
	elapsed += delta
	if elapsed >= story.end:
		_menu.close()
		return
	if before < story.ignition and elapsed >= story.ignition:
		_starter.play()
	Voice.hold(_wind, 0.115 * (1.0 - smoothstep(5, 14, elapsed)), 0.68)
	var firing := elapsed - story.ignition
	Voice.hold(_idle, smoothstep(0.5, 0.88, firing) * 0.72, 1.0 + 0.74 * (1.0 - smoothstep(0.9, 2.8, firing)))
	_captions()
	queue_redraw()


func stop() -> void:
	for part in _surroundings:
		part.process_mode = PROCESS_MODE_PAUSABLE
	_menu.world.traffic.held_back = false
	_wind.stop()
	_starter.stop()
	_idle.stop()
	hide()
	queue_free()


func _fade(shown: Vector2) -> float:
	return smoothstep(shown.x, shown.x + 0.6, elapsed) * (1.0 - smoothstep(shown.y - 0.6, shown.y, elapsed))


func _captions() -> void:
	_location.position = Vector2(64, size.y - 153)
	_location.modulate.a = _fade(story.place_shown)
	_title.position = Vector2(64, 112)
	_title.modulate.a = _fade(story.title_shown)
	_skip.position = size - _skip.size - Vector2(32, 10)
	_skip.visible = elapsed < story.end - 1.5
	_line.position = Vector2(64, size.y - 116)
	_line.modulate.a = 0.0
	for line in story.lines:
		if elapsed >= line[1] and elapsed < line[2]:
			_line.text = line[0]
			_line.modulate.a = _fade(Vector2(line[1], line[2]))


func _draw() -> void:
	var bars := 1.0 - smoothstep(story.end - 1.6, story.end, elapsed)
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
