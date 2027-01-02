class_name Hud
extends CanvasLayer
## Speed, time and position along the route. With two players: where the other one is, and the countdown when they are
## too far away.

const RHYTHM := 0.1  ## place and altitude are read ten times a second, not every frame (s)
const OTHER_SIZE := 18  ## of the letters that tell where the other player is
const BESIDE_RACE := 196.0  ## the room left for them in half a screen, during a race (px)
const TINTS: Array[Color] = [Color("c1121f"), Color("1b4f9c")]  ## one colour per player: red, blue

var player: Player
var _wait := 0.0
var _world: World
var _map: MiniMap
var _aloft := false  ## in the microlight: nothing about the car is shown


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE


func install(world: World, j: Player) -> void:
	_world = world
	player = j
	_write_name()
	Settings.change.connect(_write_name)
	var plate: StyleBoxFlat = $Player.get_theme_stylebox("normal").duplicate()
	plate.bg_color = TINTS[j.seat]
	$Player.add_theme_stylebox_override("normal", plate)
	var race_overlay := RaceOverlay.new()
	race_overlay.player = j
	race_overlay.race = world.race
	add_child(race_overlay)
	var r := GearDisplay.new()
	r.car = j.car
	add_child(r)
	_map = MiniMap.new()
	_map.player = j
	_map.world = world
	add_child(_map)
	move_child(_map, 0)
	var f := SignalArrows.new()
	f.player = j
	add_child(f)


func _write_name() -> void:
	$Player.text = L10n.player(player.saved_name())


func _process(delta: float) -> void:
	if player == null:
		return
	var film := _world.race.film < 1.0  # presentation of the grid: only the name of the race
	var dials := player.reads_dials()
	$Speed.visible = not film and not dials
	for x: CanvasItem in [$Clock, $Trip]:
		x.visible = not film and not (dials and player.on_map())
	_map.visible = $Trip.visible and Settings.value("mini_map")
	_make_room()
	if player.aloft() != _aloft:
		_aloft = not _aloft
		_show_the_car(not _aloft)
	$Speed.text = "%d km/h" % (0 if player.car.retained else roundi(player.speed() * 3.6))
	$Clock.text = _world.day_cycle.text()
	_wait -= delta
	if _wait <= 0.0:
		_wait = RHYTHM
		_locate()
		_locate_other()


func _show_the_car(yes: bool) -> void:
	for part in get_children():
		if (part is FuelDisplay or part is DamageDisplay or part is Assistance or part is BusNotice or part is ClosedRoadNotice
				or part is PhotoPrompt or part is SignalArrows):
			(part as Control).modulate.a = 1.0 if yes else 0.0


## The place is written above the small map, or beside it in a low picture.
func _make_room() -> void:
	var beside := _map.picture.y < MiniMap.LOW
	var here := Vector2(MiniMap.MARGIN, -20.0)
	if _map.visible:
		here += Vector2(2.0 * _map.radius + 14.0, 0.0) if beside else Vector2(0.0, -2.0 * _map.radius - 12.0)
	if $Trip.offset_left != here.x or $Trip.offset_bottom != here.y:
		$Trip.offset_left = here.x
		$Trip.offset_right = here.x + 676.0
		$Trip.offset_bottom = here.y
		$Trip.offset_top = here.y - 100.0


func _locate() -> void:
	$Fps.visible = Settings.value("frame_counter") and player.seat == 0
	$Fps.text = tr("%d fps") % Engine.get_frames_per_second()
	if player.aloft():
		$Trip.text = _describe_flight(player.world_position())
		return
	var l := player.place()
	if player.directions.active() or l.district != "":
		var street: String = l.road_name if l.road_name != "" else "Briançon"
		var area: String = l.district if l.district != "" else "Briançon"
		var lines := PackedStringArray([street, "%s · %d m" % [area, l.altitude]])
		if street == area:
			lines = PackedStringArray(["%s · %d m" % [street, l.altitude]])
		if player.directions.active():
			var distance := player.directions.metres
			var left := "%d m" % roundi(distance) if distance < 1000 else L10n.number(distance / 1000, 1) + " km"
			lines.append("%s · %s" % [player.directions.title, left] if distance > 0 else tr("Recalculating…"))
		$Trip.text = "\n".join(lines)
		return
	if l.off:
		$Trip.text = tr("%s\nOff the route · altitude %d m") % [l.road_name, l.altitude]
		return
	var next: String = l.next_village if l.finish else tr("%s in %s km") % [l.next_village, L10n.number(l.remaining, 1)]
	if player.seat == 0 and _world.voyage.driving():
		next += "  ·  " + tr("the chalet in %s km") % L10n.number(_world.voyage.journey.left(), 0)
	$Trip.text = tr("%s\nkm %s / %.0f · altitude %d m\n%s") % [l.road_name, L10n.number(l.km, 1), l.total, l.altitude, next]


## Nearest village, altitude, height above the ground and rate of climb.
func _describe_flight(here: Vector3) -> String:
	var flight := _world.microlight
	var above := tr("%d m above the ground") % roundi(flight.height) if not flight.model.rolling else tr("on the ground")
	return tr("%s\nAltitude %d m · %s\nClimb: %s m/s") % [_world.place_name_at(here), roundi(here.y), above, L10n.number(flight.climb_rate, 1)]


## To be read again at once, without waiting for the next turn.
func reread() -> void:
	_wait = 0.0


## Something calls for a reaction, in the middle of the picture: the rest can wait.
func warns() -> bool:
	return $Alert.visible


## With two players: the distance to the other one, and whether they are ahead or behind.
func _locate_other() -> void:
	var two := _world.two_players()
	$Player.visible = two
	$Fps.position.y = 78.0 if two else 16.0
	$OtherPlayer.visible = two
	var alert := _alert()
	$Alert.visible = alert != ""
	$Alert/Message.text = alert
	if not two:
		return
	var other := _world.players[1 - player.seat]
	var offset_to := other.car.global_position - player.car.global_position
	var d := offset_to.length()
	var distance := "%d m" % (roundi(d / 10.0) * 10) if d < 995.0 else L10n.number(d / 1000.0, 1) + " km"
	var side := tr("ahead") if offset_to.dot(player.car.global_basis.z) > 0.0 else tr("behind")
	$OtherPlayer.text = tr("%s: %s %s") % [L10n.player(other.saved_name()), distance, side] if d > 30.0 else ""
	var beside := _map.picture.x < MiniMap.NARROW and _world.race.active()  # of what is written in the middle during a race
	var fits := Lettering.fitting($OtherPlayer.text, OTHER_SIZE, 12, BESIDE_RACE) if beside else OTHER_SIZE
	if $OtherPlayer.get_theme_font_size("font_size") != fits:
		$OtherPlayer.add_theme_font_size_override("font_size", fits)


## What calls for a reaction: the other is too far; in a race, wrong way or shortcut.
func _alert() -> String:
	if _world.two_players() and _world.leash.separation > 0.0:
		var who := _world.leash.pushed_aside()
		var remaining := ceili(Leash.PATIENCE - _world.leash.separation)
		if player == who[0]:
			return tr("You are too far from player %d\nBack to them in %d s") % [who[1].seat + 1, remaining]
		return tr("Player %d is too far away\nThey come back to you in %d s") % [who[0].seat + 1, remaining]
	if player.way_back.off > Placement.OFF_ROAD - 3.0:
		return tr("You are off the road\nBack on it in %d s") % ceili(Placement.OFF_ROAD - player.way_back.off)
	var c := _world.race.racer(player)
	if c and c.off:
		return tr("You have left the race\n%s: rejoin it") % Settings.controls.hint("recenter", player.seat)
	if c and c.wrong_way > 2.0:
		return tr("Turn around!\nThe finish is the other way")
	return ""


## Turn signal lamps, above the speed, when the dashboard does not show them.
class SignalArrows extends Control:
	var player: Player
	var _seen := Vector2.ZERO

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(_delta: float) -> void:
		var e := player.car.signals.flashes if not player.reads_dials() else Vector2.ZERO
		if e != _seen:
			_seen = e
			queue_redraw()

	func _draw() -> void:
		for k in 2:
			if _seen[k] > 0.0:
				var q := Vector2(size.x - 28.0 - 11.0 - (1 - k) * 40.0, size.y - 152.0)
				Pictograms.arrow(self, q, 26.0, 1 - 2 * k, Color(0, 0, 0, 0.55))
				Pictograms.arrow(self, q, 20.0, 1 - 2 * k, Color(0.25, 0.95, 0.40))


## With the manual gearbox: the current gear and the rev counter, to the left of the speed. Everything turns red when
## it is time to change.
class GearDisplay extends Control:
	var car: Car

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(_delta: float) -> void:
		visible = car.drivetrain.manual and not (car.player and (car.player.reads_dials() or car.player.aloft()))
		if visible:
			queue_redraw()

	func _draw() -> void:
		var revs := clampf(car.drivetrain.rpm / float(car.spec.max_rpm), 0.0, 1.0)
		var fast := revs > 0.93
		var r := Rect2(size.x - 292.0, size.y - 76.0, 50.0, 50.0)
		var background := StyleBoxFlat.new()
		background.bg_color = Look.RED if fast else Color(0.03, 0.035, 0.04, 0.75)
		background.set_corner_radius_all(6)
		draw_style_box(background, r)
		var t := "R" if car.drivetrain.gear < 0 else str(car.drivetrain.gear)
		Lettering.write(self, t, Vector2(r.position.x + 25.0, r.end.y - 11.0), 38, Look.WHITE, 0.5, Look.bold())
		var b := Rect2(r.position.x, r.end.y + 5.0, size.x - 28.0 - r.position.x, 6.0)
		draw_rect(b.grow(2.0), Color(0, 0, 0, 0.55))
		draw_rect(Rect2(b.position, Vector2(b.size.x * revs, b.size.y)), Look.RED if fast else Look.WHITE)
