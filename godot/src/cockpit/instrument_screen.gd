extends Control
## Dashboard screen, projected onto the cluster in front of the steering wheel.

const ORANGE := Color(1.0, 0.56, 0.2)
const WHITE := Color(1.0, 0.95, 0.88)
const RHYTHM := 0.25  ## between two drawings (s)

var _wait := 0.0


## Only seen from outside: from the driver's seat, the detailed cockpit takes its place (cockpit.gd).
func _process(delta: float) -> void:
	_wait -= delta
	var v := owner as Car
	if _wait > 0.0 or v == null or v.spec.get("key") != "concept":
		return
	_wait = RHYTHM
	queue_redraw()
	(get_viewport() as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE


func _draw() -> void:
	var v := owner as Car
	if v == null:
		return
	var j := v.player
	var kmh := v.linear_velocity.length() * 3.6
	draw_rect(Rect2(0, 0, 1024, 256), Color(0.012, 0.012, 0.016))
	_text("%d" % roundi(kmh), Vector2(512, 168), 150, WHITE)
	_text("km/h", Vector2(512, 222), 40, ORANGE)
	# speed gauge on the left, gear and engine speed on the right
	for i in 20:
		draw_rect(Rect2(226 + i * 9, 190 - i * 5.5, 6, 20 + i * 5.5), ORANGE if kmh / 180.0 * 20.0 > i else Color(0.16, 0.1, 0.05))
	var full := j.fuel.share() if j and j.fuel and j.fuel.factor() > 0.0 else 1.0
	draw_rect(Rect2(226, 226, 177, 12), Color(0.16, 0.1, 0.05))
	draw_rect(Rect2(226, 226, 177.0 * full, 12), ORANGE if full > Fuel.RESERVE else Color(1, 0.2, 0.12))
	Pictograms.fuel(self, Vector2(424, 232), 20.0, ORANGE if full > Fuel.RESERVE else Color(1, 0.2, 0.12))
	var revs := clampf(v.drivetrain.rpm / 7000.0, 0.0, 1.0)
	draw_rect(Rect2(640, 128, 170, 26), Color(0.16, 0.1, 0.05))
	draw_rect(Rect2(640, 128, 170 * revs, 26), ORANGE if revs < 0.9 else Color(1, 0.2, 0.12))
	_text("R" if v.drivetrain.gear < 0 else str(v.drivetrain.gear), Vector2(730, 112), 64, WHITE)
	if j and j.fuel:
		_text(L10n.number(j.road_km(), 1) + " km", Vector2(730, 210), 42, WHITE)


func _text(t: String, p: Vector2, font_size: int, c: Color) -> void:
	Lettering.write(self, t, p, font_size, c, 0.5, ThemeDB.fallback_font)
