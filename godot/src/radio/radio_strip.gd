class_name RadioStrip
extends CanvasLayer
## The tiles of the radio, at the top of the screen: "off", the stations, the player's own music. The one listened to is
## larger, with its name and what it plays underneath. They leave by themselves a few seconds after the last gesture.

const STAY := 3.0  ## (s)
const APPEAR := 0.12  ## (s)
const LEAVE := 0.45  ## (s)
const SIDE := Vector2(64.0, 92.0)  ## of a tile, and of the chosen one
const GAP := 10.0
const TOP := 18.0
const TOP_AT_START := 170.0  ## under the starting lights of a race
const LONGEST_LINE := 620.0
const SHADE := 0.6
const DIM := Color(0.62, 0.62, 0.62)

var _radio: Radio
var _world: World
var _sheet := Control.new()
var _left := 0.0  ## time before the tiles leave (s)
var _shade := _make_shade()
var _grown := PackedFloat32Array()  ## of each tile: 0 small, 1 chosen


func install(radio: Radio, world: World) -> void:
	_radio = radio
	_world = world
	layer = 5  # above the players' displays, under the menus
	_sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.modulate.a = 0.0
	_sheet.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS  # the tiles are drawn much smaller than their picture
	_sheet.draw.connect(_draw_tiles)
	add_child(_sheet)
	list_tiles()
	hide()


func list_tiles() -> void:
	_grown.resize(_radio.stations.size() + 1)
	for i in _grown.size():
		_grown[i] = float(i == _radio.tile_shown())


func appear() -> void:
	if not visible:
		list_tiles()
	_left = STAY
	show()


func is_open() -> bool:
	return _left > 0.0


## A frozen strip would stay in the picture of the free camera, and behind the menus.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_left = 0.0
		_sheet.modulate.a = 0.0
		hide()


func _process(delta: float) -> void:
	if not visible:
		return
	_left = maxf(_left - delta, 0.0)
	_sheet.modulate.a = move_toward(_sheet.modulate.a, float(is_open()), delta / (APPEAR if is_open() else LEAVE))
	for i in _grown.size():
		_grown[i] = move_toward(_grown[i], float(i == _radio.tile_shown()), delta / APPEAR)
	visible = _sheet.modulate.a > 0.0 or is_open()
	_sheet.queue_redraw()


# ------------------------------------------------------------------ drawing

func _draw_tiles() -> void:
	var race := _world.race
	var starting := race.active() and race.state != Race.OVER and race.stopwatch < RaceOverlay.START_FADE
	var top := TOP_AT_START if starting else TOP
	_draw_shade(top)
	var wide := -GAP
	for grown in _grown:
		wide += lerpf(SIDE.x, SIDE.y, grown) + GAP
	var x := (_sheet.size.x - wide) / 2.0
	var middle := top + SIDE.y / 2.0
	_draw_key(Vector2(x - 30.0, middle), _key_of("gear_down", "previous_station"), 1.0)
	for i in _grown.size():
		var side := lerpf(SIDE.x, SIDE.y, _grown[i])
		_draw_tile(i, Rect2(x, middle - side / 2.0, side, side))
		x += side + GAP
	_draw_key(Vector2(x - GAP + 30.0, middle), _key_of("gear_up", "next_station"), 0.0)
	_draw_texts(top + SIDE.y)


## The picture is darker behind the tiles, without any visible edge: they can be read in front of snow as well as at night.
func _draw_shade(top: float) -> void:
	var middle := Vector2(_sheet.size.x / 2.0, top + SIDE.y * 0.75)
	_sheet.draw_texture_rect(_shade, Rect2(middle - Vector2(620.0, 210.0), Vector2(1240.0, 420.0)), false)


static func _make_shade() -> GradientTexture2D:
	var fade := Gradient.new()
	fade.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
	fade.offsets = [0.0, 0.45, 1.0]
	fade.colors = [Color(0, 0, 0, SHADE), Color(0, 0, 0, SHADE * 0.75), Color(0, 0, 0, 0)]
	var shade := GradientTexture2D.new()
	shade.gradient = fade
	shade.fill = GradientTexture2D.FILL_RADIAL
	shade.fill_from = Vector2(0.5, 0.5)
	shade.fill_to = Vector2(1.0, 0.5)
	shade.width = 256
	shade.height = 128
	return shade


func _draw_tile(index: int, place: Rect2) -> void:
	var tint := DIM.lerp(Color.WHITE, _grown[index])
	var station: RadioStation = _radio.stations[index - 1] if index > 0 else null
	if station and station.cover:
		_sheet.draw_texture_rect(station.cover, place, false, tint)
	else:
		_draw_plain_tile(place, tint, station)
	if _grown[index] > 0.0:
		var frame := StyleBoxFlat.new()
		frame.draw_center = false
		frame.border_color = Color(Look.WHITE, _grown[index])
		frame.set_border_width_all(4)
		frame.set_corner_radius_all(8)
		frame.anti_aliasing = true
		_sheet.draw_style_box(frame, place.grow(4.0))


## "Off" and the player's own music, in the manner of the others.
func _draw_plain_tile(place: Rect2, tint: Color, station: RadioStation) -> void:
	var ground := StyleBoxFlat.new()
	ground.bg_color = (Look.GREEN if station else Color("3a4048")) * tint
	ground.set_corner_radius_all(roundi(place.size.x * 0.05))
	_sheet.draw_style_box(ground, place)
	var light := Color("f0e7d3") * tint
	var center := place.position + place.size * Vector2(0.5, 0.37)
	if station:
		Pictograms.notes(_sheet, center, place.size.y * 0.46, light)
	else:
		Pictograms.power(_sheet, center, place.size.y * 0.42, light)
	var font_size := roundi(place.size.y * 0.21)
	var text := tr("my music") if station else tr("off")
	var fits := minf(place.size.x * 0.88 / Lettering.width(text, font_size, Look.bold()), 1.0)
	Lettering.write(_sheet, text, place.position + place.size * Vector2(0.065, 0.91), roundi(font_size * fits), light, 0.0, Look.bold())


func _draw_texts(y: float) -> void:
	var middle := _sheet.size.x / 2.0
	var edge := Color(0, 0, 0, 0.75)
	var to_download := tr("Four stations to download: Menu > Scenery") if _radio.lacks_stations() else ""
	if not _radio.on:
		Lettering.write_outlined(_sheet, tr("Radio off"), Vector2(middle, y + 36.0), 26, Look.WHITE, edge, 6, 0.5, Look.bold())
		Lettering.write_outlined(_sheet, to_download, Vector2(middle, y + 61.0), 14, Color(Look.WHITE, 0.8), edge, 4, 0.5)
		return
	var station := _radio.station
	Lettering.write_outlined(_sheet, _radio.name_of(station), Vector2(middle, y + 36.0), 26, Look.WHITE, edge, 6, 0.5, Look.bold())
	Lettering.write_outlined(_sheet, Lettering.shortened(_radio.what_plays(), 18, LONGEST_LINE), Vector2(middle, y + 61.0), 18, Look.WHITE, edge, 5, 0.5)
	var hints: Array[String] = [tr("%s: switch off") % _hint("radio")]
	if not station.live and not station.now().is_empty():
		hints.append(tr("%s: next track") % _hint("next_track"))
	if to_download:
		hints.append(to_download)
	Lettering.write_outlined(_sheet, "   ".join(hints), Vector2(middle, y + 83.0), 14, Color(Look.WHITE, 0.8), edge, 4, 0.5)


## The key that leads to the next tile, like the cap of a keyboard. alignment: 1 when it ends at this place.
func _draw_key(place: Vector2, text: String, alignment: float) -> void:
	var wide := maxf(Lettering.width(text, 16, Look.bold()) + 18.0, 30.0)
	var cap := Rect2(place.x - wide * alignment, place.y - 15.0, wide, 30.0)
	_sheet.draw_style_box(Look.plate(Color(Look.BLACK, 0.8), Color(Look.WHITE, 0.8), 0), cap)
	Lettering.write_centered(_sheet, text, cap.get_center(), 16, Look.WHITE)


## On a gamepad, the buttons of the gears are the handiest, when they are free.
func _key_of(gear: String, otherwise: String) -> String:
	var devices := Settings.devices
	var by_hand := _world.players.any(func(j: Player) -> bool: return j.car.drivetrain.manual)
	return _hint(gear if devices.gamepad_active and not by_hand else otherwise)


func _hint(action: String) -> String:
	return Settings.controls.hint(action, 0)
