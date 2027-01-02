extends RefCounted
## Local directions in Briançon. Build the public street graph only when a player asks for a route.
## The junctions are shared 3D points. A bridge does not connect to the road underneath it.

const AREA := Rect2(47440, 11828, 4850, 5810)
const ARRIVAL := 14.0  # metres, with a height check for streets on different levels
const PLACES := {
	"Gare de Briançon": Vector3(49828, 1203.5, 15184),
	"Place de l’Europe": Vector3(49866, 1214.8, 14441),
	"Le Prorel": Vector3(49615, 1205.4, 14543),
	"Pont de Cervières": Vector3(49863, 1208.0, 15540),
	"Sainte-Catherine": Vector3(49780, 1209, 14527),
	"Berwick": Vector3(49766, 1221, 14170),
	"Champ de Mars": Vector3(50558, 1326, 13938),
	"Les Garcins": Vector3(50101, 1229, 15496),
	"Espace Sud": Vector3(49258, 1194, 15961),
	"Chamandrin": Vector3(48745, 1183, 16278),
	"Fontchristiane": Vector3(50878, 1339, 15084),
	# Stop on a public carriageway outside each garden.
	"Parc de la Schappe": Vector3(50178, 1214, 14557),
	"Jardin de Rosenheim": Vector3(49833, 1211.8, 14493),
	"Jardin Jean Rousson": Vector3(49752, 1205.8, 14612),
	"Jardin d’Independencia": Vector3(49748, 1217, 14397),
	"Jardin Chanoine Motte": Vector3(50564, 1326.8, 13924),
	"Square de Termier": Vector3(50214, 1310.9, 13822),
}

var title := ""
var line := PackedVector2Array()
var metres := 0.0
var _graph := AStar3D.new()
var _goal := -1
var _start := -1
var _wait := 0.0


static func covers(p: Vector3) -> bool:
	return AREA.has_point(Vector2(p.x, p.z))


static func is_park(place: String) -> bool:
	return place.begins_with("Jardin ") or place.begins_with("Parc ") or place == "Square de Termier"


static func district(p: Vector3) -> String:
	if not covers(p):
		return ""
	if Rect2(50380, 13970, 370, 340).has_point(Vector2(p.x, p.z)):
		return "Cité Vauban"
	var nearest := 440.0
	var name := "Briançon"
	for place: String in PLACES:
		var distance := p.distance_to(PLACES[place])
		if distance < nearest and (distance < 45 or not is_park(place)):
			nearest = distance
			name = place
	return name


func active() -> bool:
	return _goal >= 0


func clear() -> void:
	_start = -1
	_goal = -1
	metres = 0.0
	title = ""
	line = PackedVector2Array()


func guide(roads: RoadNetwork, here: Vector3, destination: Vector3, label: String) -> bool:
	if not covers(here) or not covers(destination):
		return false
	if _graph.get_point_count() == 0:
		_build(roads)
	var start := _graph.get_closest_point(here)
	var goal := _graph.get_closest_point(destination)
	if start < 0 or goal < 0 or _graph.get_point_position(goal).distance_to(destination) > 8.0:
		return false
	var path := _graph.get_point_path(start, goal)
	if path.size() < 2:
		return false
	title = label
	_goal = goal
	_follow(start, path)
	return true


func advance(delta: float, here: Vector3) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = 0.4
	var destination := _graph.get_point_position(_goal)
	if not covers(here) or (here.distance_to(destination) < ARRIVAL and absf(here.y - destination.y) < 3.5):
		clear()
		return
	var start := _graph.get_closest_point(here)
	if start != _start:
		_follow(start, _graph.get_point_path(start, _goal))


func _follow(start: int, path: PackedVector3Array) -> void:
	_start = start
	metres = 0.0
	line = PackedVector2Array()
	for i in path.size():
		if i > 0:
			metres += path[i].distance_to(path[i - 1])
		line.append(Vector2(path[i].x, path[i].z))


func _build(roads: RoadNetwork) -> void:
	var nodes := {}
	var ends := {}
	var route := AStar3D.new()
	for road in roads.types.size():
		if roads.is_private(road):
			continue
		var previous := -1
		for i in range(roads.starts[road], roads.starts[road + 1]):
			var p := roads.points[i]
			if not covers(p):
				previous = -1
				continue
			var id: int = nodes.get_or_add(p, i)
			if id == i:
				_graph.add_point(id, p)
			if roads.on_route(road):
				route.add_point(id, p)
			elif i == roads.starts[road] or i == roads.starts[road + 1] - 1:
				ends[id] = p
			if previous >= 0 and previous != id:
				_graph.connect_points(previous, id, not roads.one_way(road))
			previous = id
	# The main route is resampled at six-metre intervals and rarely has a vertex at the exact junction.
	for id: int in ends:
		var p: Vector3 = ends[id]
		var j := route.get_closest_point(p)
		if j < 0 or j == id:
			continue
		var near := route.get_point_position(j)
		if absf(near.y - p.y) < 1.0 and near.distance_to(p) < 3.6:
			_graph.connect_points(id, j)
