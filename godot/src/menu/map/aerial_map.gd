class_name AerialMap
extends Control
## The picture of the map: aerial photos from IGN, with the roads, the villages, the filling stations, the garages and the cars on
## top. The page around it (road_map.gd) says what to show.

const BLUE := Color("1b4f9c")
const FAR_SIDE := 8000.0  ## side of a distant photo (m)
const TILE := Scenery.TILE
const TILE_PHOTO := Rect2(28.444, 28.444, 455.111, 455.111)  ## useful part (512 m out of 576) of the photos of the tiles
const PHOTO_TINT := Color(0.86, 0.86, 0.82)
const ZOOM_LIMITS := Vector2(0.011, 3.0)  ## pixels per metre
const MANY_PHOTOS := 160  ## beyond this number, those that left the screen are forgotten
const SIMPLER := 12  ## the route seen from far away keeps one point out of this many
## Zoom from which things appear (pixels per metre).
const TILE_PHOTOS_FROM := 0.22
const ROADS_FROM := 0.055
const SMALL_ROADS_FROM := 0.16
const PRIVATE_ROADS_FROM := 0.5
const HAMLETS_FROM := 0.09
const CHALET_FROM := 0.25
const PLACE_SIZES: Array[int] = [16, 14, 12]  ## of the names, from the most to the least important
const LANDMARKS: Array[String] = ["Le Bourg-d'Oisans", "La Grave", "Le Monêtier-les-Bains", "Vizille", "Col du Lautaret", "Briançon"]

## Public streets, with enough room to set down a car before the next junction.
const BRIANCON := preload("res://src/world/briancon/directions.gd").PLACES

var center := Vector2.ZERO  ## point of the world at the centre of the screen: east, south (m)
var zoom := 0.02  ## pixels per metre
var choice: StartChoice
var hovered := {}  ## the road under the mouse, see RoadNetwork.nearest()
var crosshair := false  ## the map is driven by keyboard or gamepad
var shows_cars := false

var _world: World
var _far_photos := {}  ## Vector2 -> photo
var _tile_photos := {}  ## Vector2i -> photo, or null while it is being read
var _roads: Array[PackedVector2Array] = []
var _frames: Array[Rect2] = []
var _simple_routes: Array[PackedVector2Array] = []  ## the route and the side roads, for a small scale
var _goal := Vector2.INF  ## animated glide towards a village
var _goal_zoom := 0.0
var _plate := StyleBoxFlat.new()  ## town entrance sign


func _init(world: World) -> void:
	_world = world
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_plate.bg_color = Look.WHITE
	_plate.border_color = Look.RED
	_plate.set_border_width_all(2)
	_plate.set_corner_radius_all(4)
	_read_far_photos()
	_read_roads()


func _read_far_photos() -> void:
	const FOLDER := "res://assets/textures/far/"
	var origin: Array = _world.route.lambert93_origin
	for file in ResourceLoader.list_directory(FOLDER):
		if file.ends_with(".jpg"):
			var corner := file.get_basename().split("_")
			_far_photos[Vector2(float(corner[0]) - float(origin[0]), float(origin[1]) - float(corner[1]) - FAR_SIDE)] = load(FOLDER + file)


func _read_roads() -> void:
	var network := _world.network
	for road in network.types.size():
		var line := PackedVector2Array()
		for i in range(network.starts[road], network.starts[road + 1]):
			line.append(Vector2(network.points[i].x, network.points[i].z))
		_roads.append(line)
		var frame := Rect2(line[0], Vector2.ZERO)
		for p in line:
			frame = frame.expand(p)
		_frames.append(frame.grow(10.0))
	for stretch in _world.stretches:
		_simple_routes.append(_line(stretch.first, stretch.last, SIMPLER))


## The centre line of the route or of a side road between two of its points, one out of "every".
func _line(first: int, last: int, every := 1) -> PackedVector2Array:
	var line := PackedVector2Array()
	for i in range(first, last + 1, every):
		line.append(Vector2(_world.points[i].x, _world.points[i].z))
	return line


# ---------------------------------------------------------------------- movement

func to_world(q: Vector2) -> Vector2:
	return (q - size / 2.0) / zoom + center


func to_screen(p: Vector2) -> Vector2:
	return (p - center) * zoom + size / 2.0


func zoom_by(factor: float, around: Vector2) -> void:
	var before := to_world(around)
	zoom = clampf(zoom * factor, ZOOM_LIMITS.x, ZOOM_LIMITS.y)
	move_by(before - to_world(around))


## In metres.
func move_by(d: Vector2) -> void:
	_goal = Vector2.INF
	var limits := _frames[0].grow(6000.0)
	center = (center + d).clamp(limits.position, limits.end)
	queue_redraw()


func jump_to(p: Vector2, new_zoom: float) -> void:
	_goal = Vector2.INF
	center = p
	zoom = new_zoom
	queue_redraw()


## margin: width of the panel that hides the left of the map (pixels).
func show_whole_route(margin: float) -> void:
	var frame := _frames[0].grow_individual(4000.0, 1500.0, 4000.0, 1500.0)  # room for the names at both ends
	zoom = minf((size.x - margin) / frame.size.x, (size.y - 60.0) / frame.size.y)
	center = frame.get_center() - Vector2(margin / 2.0 / zoom, -20.0 / zoom)


func glide_to(p: Vector2, new_zoom: float) -> void:
	_goal = p
	_goal_zoom = new_zoom


## The nearest road under a point of the screen, or {} if there is none within this many pixels.
func road_below(q: Vector2, pixels: float) -> Dictionary:
	var p := to_world(q)
	if zoom >= 0.06:
		return _world.network.nearest(Vector3(p.x, 0, p.y), minf(pixels / zoom, 600.0))
	var index := _world.nearest_point(Vector3(p.x, 0, p.y), true)  # from very far away, only the main route can be picked
	if Vector2(_world.points[index].x, _world.points[index].z).distance_to(p) * zoom > pixels:
		return {}
	var place := _world.placement.on_route(index)
	place.road = 0
	return place


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if _goal.is_finite():
		var k := 1.0 - exp(-7.0 * delta)
		zoom = lerpf(zoom, _goal_zoom, k)
		center = center.lerp(_goal, k)
		if center.distance_to(_goal) * zoom < 0.5 and absf(zoom - _goal_zoom) < 0.002:
			_goal = Vector2.INF
		queue_redraw()
	for c: Vector2i in _tile_photos:
		if _tile_photos[c] == null and ResourceLoader.load_threaded_get_status(_photo_path(c)) == ResourceLoader.THREAD_LOAD_LOADED:
			_tile_photos[c] = ResourceLoader.load_threaded_get(_photo_path(c))
			queue_redraw()


# ----------------------------------------------------------------- drawing

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("20262b"))
	var view := Rect2(to_world(Vector2.ZERO), size / zoom)
	_draw_photos(view)
	if zoom > ROADS_FROM:
		_draw_roads(view)
	_draw_route()
	if not crosshair and not hovered.is_empty():
		var q := to_screen(Vector2(hovered.position.x, hovered.position.z))
		draw_circle(q, 7.0, Color(0, 0, 0, 0.6), true, -1.0, true)
		draw_circle(q, 5.0, Look.WHITE, true, -1.0, true)
	_draw_stations()
	_draw_garages()
	_draw_photo_stops()
	_draw_chalet()
	_draw_places()
	_draw_markers()


func _draw_photos(view: Rect2) -> void:
	for corner: Vector2 in _far_photos:
		if Rect2(corner, Vector2.ONE * FAR_SIDE).intersects(view):
			draw_texture_rect(_far_photos[corner], Rect2(to_screen(corner), Vector2.ONE * (FAR_SIDE * zoom + 0.6)), false, PHOTO_TINT)
	if zoom > TILE_PHOTOS_FROM:
		_draw_tile_photos(view)


func _photo_path(c: Vector2i) -> String:
	return _world.scenery.installed[c].photo()


## Close up, the sharper photos of the game's tiles, read on demand.
func _draw_tile_photos(view: Rect2) -> void:
	var a := Vector2i(floori(view.position.x / TILE), floori(-view.end.y / TILE))
	var b := Vector2i(floori(view.end.x / TILE), floori(-view.position.y / TILE))
	for i in range(a.x, b.x + 1):
		for j in range(a.y, b.y + 1):
			var c := Vector2i(i, j)
			if not _world.scenery.installed.has(c):
				continue
			if not _tile_photos.has(c):
				_tile_photos[c] = null
				ResourceLoader.load_threaded_request(_photo_path(c), "Texture2D")
			elif _tile_photos[c]:
				draw_texture_rect_region(_tile_photos[c], Rect2(to_screen(Vector2(i * TILE, -(j + 1) * TILE)), Vector2.ONE * (TILE * zoom + 0.6)), TILE_PHOTO, PHOTO_TINT)
	if _tile_photos.size() > MANY_PHOTOS:
		var kept := Rect2i(a - Vector2i.ONE, b - a + Vector2i(3, 3))
		for c: Vector2i in _tile_photos.keys():
			if _tile_photos[c] and not kept.has_point(c):
				_tile_photos.erase(c)


func _world_to_screen() -> Transform2D:
	return Transform2D(0.0, Vector2.ONE * zoom, 0.0, size / 2.0 - center * zoom)


## The other roads, smaller ones only from closer: first all the edges, then all the surfaces.
func _draw_roads(view: Rect2) -> void:
	var network := _world.network
	var visibles: Array[int] = []
	for road in _roads.size():
		if network.on_route(road):
			continue
		var important := network.importance(road) <= 4
		if _frames[road].intersects(view) and (important or zoom > SMALL_ROADS_FROM) and (not network.is_private(road) or zoom > PRIVATE_ROADS_FROM):
			visibles.append(road)
	for edges: bool in [true, false]:
		for road in visibles:
			var width := maxf(network.half_widths[road] * 2.0 * zoom, 2.4 if network.importance(road) <= 4 else 1.6)
			var tint := Color("b9b6ab") if network.is_private(road) else Color("f4f1e6")
			draw_polyline(_world_to_screen() * _roads[road], Color(0.1, 0.1, 0.1, 0.7) if edges else tint, width + (2.0 if edges else 0.0), true)


## The route itself, in yellow, and in grey where its scenery is missing.
func _draw_route() -> void:
	var from_afar := zoom < 0.05
	var t := _world_to_screen()
	var width := maxf(_world.network.half_widths[0] * 2.0 * zoom, 4.0)
	var lines: Array[PackedVector2Array] = []
	if from_afar:
		lines = _simple_routes
	else:
		lines.assign(range(_roads.size()).filter(_world.network.on_route).map(func(road: int) -> PackedVector2Array: return _roads[road]))
	for line in lines:
		draw_polyline(t * line, Color(0.08, 0.08, 0.08, 0.85), width + 3.0, true)
	for line in lines:
		draw_polyline(t * line, Look.YELLOW, width, true)
	for closed in _world.closures.closed_stretches:
		var part := _line(closed.x, closed.y, SIMPLER if from_afar else 1)
		if part.size() > 1:
			draw_polyline(t * part, Color("8b9096"), width, true)
	var guide := _world.players[0].directions
	if shows_cars and guide.line.size() > 1:
		var line := t * guide.line
		draw_polyline(line, RoadPlan.EDGE, 8, true)
		draw_polyline(line, RoadPlan.GUIDE, 5, true)
		draw_circle(line[-1], 8, RoadPlan.EDGE)
		draw_circle(line[-1], 6, RoadPlan.GUIDE)


## Filling stations: the blue square with a pump of the French highway code.
func _draw_stations() -> void:
	for station: Dictionary in _world.route.get("stations", []):
		var q := to_screen(Vector2(station.pumps[0][0], station.pumps[0][2])) + Vector2(0, 0 if zoom > 0.3 else 20)
		if _draw_square(q):
			Pictograms.fuel(self, q, 16.0, Look.WHITE)


## The garages where the breakdown lorry takes the cars.
func _draw_garages() -> void:
	for garage: Dictionary in Garages.table():
		var q := to_screen(Vector2(garage.place[0], garage.place[2])) + Vector2(0, 0 if zoom > 0.3 else -20)
		if _draw_square(q):
			Pictograms.spanner(self, q, 17.0, Look.WHITE)


## Where a picture can still be taken on the way to the chalet.
func _draw_photo_stops() -> void:
	for stop in PhotoStops.LIST:
		if _world.voyage.album_for(stop.name) == null:
			continue
		var q := to_screen(stop.spot) + Vector2(0, 0 if zoom > 0.3 else -20)
		if _draw_square(q):
			Pictograms.camera(self, q, 16.0, Look.WHITE)


## Where the journey ends.
func _draw_chalet() -> void:
	var place := ChaletSite.frame().origin
	var q := to_screen(Vector2(place.x, place.z)) + Vector2(0, 0 if zoom > 0.3 else -20)
	if _draw_square(q):
		Pictograms.chalet(self, q, 17.0, Look.WHITE)


## The ground of these signs; false if it is out of the picture.
func _draw_square(q: Vector2) -> bool:
	if not Rect2(Vector2.ZERO, size).grow(30.0).has_point(q):
		return false
	draw_rect(Rect2(q - Vector2(13, 13), Vector2(26, 26)), Look.WHITE)
	draw_rect(Rect2(q - Vector2(11.5, 11.5), Vector2(23, 23)), BLUE)
	return true


## Place names as town entrance signs, from the most to the least important, without overlaps.
func _draw_places() -> void:
	var taken: Array[Rect2] = []
	var guide := _world.players[0].directions
	if shows_cars and guide.line.size() > 1:
		var destination := guide.line[-1]
		_label_at(Vector3(destination.x, 0, destination.y), guide.title, 15, taken)
	for rank in PLACE_SIZES.size():
		for place: Dictionary in _world.route.places:
			if _rank(place) == rank and (rank < 2 or zoom >= HAMLETS_FROM):
				_draw_place(place, PLACE_SIZES[rank], taken)
	if zoom >= CHALET_FROM:
		_label_at(ChaletSite.frame().origin, ChaletSite.NAME, 13, taken)
	if _world.route.has("briancon") and zoom >= 0.18:
		for title: String in BRIANCON:
			_label_at(BRIANCON[title], title, 13, taken)


static func _rank(place: Dictionary) -> int:
	if place.type in ["city", "town", "col"] or place.name in LANDMARKS:
		return 0
	return 1 if place.type == "village" else 2


func _draw_place(place: Dictionary, font_size: int, taken: Array[Rect2]) -> void:
	_label_at(_world.points[mini(int(place.point), _world.points.size() - 1)], place.name, font_size, taken)


func _label_at(p: Vector3, title: String, font_size: int, taken: Array[Rect2]) -> void:
	var q := to_screen(Vector2(p.x, p.z))
	if not Rect2(Vector2.ZERO, size).grow(60.0).has_point(q):
		return
	var font := Look.bold()
	var extent := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var box := Rect2(q + Vector2(-extent.x / 2.0 - 8.0, -46.0 - extent.y / 2.0), Vector2(extent.x + 16.0, extent.y + 6.0))
	if taken.any(func(other: Rect2) -> bool: return other.intersects(box.grow(3.0))):
		return
	taken.append(box)
	draw_line(Vector2(q.x, box.end.y), q, Color(0.1, 0.1, 0.1, 0.8), 2.0)
	draw_style_box(_plate, box)
	draw_string(font, box.position + Vector2(8.0, 3.0 + font.get_ascent(font_size)), title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Look.BLACK)


## The players' cars, the chosen start and the crosshair.
func _draw_markers() -> void:
	if shows_cars:
		for player in _world.players:
			var p := player.world_position()
			_draw_arrow(to_screen(Vector2(p.x, p.z)), player.car.global_basis.z, Hud.TINTS[player.seat] if _world.two_players() else Look.RED, 13.0)
	if choice:
		var q := to_screen(Vector2(choice.position.x, choice.position.z))
		draw_arc(q, 21.0, 0.0, TAU, 48, Color(0, 0, 0, 0.7), 6.0, true)
		draw_arc(q, 21.0, 0.0, TAU, 48, Look.WHITE, 3.0, true)
		_draw_arrow(q, choice.heading(), Look.GREEN, 15.0)
	if crosshair:
		for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			draw_line(size / 2.0 + d * 30.0, size / 2.0 + d * 46.0, Color(0, 0, 0, 0.7), 5.0)
			draw_line(size / 2.0 + d * 31.0, size / 2.0 + d * 45.0, Look.WHITE, 2.0)


func _draw_arrow(p: Vector2, heading: Vector3, tint: Color, length: float) -> void:
	var a := Vector2(heading.x, heading.z).normalized() * length
	var n := a.orthogonal() * 0.72
	var outline := PackedVector2Array([p + a, p - a * 0.75 + n, p - a * 0.35, p - a * 0.75 - n])
	draw_colored_polygon(outline, tint)
	outline.append(outline[0])
	draw_polyline(outline, Look.WHITE, 2.0, true)
