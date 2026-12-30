class_name DamageDisplay
extends Control
## The car seen from above, on the screen, once it has suffered: what is dented, broken or worn. And what to do when it no
## longer runs.

const RHYTHM := 0.1  ## between two drawings (s)
const CAR := Vector2(34.0, 74.0)  ## size on the screen (px)
const FINE := Color(1, 1, 1, 0.30)
const HURT := Color("ffb020")
const DEAD := Color("ff5340")
const SIDES: Array[Vector3] = [Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(-1, 0, 0)]  ## front, left, rear, right
## Shares of the drawing, from its middle: bumpers and doors in the order of SIDES, then bonnet, windscreen.
const PARTS: Array[Rect2] = [
	Rect2(-0.42, -0.50, 0.84, 0.09), Rect2(-0.50, -0.38, 0.13, 0.76), Rect2(-0.42, 0.41, 0.84, 0.09), Rect2(0.37, -0.38, 0.13, 0.76),
]
const BONNET := Rect2(-0.32, -0.38, 0.64, 0.24)
const GLASS := Rect2(-0.32, -0.12, 0.64, 0.11)
const ROOF := Rect2(-0.32, 0.02, 0.64, 0.36)

var _repairs: Repairs
var _wait := 0.0


func _init(repairs: Repairs) -> void:
	_repairs = repairs
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _process(delta: float) -> void:
	visible = not _repairs.damage().is_new()
	_wait -= delta
	if visible and _wait <= 0.0:
		_wait = RHYTHM
		queue_redraw()


func _draw() -> void:
	if not _repairs.player.reads_dials():
		_draw_car(Vector2(size.x - 28.0 - CAR.x / 2.0 - 8.0, size.y - 236.0))
	var instruction := _repairs.instruction()
	if not instruction.is_empty():
		KeyPlate.draw(self, instruction[0], instruction[1])


func _draw_car(center: Vector2) -> void:
	var damage := _repairs.damage()
	var car := _repairs.player.car
	var background := StyleBoxFlat.new()
	background.bg_color = Color(0, 0, 0, 0.45)
	background.set_corner_radius_all(6)
	draw_style_box(background, Rect2(center - CAR / 2.0, CAR).grow(8.0))
	for i in 4:
		_fill(center, PARTS[i], damage.dents.worst(SIDES[i], car.half_size, car.middle))
	_fill(center, BONNET, damage.wear)
	_fill(center, GLASS, damage.blows.size() * 0.5)
	_fill(center, ROOF, 0.0)
	for side in 2:
		var lamp := center + Vector2((side * 2.0 - 1.0) * 0.36, -0.455) * CAR
		draw_circle(lamp, 3.2, DEAD if damage.broken_lamps[side] > 0.0 else Look.WHITE, true, -1.0, true)
	if damage.pull != 0.0:
		Pictograms.arrow(self, center + Vector2(0.0, 0.2) * CAR, 17.0, 1 if damage.pull > 0.0 else -1, HURT)


func _fill(center: Vector2, part: Rect2, suffered: float) -> void:
	var color := FINE
	if suffered > 0.02:
		color = Color(HURT, 0.55).lerp(HURT, minf(suffered * 4.0, 1.0)).lerp(DEAD, smoothstep(0.35, 0.85, suffered))
	draw_rect(Rect2(center + part.position * CAR, part.size * CAR), color)
