class_name Pictograms
## Small signs shared by the gauges, the screens, the map and the picture. Each is drawn around a point, "size" being
## its height (px).

## Frame around an empty window, body, base.
const PUMP: Array[Rect2] = [
	Rect2(1.0, 0.0, 9.0, 1.6), Rect2(1.0, 0.0, 1.8, 8.0), Rect2(8.2, 0.0, 1.8, 8.0), Rect2(1.0, 6.6, 9.0, 9.6), Rect2(0.0, 16.0, 11.0, 2.0),
]
const HOSE: Array[Vector2] = [Vector2(10, 9), Vector2(12, 9), Vector2(12, 14), Vector2(14.6, 14), Vector2(14.6, 5), Vector2(12, 2)]
const ARROW: Array[Vector2] = [
	Vector2(-0.60, 0.0), Vector2(0.02, -0.52), Vector2(0.02, -0.22), Vector2(0.56, -0.22), Vector2(0.56, 0.22),
	Vector2(0.02, 0.22), Vector2(0.02, 0.52),
]

const ROOF: Array[Vector2] = [Vector2(0.0, -0.46), Vector2(0.58, 0.0), Vector2(0.50, 0.10), Vector2(0.0, -0.28), Vector2(-0.50, 0.10), Vector2(-0.58, 0.0)]

## An engine seen from the side: its block, then what sticks out at the front, on top and at the back.
const ENGINE: Array[Vector2] = [
	Vector2(-0.30, -0.18), Vector2(-0.08, -0.18), Vector2(-0.08, -0.28), Vector2(-0.22, -0.28), Vector2(-0.22, -0.38), Vector2(0.20, -0.38), Vector2(0.20, -0.28),
	Vector2(0.06, -0.28), Vector2(0.06, -0.18), Vector2(0.24, -0.18), Vector2(0.34, -0.06), Vector2(0.42, -0.06), Vector2(0.42, -0.14), Vector2(0.54, -0.14),
	Vector2(0.54, 0.30), Vector2(0.42, 0.30), Vector2(0.42, 0.20), Vector2(0.34, 0.20), Vector2(0.22, 0.34), Vector2(-0.14, 0.34), Vector2(-0.26, 0.20),
	Vector2(-0.38, 0.20), Vector2(-0.38, 0.06), Vector2(-0.46, 0.06), Vector2(-0.46, 0.20), Vector2(-0.56, 0.20), Vector2(-0.56, -0.18), Vector2(-0.46, -0.18),
	Vector2(-0.46, -0.04), Vector2(-0.38, -0.04), Vector2(-0.38, -0.18),
]


## Fuel pump of the French highway code.
static func fuel(on: CanvasItem, center: Vector2, size: float, color: Color) -> void:
	var unit := size / 18.0
	var corner := center - Vector2(8.0, 9.0) * unit
	for part in PUMP:
		on.draw_rect(Rect2(corner + part.position * unit, part.size * unit), color)
	on.draw_polyline(_placed(HOSE, corner, Vector2(unit, unit)), color, 1.5 * unit, true)


## Solid arrow, to the left (1) or the right (-1).
static func arrow(on: CanvasItem, center: Vector2, size: float, side: int, color: Color) -> void:
	var outline := _placed(ARROW, center, Vector2(side, 1.0) * size)
	on.draw_colored_polygon(outline, color)
	outline.append(outline[0])
	on.draw_polyline(outline, color, maxf(size * 0.05, 1.0), true)


## Handbrake: an exclamation mark in a circle.
static func handbrake(on: CanvasItem, center: Vector2, size: float, color: Color) -> void:
	on.draw_arc(center, size * 0.42, 0.0, TAU, 32, color, size * 0.09, true)
	on.draw_line(center + Vector2(0, -size * 0.24), center + Vector2(0, size * 0.07), color, size * 0.10, true)
	on.draw_circle(center + Vector2(0, size * 0.22), size * 0.06, color, true, -1.0, true)


## Headlight with its rays: level on full beam, pointing down when dipped.
static func headlight(on: CanvasItem, center: Vector2, size: float, full_beam: bool, color: Color) -> void:
	var lens := PackedVector2Array()
	for k in 13:
		var angle := -PI * 0.5 + PI * k / 12.0
		lens.append(center + Vector2(size * 0.06, 0) + Vector2(cos(angle) * size * 0.40, sin(angle) * size * 0.34))
	lens.append(lens[0])
	on.draw_polyline(lens, color, size * 0.08, true)
	for k in 4:
		var y := (k - 1.5) * size * 0.19
		on.draw_line(center + Vector2(-size * 0.06, y), center + Vector2(-size * 0.50, y + (0.0 if full_beam else size * 0.13)), color, size * 0.08, true)


## The engine, which needs a garage.
static func engine(on: CanvasItem, center: Vector2, size: float, color: Color) -> void:
	var outline := _placed(ENGINE, center, Vector2(size, size))
	outline.append(outline[0])
	on.draw_polyline(outline, color, size * 0.085, true)


## A spanner, for a garage: its handle and its two open jaws.
static func spanner(on: CanvasItem, center: Vector2, size: float, color: Color) -> void:
	var along := Vector2(1, -1).normalized() * size * 0.5
	on.draw_line(center - along * 0.62, center + along * 0.62, color, size * 0.17, true)
	for side: float in [-1.0, 1.0]:
		var angle := (along * side).angle()
		on.draw_arc(center + along * side * 0.80, size * 0.165, angle + 0.75, angle + TAU - 0.75, 20, color, size * 0.14, true)


## A chalet: a wide roof on low walls.
static func chalet(on: CanvasItem, center: Vector2, size: float, color: Color) -> void:
	on.draw_colored_polygon(_placed(ROOF, center, Vector2(size, size)), color)
	for wall: Rect2 in [Rect2(-0.34, -0.02, 0.26, 0.44), Rect2(0.08, -0.02, 0.26, 0.44), Rect2(-0.09, -0.02, 0.18, 0.13)]:
		on.draw_rect(Rect2(center + wall.position * size, wall.size * size), color)


## A camera: its body, its viewfinder, and the lens that shows what is behind.
static func camera(on: CanvasItem, center: Vector2, size: float, color: Color) -> void:
	on.draw_rect(Rect2(center + Vector2(-0.56, -0.26) * size, Vector2(1.12, 0.68) * size), color)
	var viewfinder := _placed([Vector2(-0.26, -0.24), Vector2(-0.16, -0.44), Vector2(0.16, -0.44), Vector2(0.26, -0.24)], center, Vector2(size, size))
	on.draw_colored_polygon(viewfinder, color)
	var dark := Color(0.02, 0.03, 0.04) if color.get_luminance() > 0.5 else Color.WHITE
	on.draw_arc(center + Vector2(0, 0.07) * size, size * 0.19, 0.0, TAU, 32, dark, size * 0.10, true)


## Switched off: a circle open at the top, with a stroke in the opening.
static func power(on: CanvasItem, center: Vector2, size: float, color: Color) -> void:
	var stroke := size * 0.13
	on.draw_arc(center + Vector2(0, size * 0.05), size * 0.40, -PI * 0.5 + 0.62, PI * 1.5 - 0.62, 40, color, stroke, true)
	on.draw_line(center + Vector2(0, -size * 0.48), center + Vector2(0, -size * 0.02), color, stroke, true)


## Two notes of music tied together.
static func notes(on: CanvasItem, center: Vector2, size: float, color: Color) -> void:
	var beam: Array[Vector2] = [Vector2(-0.24, -0.38), Vector2(0.38, -0.50), Vector2(0.38, -0.32), Vector2(-0.24, -0.20)]
	on.draw_colored_polygon(_placed(beam, center, Vector2(size, size)), color)
	for foot: Vector2 in [Vector2(-0.34, 0.36), Vector2(0.28, 0.24)]:
		var stem := center + (foot + Vector2(0.135, 0.0)) * size
		on.draw_line(stem, Vector2(stem.x, center.y - size * (0.36 if foot.x < 0.0 else 0.46)), color, size * 0.07, true)
		on.draw_circle(center + foot * size, size * 0.155, color, true, -1.0, true)


static func _placed(shape: Array[Vector2], center: Vector2, scale: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array()
	for point in shape:
		points.append(center + point * scale)
	return points
