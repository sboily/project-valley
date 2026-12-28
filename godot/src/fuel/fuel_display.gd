class_name FuelDisplay
extends Control
## What the screen says about fuel: gauge above the speed, instruction in the middle, pump display while refuelling.

const AMBER := Color("ffb020")
const RED := Color("ff6a55")
const WHITE := Color("f3f3ee")
const BLACK := Color("15171a")
const SHADOW := Color(0, 0, 0, 0.75)
const RHYTHM := 0.1  ## between two drawings, except while refuelling, when the figures of the pump roll (s)
const SEGMENTS := 10  ## of the gauge
const TEXT_SIZE := 19

var _fuel: Fuel
var _wait := 0.0
var _last_state := -1  ## the situation at the last drawing
var _font := Look.bold(700)
var _white_plate := Look.plate(WHITE, BLACK, 0)
var _key_plate := Look.plate(Color("ffc800"), BLACK, 0)
var _pump_plate := Look.plate(Color("232427"), Color("c8201c"), 0)


func _init(fuel: Fuel) -> void:
	_fuel = fuel
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _process(delta: float) -> void:
	_wait -= delta
	if (_wait <= 0.0 or _fuel.state == Fuel.REFUELLING or _fuel.state != _last_state) and is_visible_in_tree():
		_wait = RHYTHM
		_last_state = _fuel.state
		queue_redraw()


func _draw() -> void:
	var dials := _fuel.player.reads_dials()  # the gauge is on the dashboard too
	if not dials:
		_draw_gauge()
	if _fuel.share() < 0.3 and _fuel.pump == null:
		_draw_station(size.y - (54.0 if dials else 132.0))
	if _fuel.state == Fuel.REFUELLING:
		_draw_pump()
	var instruction := _fuel.instruction()
	if not instruction.is_empty():
		_draw_instruction(instruction[0], instruction[1])


func _draw_gauge() -> void:
	var share := _fuel.share()
	var low := share < Fuel.RESERVE
	var color := RED if low else AMBER if share < 0.25 else WHITE
	if low and Time.get_ticks_msec() % 1000 > 620:
		color = Color(color, 0.35)
	var frame := Rect2(size.x - 198.0, size.y - 100.0, 170.0, 12.0)
	draw_rect(frame.grow(3.0), Color(0, 0, 0, 0.55))
	for i in SEGMENTS:
		var full := clampf(share * SEGMENTS - i, 0.0, 1.0)
		var segment := Rect2(frame.position + Vector2(i * 17.0, 0), Vector2(15.0, frame.size.y))
		draw_rect(segment, Color(1, 1, 1, 0.14))
		if full > 0.0:
			draw_rect(Rect2(segment.position, Vector2(15.0 * full, frame.size.y)), color)
	Pictograms.fuel(self, Vector2(frame.position.x - 18.0, frame.get_center().y), 18.0, color)
	_write_left_of(Vector2(size.x - 28.0, frame.position.y - 10.0), "%d L  ·  %d km" % [ceili(_fuel.litres), roundi(_fuel.range_km())], WHITE)


## Distance to the next station.
func _draw_station(y: float) -> void:
	var station := _fuel.stations.upcoming()
	if station.is_empty():
		return
	var distance := tr("very close")
	if station.km >= 0.05:
		distance = (tr("%s km back") if station.behind else tr("in %s km")) % L10n.number(station.km, 1)
	_write_left_of(Vector2(size.x - 28.0, y), tr("Fuel station: %s, %s") % [station.name, distance], RED if _fuel.share() < Fuel.RESERVE else AMBER)


## White plate with a black border, key on a yellow background.
func _draw_instruction(key: String, text: String) -> void:
	var key_width := _width(key, TEXT_SIZE) + 18.0 if key != "" else 0.0
	var text_x := 14.0 + (key_width + 8.0 if key != "" else 0.0)
	var width := _width(text, TEXT_SIZE) + 14.0 + text_x
	var frame := Rect2((size.x - width) / 2.0, size.y - 176.0, width, 44.0)
	draw_style_box(_white_plate, frame)
	if key != "":
		var badge := Rect2(frame.position + Vector2(8, 8), Vector2(key_width, 28))
		draw_style_box(_key_plate, badge)
		_write(badge.position + Vector2(9, 21), key, TEXT_SIZE, BLACK)
	_write(frame.position + Vector2(text_x, 29), text, TEXT_SIZE, BLACK)


## The figures of the pump. On the right: the car and the pump stay visible.
func _draw_pump() -> void:
	var frame := Rect2(size.x - 368.0, size.y / 2.0 - 120.0, 340.0, 184.0)
	draw_style_box(_pump_plate, frame)
	_write(frame.position + Vector2(18, 32), tr(_fuel.fuel_type()), 20, WHITE)
	var price := tr("€%s / L") % L10n.number(Fuel.PRICE[_fuel.fuel_type()], 3)
	_write(Vector2(frame.end.x - 18.0, frame.position.y + 32.0), price, 20, WHITE, 1.0)
	var y := frame.position.y + 46.0
	for line: Array in [[_fuel.served, tr("litres")], [_fuel.amount(), tr("euros")]]:
		var screen := Rect2(frame.position.x + 16.0, y, frame.size.x - 32.0, 46.0)
		draw_rect(screen, Color("0d1a14"))
		var figures := L10n.number(line[0], 2)
		_write(Vector2(screen.end.x - 84.0, y + 37.0), figures, 38, Color("c9f5d6"), 1.0)
		_write(Vector2(screen.end.x - 74.0, y + 35.0), line[1], 18, Color("9fc7ae"))
		y += 52.0
	var level := Rect2(frame.position.x + 16.0, frame.end.y - 24.0, frame.size.x - 32.0, 10.0)
	draw_rect(level, Color("0d1a14"))
	draw_rect(Rect2(level.position, Vector2(level.size.x * _fuel.share(), level.size.y)), PumpHose.COLORS[_fuel.fuel_type()])


func _width(text: String, font_size: int) -> float:
	return Lettering.width(text, font_size, _font)


func _write(p: Vector2, text: String, font_size: int, color: Color, alignment := 0.0) -> void:
	Lettering.write(self, text, p, font_size, color, alignment, _font)


## Text on the picture itself, with a dark outline, ending at that point.
func _write_left_of(p: Vector2, text: String, color: Color) -> void:
	Lettering.write_outlined(self, text, p, 16, color, SHADOW, 6, 1.0, _font)
