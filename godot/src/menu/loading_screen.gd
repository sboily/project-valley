class_name LoadingScreen
extends ColorRect
## Hides the picture until the scenery is there, after a jump and at start-up. The game waits meanwhile.

signal over  ## the scenery is there

const FADE := 2.5  ## per second
const SETTLING := 0.7  ## time for the cars to come down onto their wheels (s)

var active := false
var trial: PictureTrial  ## to be made behind this screen before it goes, if any
var text_shown := true:  ## false while a page of the menu covers it
	set(yes):
		text_shown = yes
		_column.visible = yes
		_picture.modulate = Color(0.35, 0.39, 0.44) if yes else Color.WHITE
var _world: World
var _words := ""  ## to be read the next time, instead of the usual ones
var _settling := 0.0  ## time left for it (s)
var _picture := Look.backdrop()
var _column := VBoxContainer.new()
var _text := Look.label("Loading the landscape", 22, Look.WHITE, true)
var _gauge := Look.gauge()


func _init(world: World) -> void:
	_world = world
	color = Look.NIGHT
	set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_picture)
	text_shown = true
	_column.set_anchors_preset(Control.PRESET_CENTER)
	_column.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_column.grow_vertical = Control.GROW_DIRECTION_BOTH
	_column.custom_minimum_size.x = 360
	add_child(_column)
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_column.add_child(_text)
	_column.add_child(_gauge)


## Something else to read, the next time it appears.
func say(words: String) -> void:
	_words = words


## Appears if anything is missing around the cars. settle: the game stays paused afterwards, so the cars come down onto
## the road behind this screen; otherwise they would hang where they were let go.
func cover(settle := false) -> void:
	_text.text = _words if _words != "" else "Loading the landscape"
	_words = ""
	if _settling > 0.0:
		_let_settle(false)
	_settling = SETTLING if settle else 0.0
	if settle or trial or _world.progress() < 1.0 or _world.still():
		active = true
		get_tree().paused = true
		modulate.a = 1.0
		show()


func _process(delta: float) -> void:
	if active:
		var progress := _world.progress()
		_gauge.value = progress * 100.0
		if progress < 1.0 or _world.still():
			return
		if _settling > 0.0:
			_settling -= delta
			_let_settle(_settling > 0.0)
			return
		if trial:
			_text.text = tr("Adjusting the picture to this computer")
			_gauge.value = trial.progress() * 100.0
			if trial.advance():
				trial = null
			return
		active = false
		over.emit()
	elif visible:
		modulate.a = move_toward(modulate.a, 0.0, delta * FADE)
		visible = modulate.a > 0.0


## The game runs, brakes held and without a sound.
func _let_settle(yes: bool) -> void:
	for player in _world.players:
		player.car.retained = yes
	AudioServer.set_bus_mute(0, yes)
	get_tree().paused = not yes
