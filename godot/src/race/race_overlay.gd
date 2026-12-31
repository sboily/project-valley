class_name RaceOverlay
extends Control
## During a race, in each player's picture: their place or what is left on their clock, their time, who is ahead and who
## follows, where all the racers are, the next checkpoint, and the starting lights.

const RHYTHM := 0.1  ## redrawn ten times a second (s)
const LEFT := 24.0
const START_FADE := 1.6  ## the lights and "Go!" fade out in this time (s)
const REACH := 80.0  ## a racer's name can be read above their car up to this distance (m)
const MARGIN := 36.0  ## no text comes closer to the sides of the picture (px)
const TIGHTEST := 0.62  ## a text too long for the picture is made smaller, down to this share of its size, then folded

var player: Player
var race: Race
var _wait := 0.0
var _names := Control.new()  ## these are redrawn every frame


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_names.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_names.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_names.show_behind_parent = true
	_names.draw.connect(_draw_names)
	add_child(_names)


func _process(delta: float) -> void:
	_wait -= delta
	if visible != race.active():
		visible = race.active()
		_wait = 0.0
	if visible:
		_names.queue_redraw()
	if visible and (_wait <= 0.0 or race.state == Race.INTRO or race.state == Race.COUNTDOWN or race.stopwatch < START_FADE and race.state == Race.RACING):
		_wait = RHYTHM
		queue_redraw()


## The name of each racer in sight, above their car. The nearest ones hide the others.
func _draw_names() -> void:
	var cam := get_viewport().get_camera_3d()  # with two players, that of their half of the screen
	var me := race.racer(player)
	var taken: Array[Rect2] = []
	var seen: Array = []
	for c in race.racers:
		var p := c.car.get_global_transform_interpolated().origin + Vector3.UP * (float(c.car.spec.head.y) + 0.5)
		var d := cam.global_position.distance_to(p)
		if c != me and not c.gone and d < REACH and d > 4.0 and not cam.is_position_behind(p):
			seen.append([d, c, cam.unproject_position(p)])
	seen.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for x: Array in seen:
		var font_size := roundi(lerpf(12.0, 9.0, clampf((x[0] - 8.0) / 40.0, 0.0, 1.0)))
		var text := L10n.player(x[1].name)
		var l := Lettering.width(text, font_size)
		var here := Rect2(x[2] - Vector2(l / 2.0 + 3.0, font_size + 1.0), Vector2(l + 6.0, font_size + 4.0))
		if taken.any(func(q: Rect2) -> bool: return q.intersects(here)):
			continue
		taken.append(here)
		var overlay := 0.85 * clampf((REACH - x[0]) / 25.0, 0.0, 1.0)
		Lettering.write_outlined(_names, text, x[2], font_size, Color(1, 1, 1, overlay), Color(0, 0, 0, 0.6 * overlay), 3, 0.5)


func _draw() -> void:
	var c := race.racer(player)
	if c == null:
		return
	if race.film < 1.0:
		_title()
		return
	var y := 88.0 if race.world.two_players() else 40.0 if Settings.value("frame_counter") else 18.0
	if race.rules is AgainstTheClock:
		_clock(y, (race.rules as AgainstTheClock).left(c))
	else:
		_place(y, c)
	_write(Vector2(LEFT, y + 94), L10n.duration(c.time if c.time >= 0.0 else race.stopwatch + c.late, true), 28, 0.0, Look.bold())
	if race.state == Race.RACING and not c.is_done():
		_neighbours(y + 120, c)
	if not race.world.radio.strip.visible:  # the tiles of the radio take its place for a moment
		_progression(c)
	if race.state != Race.OVER and race.stopwatch < START_FADE:
		_lights()
	elif race.state == Race.RACING and (c.is_done() or race.stopwatch < c.news_until):
		_news(c)


## A white plate, or a red one when there is trouble; what is written on it goes with it.
func _plate(y: float, wide: float, trouble: bool) -> Color:
	draw_style_box(Look.plate(Look.RED if trouble else Look.WHITE, Look.WHITE if trouble else Look.BLACK, 0), Rect2(LEFT, y, wide, 62))
	return Look.WHITE if trouble else Look.BLACK


## "3rd of 6", in red if that is not enough for the next checkpoint.
func _place(y: float, me: Racer) -> void:
	var elimination := race.rules as Elimination
	var n := str(me.rank)
	var racing := race.racers.filter(func(q: Racer) -> bool: return not q.out).size()
	var others := tr("of %d") % (race.racers.size() if me.out else racing)
	var middle := maxf(Lettering.width(n, 48, Look.bold()) + 22.0, 68.0)  # from there, "of 6"
	var wide := maxf(middle + Lettering.width(others, 18) + 12.0, 122.0)
	var ink := _plate(y, wide, elimination != null and race.state == Race.RACING and not elimination.is_safe(me))
	var x := LEFT + 14.0
	Lettering.write(self, n, Vector2(x, y + 47), 48, ink, 0.0, Look.bold())
	x += Lettering.width(n, 48, Look.bold()) + 1.0
	Lettering.write(self, L10n.ordinal_suffix(me.rank), Vector2(x, y + 29), 22, ink, 0.0, Look.bold())
	Lettering.write(self, others, Vector2(LEFT + middle, y + 46), 18, ink)


## What is left before the next checkpoint closes: "34.2", or "2:07" beyond a minute.
func _clock(y: float, left: float) -> void:
	var text := L10n.number(floorf(left * 10.0) / 10.0, 1) if left < 60.0 else "%d:%02d" % [int(left) / 60, int(left) % 60]
	var ink := _plate(y, 142.0, left < AgainstTheClock.HURRY)
	Lettering.write(self, text, Vector2(LEFT + 71.0, y + 47), 48, ink, 0.5, Look.bold())


## What has just happened to this racer. Once it is over for them, how far the other player still has to go.
func _news(me: Racer) -> void:
	var y := size.y * (0.30 if size.x > size.y else 0.38)  # in a narrow picture, below the times of the others
	var finished := me.has_finished() and race.racers.size() > 1
	y = _center_on(y, tr("%s!") % L10n.ordinal(me.rank) if finished else tr("Finished!") if me.has_finished() else me.news[0], 76) + 40.0
	if not me.has_finished():
		y = _center_on(y, me.news[1], 24) + 32.0
	var remaining := race.racers.filter(func(q: Racer) -> bool: return q.player != null and not q.is_done())
	if me.is_done() and not remaining.is_empty():
		var left := L10n.number(maxf(race.length - remaining[0].s, 0.0) / 1000.0, 1)
		_center_on(y, tr("%s is still racing: %s km") % [L10n.player(remaining[0].name), left], 24)


## How many go on after the next checkpoint, if some do not; then who is just ahead, and who follows.
func _neighbours(y: float, me: Racer) -> void:
	var elimination := race.rules as Elimination
	if elimination and me.gates < elimination.places.size():
		_write(Vector2(LEFT, y), tr("The first %d go on") % elimination.places[me.gates], 19)
		y += 26.0
	var i := race.racers.find(me)
	if i > 0:
		_neighbour(y, race.racers[i - 1], me)
	if i < race.racers.size() - 1 and not race.racers[i + 1].out:
		_neighbour(y + 23.0, race.racers[i + 1], me)


## The gap to the racer ahead or behind, in seconds.
func _neighbour(y: float, other: Racer, me: Racer) -> void:
	var d := other.s - me.s
	var t := absf(d) / maxf((me if d > 0.0 else other).driver.v, 5.0)
	var who := L10n.player(other.name)
	var text := tr("%s has finished") % who
	if other.time < 0.0 and t < 60.0:
		text = tr("%s %s s %s") % [who, L10n.number(t, 1), tr("ahead") if d > 0.0 else tr("behind")]
	elif other.time < 0.0:
		text = tr("%s, %s km away") % [who, L10n.number(absf(d) / 1000.0, 1)]
	_write(Vector2(LEFT + 18, y), text, 17)
	draw_circle(Vector2(LEFT + 6, y - 6), 6.5, Look.BLACK)
	draw_circle(Vector2(LEFT + 6, y - 6), 5.0, other.tint)


## The race in one line: from the start, on the left, to the chequered flag, with a dot for each racer and a stroke for each
## checkpoint.
func _progression(me: Racer) -> void:
	var wide := minf(420.0, size.x - 560.0)
	var x0 := (size.x - wide) / 2.0
	var y := 30.0
	draw_line(Vector2(x0 - 2, y), Vector2(x0 + wide + 2, y), Color(0, 0, 0, 0.75), 9.0)
	draw_line(Vector2(x0, y), Vector2(x0 + wide, y), Look.WHITE, 5.0)
	for k in race.rules.gates.size():
		var p := Vector2(x0 + wide * race.rules.gates[k] / race.length, y)
		draw_line(p + Vector2(0, -9), p + Vector2(0, 9), Look.BLACK, 5.0)
		draw_line(p + Vector2(0, -8), p + Vector2(0, 8), Look.ACCENT if k < me.gates else Look.WHITE, 3.0)
	for i in 3:
		for k in 4:
			draw_rect(Rect2(x0 + wide + 4 + i * 5, y - 10 + k * 5, 5, 5), Look.WHITE if (i + k) % 2 == 0 else Look.BLACK)
	for passed in 2:  # the players on top of the opponents
		for q in race.racers:
			if (q.player != null) != (passed == 1) or q.gone or q.out and q != me:
				continue
			var p := Vector2(x0 + wide * clampf(q.s / race.length, 0.0, 1.0), y)
			var r := 5.5 if q.player == null else 8.5 if q == me else 7.0
			draw_circle(p, r + 2.0, Look.WHITE if q.player else Look.BLACK)
			draw_circle(p, r, q.tint)
	_center_on(y + 34, _next(me), 18)


## "Finish in 3.2 km", or the next checkpoint.
func _next(me: Racer) -> String:
	if me.is_done():
		return tr("Finished") if me.has_finished() else tr("Out of the race")
	var left := maxf(race.rules.aim(me) - maxf(me.s, 0.0), 0.0)
	var count := race.rules.gates.size()
	if me.gates >= count:
		return tr("Finish in %s km") % L10n.number(left / 1000.0, 1)
	return tr("Checkpoint %d of %d in %s") % [me.gates + 1, count, L10n.distance(snappedf(left, 10.0))]


## During the presentation: the name of the race on a sign, and how to skip.
func _title() -> void:
	var f := race.spec
	var lines: Array[String] = ["%s km" % L10n.number(f.km, 1) if f.km < 99.5 else "%d km" % roundi(f.km)]
	if absi(f.climb) > 20:
		lines[0] += tr(", %d m %s") % [absi(f.climb), tr("higher at the finish") if f.climb > 0 else tr("lower at the finish")]
	lines.append(RaceRules.field(race.rules.kind))
	if not race.rules.gates.is_empty():
		lines.append(RaceRules.outline(race.rules.kind, f.km))
	var r: Dictionary = Settings.records.get(RaceRules.record_key(f.key, race.rules.kind), {})
	if r.has(player.saved_name()):
		lines.append(tr("Your best time: %s") % L10n.duration(r[player.saved_name()][0]))
	var widest := size.x - 2.0 * 48.0 - 44.0
	var name_size := Lettering.fitting(tr(f.name), 34, 22, widest, Look.bold())
	var wide := Lettering.width(tr(f.name), name_size, Look.bold())
	lines.assign(Array(Lettering.folded("\n".join(lines), 19, widest)))
	for l in lines:
		wide = maxf(wide, Lettering.width(l, 19))
	var high := 68.0 + 27.0 * lines.size()
	var corner := Vector2(48.0, size.y - 56.0 - high)
	var overlay := smoothstep(0.0, 0.06, race.film) * (1.0 - smoothstep(0.62, 0.72, race.film))
	draw_set_transform(Vector2(-24.0 * (1.0 - overlay), 0.0))
	var background := Look.plate(Color(Look.GREEN, overlay), Color(Look.WHITE, overlay), 0)
	draw_style_box(background, Rect2(corner, Vector2(wide + 44.0, high)))
	Lettering.write(self, tr(f.name), corner + Vector2(22.0, 44.0), name_size, Color(Look.WHITE, overlay), 0.0, Look.bold())
	for i in lines.size():
		Lettering.write(self, lines[i], corner + Vector2(22.0, 74.0 + 27.0 * i), 19, Color(Look.WHITE, overlay))
	draw_set_transform(Vector2.ZERO)
	var skip := tr("%s: skip") % Settings.controls.hint("accelerate", player.seat)
	_write(Vector2(size.x - 24.0, size.y - 24.0), skip, 16, 1.0)


## A reminder of the gantry lights, small under the progress line: three reds one after the other, then all green.
func _lights() -> void:
	var gone := race.state == Race.RACING
	var overlay := 1.0 - smoothstep(START_FADE * 0.6, START_FADE, race.stopwatch)
	var c := Vector2(size.x / 2.0, 102.0)
	var background := Look.plate(Color(Look.BLACK, 0.85 * overlay), Look.BLACK, 0)
	background.set_border_width_all(0)
	background.set_corner_radius_all(19)
	draw_style_box(background, Rect2(c.x - 62.0, c.y - 19.0, 124.0, 38.0))
	for i in 3:
		var lit := gone or race.lights() > i
		var tint := Color(0.2, 0.21, 0.22) if not lit else Color("22c55e") if gone else Color("e5202a")
		if lit:
			draw_circle(c + Vector2((i - 1) * 38.0, 0), 16.5, Color(tint, 0.28 * overlay))
		draw_circle(c + Vector2((i - 1) * 38.0, 0), 12.5, Color(tint, overlay))
	if gone:
		Lettering.write_outlined(self, tr("Go!"), Vector2(size.x / 2.0, c.y + 50.0), 26, Color(1, 1, 1, overlay), Color(0, 0, 0, 0.7 * overlay), 6, 0.5, Look.bold())


func _write(p: Vector2, t: String, font_size: int, alignment := 0.0, font: Font = Lettering.FONT) -> void:
	Lettering.write_outlined(self, t, p, font_size, Color.WHITE, Color(0, 0, 0, 0.75), 7, alignment, font)


## In the middle of the picture, whatever its width. y: of the first line; returns that of the last one.
func _center_on(y: float, t: String, font_size: int) -> float:
	var laid := lay_out(t, font_size)
	var between: float = 1.1 * laid[0]
	for i: int in laid[1].size():
		_write(Vector2(size.x / 2.0, y + between * i), laid[1][i], laid[0], 0.5, Look.bold())
	return y + between * (laid[1].size() - 1)


## A text of this size at most, for the width of the picture: [its size, its lines].
func lay_out(t: String, font_size: int) -> Array:
	var widest := size.x - 2.0 * MARGIN
	var fits := Lettering.fitting(t, font_size, roundi(font_size * TIGHTEST), widest, Look.bold())
	return [fits, Lettering.folded(t, fits, widest, Look.bold())]
