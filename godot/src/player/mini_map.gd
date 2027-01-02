class_name MiniMap
extends Control
## Round map in the bottom left corner: the roads around the car, as on the navigation screen of the dashboard, turned
## the way it is heading. The other player and the opponents of a race are dots of their colour.

const MARGIN := 24.0  ## from the edges of the picture
const NARROW := 1000.0  ## a picture less wide than this is half a screen, two players side by side (px)
const LOW := 500.0  ## and one less high, two players one above the other: the name of the road is written beside the map (px)
const BACKGROUND := Color(0.050, 0.060, 0.072, 0.86)
const RANGE := Vector2(230.0, 420.0)  ## what the radius covers, at a standstill and at high speed (m)
const PHOTO_FROM := 900.0  ## and this far, a place where the family may stop for a picture (m)
const CHALET_FROM := 1500.0  ## the chalet shows from this far, on the rim, in its direction (m)
const CAR_PLACE := 0.28  ## the car stands below the centre, to see further ahead (share of the radius)

var player: Player
var world: World
var radius := 100.0
var picture := Vector2.ZERO  ## size of the player's picture
var _plan := RoadPlan.new()
var _over := Control.new()  ## what is drawn on top of the roads
var _reach := RANGE.x
var _heading := 0.0
var _dots: Array[Array] = []  ## place, colour, size
var _chalet := Vector2.INF  ## where it is drawn, if it is
var _camera := Vector2.INF  ## and where the next picture can be taken


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plan.reach = 560.0
	_plan.thickness = 1.8
	_plan.tints = [Color(0.66, 0.71, 0.78), Color(0.42, 0.47, 0.54)]
	_plan.material = ShaderMaterial.new()
	_plan.material.shader = preload("res://shaders/round.gdshader")
	add_child(_plan)
	add_child(_over)
	_over.draw.connect(_draw_over)


static func _radius_in(whole: Vector2) -> float:
	return clampf(whole.y * 0.14, 50.0, 100.0)


## Where one can write at the bottom of a picture of this size without covering the map: from the left (x) to the right (y).
## In the middle if the picture is wide enough, otherwise beside the map.
static func room_beside(whole: Vector2) -> Vector2:
	var left := MARGIN + 2.0 * _radius_in(whole) + 12.0
	return Vector2(left, whole.x - (MARGIN if whole.x < NARROW else left))


## Smaller when the picture is low: two players, one above the other.
func _arrange() -> void:
	radius = _radius_in(picture)
	position = Vector2(MARGIN, picture.y - MARGIN - 2.0 * radius)
	size = Vector2.ONE * 2.0 * radius
	_plan.material.set_shader_parameter("center", position + size / 2.0)
	_plan.material.set_shader_parameter("radius", radius - 2.0)
	queue_redraw()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if picture != get_viewport_rect().size:  # the window has changed, or the split screen
		picture = get_viewport_rect().size
		_arrange()
	var car := player.car
	var frame := car.get_global_transform_interpolated()
	var p := frame.origin + world.offset
	var here := Vector2(p.x, p.z)
	_plan.network = player.network()
	_plan.guide = player.directions.line
	_plan.recenter(here)
	_heading = atan2(-frame.basis.z.x, -frame.basis.z.z)  # north is towards -z
	_reach = lerpf(_reach, lerpf(RANGE.x, RANGE.y, clampf(player.speed() / 36.0, 0.0, 1.0)), 1.0 - exp(-1.5 * delta))
	var zoom := radius / _reach
	var t := Transform2D(_heading, Vector2.ZERO).scaled(Vector2(zoom, zoom))
	t.origin = _car_place() + t.basis_xform(_plan.center - here)
	_plan.transform = t
	_dots.clear()
	for c in world.race.racers:
		if c.player != player and not c.gone:
			_dot(c.car, c.tint, t, 5.0 if c.player else 4.0)
	if world.two_players() and not world.race.active():
		var other := world.players[1 - player.seat]
		_dot(other.car, Hud.TINTS[other.seat], t, 5.0)
	_chalet = Vector2.INF
	var chalet := world.chalet.global_position + world.offset
	if world.chalet.visible and not world.race.active() and chalet.distance_to(p) < CHALET_FROM:
		_chalet = _within(Vector2(chalet.x, chalet.z), t, 13.0)
	_camera = Vector2.INF
	for stop in PhotoStops.LIST:
		if stop.spot.distance_to(here) < PHOTO_FROM and world.voyage.album_for(stop.name) and player.seat == 0:
			_camera = _within(stop.spot, t, 13.0)
	_over.queue_redraw()


func _car_place() -> Vector2:
	return Vector2(radius, radius * (1.0 + CAR_PLACE))


## Someone else: at the edge, in their direction, when they are further than the map reaches.
func _dot(car: Car, tint: Color, t: Transform2D, dot_size: float) -> void:
	var p := car.get_global_transform_interpolated().origin + world.offset
	_dots.append([_within(Vector2(p.x, p.z), t, 9.0), tint, dot_size])


## A place of the world on the map, or on its rim, this far from the edge (px).
func _within(p: Vector2, t: Transform2D, margin: float) -> Vector2:
	var middle := Vector2.ONE * radius
	return middle + (t * (p - _plan.center) - middle).limit_length(radius - margin)


func _draw() -> void:
	draw_circle(Vector2.ONE * radius, radius, BACKGROUND, true, -1.0, true)


func _draw_over() -> void:
	var middle := Vector2.ONE * radius
	_over.draw_arc(middle, radius - 1.0, 0.0, TAU, 72, Color(0, 0, 0, 0.55), 6.0, true)
	_over.draw_arc(middle, radius - 1.0, 0.0, TAU, 72, Look.WHITE, 2.5, true)
	for d in _dots:
		_over.draw_circle(d[0], d[2] + 1.5, Look.WHITE, true, -1.0, true)
		_over.draw_circle(d[0], d[2], d[1], true, -1.0, true)
	if _chalet != Vector2.INF:
		_over.draw_circle(_chalet, 11.0, Color(0.02, 0.03, 0.04), true, -1.0, true)
		Pictograms.chalet(_over, _chalet, 14.0, Look.ACCENT)
	if _camera != Vector2.INF:
		_over.draw_circle(_camera, 11.0, Color(0.02, 0.03, 0.04), true, -1.0, true)
		Pictograms.camera(_over, _camera, 13.0, Look.ACCENT)
	var c := _car_place()
	for x: Array in [[15.0, Color(0.02, 0.04, 0.08)], [11.5, Look.WHITE]]:
		var s: float = x[0]
		var arrow := PackedVector2Array([c + Vector2(0, -s), c + Vector2(s * 0.74, s * 0.78), c + Vector2(0, s * 0.42), c + Vector2(-s * 0.74, s * 0.78)])
		_over.draw_colored_polygon(arrow, x[1])
	var n := middle + Vector2.UP.rotated(_heading) * (radius - 1.0)  # north, on the rim
	_over.draw_circle(n, 9.0, Color(0.02, 0.03, 0.04), true, -1.0, true)
	Lettering.write(_over, "N", n + Vector2(0.0, 4.7), 13, Color(1.0, 0.42, 0.34), 0.5, Look.bold())
