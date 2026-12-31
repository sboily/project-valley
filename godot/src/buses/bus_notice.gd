class_name BusNotice
extends Control
## The next buses, for a player who has stopped beside a bus stop.

const REACH := 14.0  ## from the car to the post (m)
const STOPPED := 1.0  ## m/s
const BETWEEN_LOOKS := 0.5  ## (s)
const COUNT := 4  ## buses
const NIGHT_BLUE := Color("1c2a54")
const PALE := Color("f3f3ee")
const FAINT := Color("aeb6c8")
const ROW := 34.0  ## (px)

var _world: World
var _player: Player
var _stop: BusLines.Stop
var _next: Array[Array] = []
var _wait := 0.0
var _font := Look.bold(700)
var _background := Look.plate(Color("15171aee"), NIGHT_BLUE, 0)
var _header := Look.plate(NIGHT_BLUE, NIGHT_BLUE, 0)
var _badge := Look.plate(PALE, PALE, 0)


func _init(world: World, player: Player) -> void:
	_world = world
	_player = player
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = BETWEEN_LOOKS
	var stop: BusLines.Stop = null
	if _player.car.linear_velocity.length() < STOPPED and not _world.race.active():
		stop = _world.bus_stops.near(_player.world_position(), REACH)
	if stop == null and _stop == null:
		return
	_stop = stop
	_next = _world.traffic.buses.next_at(stop, COUNT) if stop else ([] as Array[Array])
	queue_redraw()


func _draw() -> void:
	if _stop == null:
		return
	var frame := Rect2(size.x - 388.0, size.y / 2.0 - 120.0, 360.0, 60.0 + ROW * maxi(_next.size(), 1))
	draw_style_box(_background, frame)
	draw_style_box(_header, Rect2(frame.position, Vector2(frame.size.x, 44.0)))
	_write(_stop.name, frame.position + Vector2(16, 30), 21, PALE)
	var y := frame.position.y + 52.0
	if _next.is_empty():
		_write(tr("No bus in this season"), Vector2(frame.position.x + 16.0, y + 23.0), 17, FAINT)
	for bus in _next:
		var badge := Rect2(frame.position.x + 14.0, y + 3.0, 42.0, 26.0)
		draw_style_box(_badge, badge)
		_write(bus[0].number, Vector2(badge.get_center().x, y + 23.0), 18, NIGHT_BLUE, 0.5)
		_write(bus[1], Vector2(badge.end.x + 12.0, y + 23.0), 18, PALE)
		_write(_wait_for(bus[2]), Vector2(frame.end.x - 16.0, y + 23.0), 18, PALE if bus[2] < 60.0 else FAINT, 1.0)
		y += ROW


## minutes: until it comes. Beyond an hour, the time when it does.
func _wait_for(minutes: float) -> String:
	if minutes < 1.0:
		return tr("now")
	if minutes < 60.0:
		return tr("%d min") % int(minutes)
	var time := int(_world.traffic.buses.minute + minutes) % 1440
	return tr("%d:%02d") % [time / 60, time % 60]


func _write(text: String, place: Vector2, height: int, colour: Color, share := 0.0) -> void:
	Lettering.write(self, text, place, height, colour, share, _font)
