class_name DepartureFilm
extends FilmFrame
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
var _title: Control
var _skip: Button


func _init(menu: Menu) -> void:
	super()
	_menu = menu
	mouse_filter = MOUSE_FILTER_STOP
	dark = 1.0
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
		locate([story.place.to_upper(), _menu.world.day_cycle.text()])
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


func stop() -> void:
	for part in _surroundings:
		part.process_mode = PROCESS_MODE_PAUSABLE
	_menu.world.traffic.held_back = false
	_wind.stop()
	_starter.stop()
	_idle.stop()
	hide()
	queue_free()


func _captions() -> void:
	bars = 1.0 - smoothstep(story.end - 1.6, story.end, elapsed)
	dark = 1.0 - smoothstep(0.0, 0.9, elapsed)
	_title.position = Vector2(LEFT, 112)
	_title.modulate.a = fade(story.title_shown, elapsed)
	_skip.position = size - _skip.size - Vector2(32, 10)
	_skip.visible = elapsed < story.end - 1.5
	say(story.lines, story.place_shown, elapsed)


## The title stands on a shade that comes from the left.
func _draw_behind_words(bar: float) -> void:
	if _title.modulate.a > 0:
		for i in 62:
			var alpha := 1.0 - smoothstep(20, 62, i)
			draw_rect(Rect2(i * 12, bar, 12, size.y - bar * 2), Color(0.02, 0.05, 0.09, alpha * _title.modulate.a * 0.73))
