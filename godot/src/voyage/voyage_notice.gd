class_name VoyageNotice
extends PanelContainer
## At the top of the picture, for a few seconds: the stage that has just been reached, what is said in the car, and where the road goes next.
## Also when the journey begins, and when it is taken up again.

const WIDTH := 640.0  ## (px)
const TOP := 26.0  ## from the edge of the picture (px)
const SHOWN := 9.0  ## (s)
const FADING := 0.5  ## (s)

var _world: World
var _time := INF  ## since it appeared (s)
var _title := Look.label("", 14, Look.ACCENT, true)
var _place := Look.label("", 29, Look.TEXT, true)
var _words := Look.label("", 18, Look.TEXT)
var _road := MarginContainer.new()  ## holds the strip
var _left := Look.label("", 15, Look.MUTED)
var _right := Look.label("", 15, Look.MUTED)


func _init(world: World) -> void:
	_world = world
	name = "voyage_notice"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = Look.theme()
	var background := Look.panel(18)
	background.bg_color.a = 0.84
	add_theme_stylebox_override("panel", background)
	custom_minimum_size.x = WIDTH
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	offset_top = TOP
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	add_child(column)
	_words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_words.custom_minimum_size.x = WIDTH - 40.0
	var foot := HBoxContainer.new()
	_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(_left)
	foot.add_child(_right)
	for part: Control in [_title, _place, _words, Look.space(4), _road, foot]:
		column.add_child(part)
	hide()
	world.voyage.begun.connect(_on_begun)
	world.voyage.resumed.connect(_on_resumed)
	world.voyage.reached.connect(_on_reached)


func _on_begun() -> void:
	var journey := _world.voyage.journey
	_show(tr("The journey begins"), "%s   →   %s" % [journey.from, Stages.LIST[-1].name],
		tr("We stop wherever we like. At the blue signs with a camera, everybody gets out for a picture."))


func _on_resumed() -> void:
	_show(tr("The journey goes on"), _world.voyage.journey.here, tr("Is everybody back in the car? Then off we go."))


func _on_reached(stage: int) -> void:
	var count := _world.voyage.journey.count()
	_show(tr("Stage %d of %d") % [count.x - 1, count.y], Stages.LIST[stage].name, tr(Stages.LIST[stage].words))


func _show(title: String, place: String, words: String) -> void:
	var journey := _world.voyage.journey
	_title.text = title.to_upper()
	_place.text = place
	_words.text = words
	for old in _road.get_children():
		old.queue_free()
	_road.add_child(StageStrip.new(journey))
	_left.text = "%s  ·  %s" % [L10n.distance(journey.trip.distance), L10n.hours(journey.trip.duration)] if journey.trip.distance > 1000.0 else ""
	_right.text = tr("Next stage: %s, %s km") % [Stages.LIST[journey.next].name, L10n.number(journey.left_to_next(), 0)]
	_time = 0.0
	reset_size()


func _process(delta: float) -> void:
	var player := _world.players[0]
	visible = _time < SHOWN and _world.voyage.driving() and not player.aloft() and not _world.towing.busy() and not player.hud.warns()
	if not visible:
		return
	_time += delta
	modulate.a = smoothstep(0.0, FADING, _time) * (1.0 - smoothstep(SHOWN - FADING, SHOWN, _time))
