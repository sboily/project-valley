class_name Branches
extends RefCounted
## The side roads that leave the route, each in a pack of its own, which nobody has to download: the climbs of the Col du
## Galibier and of the Col du Granon.
##
## The workshop writes for each of them the same files as for the route, in a folder of its own. Its points, its places and
## its streets are added after those of the route; its tiles are shown instead of those of the route of the same name.

signal joined(stretch: Stretch)

const FOLDER := "res://assets/branches/%s/"
const ALL: Dictionary[String, Dictionary] = {
	"galibier": {ends = ["Col du Lautaret", "Col du Galibier"], winter_gate = 40.0, goes_on = true},
	# its gate stands after the last houses, where one can turn round; it ends at the car park of the pass
	"granon": {ends = ["Chantemerle", "Col du Granon"], winter_gate = 5730.0, goes_on = false},
}

var _world: World


func _init(world: World) -> void:
	_world = world


static func folder(key: String) -> String:
	return FOLDER % key


## The files of this side road are there, and so are those of the route around it.
static func installed(key: String) -> bool:
	return Packs.in_use(key) and FileAccess.file_exists(folder(key) + "route.json")


func find(key: String) -> Stretch:
	for stretch in _world.stretches:
		if stretch.key == key:
			return stretch
	return null


## Adds those that have just been installed to what is known of the roads. Their tiles: see Scenery.lay_over().
func join() -> Array[Stretch]:
	var found: Array[Stretch] = []
	for key in ALL:
		if installed(key) and find(key) == null:
			found.append(_join(key))
	for stretch in found:
		joined.emit(stretch)
	return found


func _join(key: String) -> Stretch:
	var described: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder(key) + "route.json"))
	var stretch := Stretch.new()
	stretch.key = key
	stretch.ends.assign(ALL[key].ends)
	stretch.winter_gate = ALL[key].winter_gate
	stretch.goes_on = ALL[key].goes_on
	stretch.first = _world.points.size()
	stretch.last = stretch.first + described.points.size() - 1
	var line := World.line_of(described)
	stretch.junction = _world.nearest_point(line[0])
	_world.points.append_array(line)
	_world.stretches.append(stretch)
	_world.road_path.add(line, folder(key) + "driving_lines.bin")
	_world.network.read(folder(key) + "road_network.bin")
	_add_to_route(described, stretch.first)
	_world.scenery.lay_over(described, folder(key))
	return stretch


## first: number of its first point; its kilometres go on after those of the route.
func _add_to_route(described: Dictionary, first: int) -> void:
	var route := _world.route
	var before := first * float(route.step) / 1000.0
	for each_point: String in ["width", "speed"]:
		route[each_point].append_array(described[each_point])
	for between: String in ["tunnels", "unique"]:
		for part: Array in described[between]:
			route[between].append([part[0] + before, part[1] + before] + part.slice(2))
	for road: Array in described.roads:
		route.roads.append([road[0] + before, road[1], road[2]])
	var known: Array = route.places.map(func(place: Dictionary) -> String: return place.name)
	for place: Dictionary in described.places:
		if not place.name in known:
			route.places.append(place.merged({km = place.km + before, point = place.point + first}, true))
