class_name LoadingScreen
extends ColorRect
## Hides the picture until the scenery is there, after a jump and at start-up. The game waits meanwhile.

signal over  ## the scenery is there

const FADE := 2.5  ## per second

var active := false
var text_shown := true:  ## false while a page of the menu covers it
	set(yes):
		text_shown = yes
		_column.visible = yes
var _world: World
var _column := VBoxContainer.new()
var _text := Look.label("Loading the landscape", 22, Look.WHITE, true)
var _gauge := Look.gauge()


func _init(world: World) -> void:
	_world = world
	color = Look.NIGHT
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_column.set_anchors_preset(Control.PRESET_CENTER)
	_column.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_column.grow_vertical = Control.GROW_DIRECTION_BOTH
	_column.custom_minimum_size.x = 360
	add_child(_column)
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_column.add_child(_text)
	_column.add_child(_gauge)


## Appears if anything is missing around the cars.
func cover() -> void:
	if _world.progress() < 1.0 or _world.still():
		active = true
		get_tree().paused = true
		modulate.a = 1.0
		show()


func _process(delta: float) -> void:
	if active:
		var progress := _world.progress()
		_gauge.value = progress * 100.0
		if progress >= 1.0 and not _world.still():
			active = false
			over.emit()
	elif visible:
		modulate.a = move_toward(modulate.a, 0.0, delta * FADE)
		visible = modulate.a > 0.0
