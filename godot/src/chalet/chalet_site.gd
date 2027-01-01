class_name ChaletSite
extends Node3D
## The chalet where the journey ends, above the stream of La Salle, at the way out of Villeneuve: the house (chalet_house.gd), what
## can be seen inside (chalet_rooms.gd), its court (chalet_grounds.gd) and the lane that leads there (chalet_lane.gd). Nothing like it stands there:
## it comes with the game, not with the scenery. Its place, and the heights of the ground that it covers, are in chalet.json:
## tests/chalet.gd measures them.

const TABLE := "res://src/chalet/chalet.json"
const NAME := "Le chalet"
const LANE := "Chemin du Chalet"
const KM := 107.9  ## of the main road, near the chalet
const NEAR := 45.0  ## this close, one is at the chalet (m)
const KIND := 5  ## importance of the lane, see RoadNetwork
const SEEN := 1800.0  ## from this far (m)
const SMALL := 320.0  ## and what is small (m)
const START := Vector3(2.5, ChaletGrounds.LEVEL, -20.0)  ## in the court, for someone who leaves from here
const CROWN := 1.2  ## around the lane, nothing grows (m)

static var _read: Dictionary = {}

var house := ChaletHouse.new()
var rooms := ChaletRooms.new()
var terrace := ChaletTerrace.new()
var grounds: ChaletGrounds
var track: ChaletLane
var arrival := ChaletArrival.new()
var _road := 0  ## number of the lane in the network
var _world: World
var _lamps_on := -1.0


## place, facing (rad); bends: where the lane passes [x, z]; then what the ground says: way: points of the lane, every metre, in the
## world, verges: the ground beside each, bridge: the first and last ones over the stream, court: see chalet_grounds.gd, spots: what
## stands elsewhere [x, y, z, turn], in the axes of the chalet, depth: of the lowest ground, under the floor (m).
static func table() -> Dictionary:
	if _read.is_empty():
		_read = JSON.parse_string(FileAccess.get_file_as_string(TABLE))
	return _read


## On the floor, in the middle of the front, which looks towards +z: the valley.
static func frame() -> Transform3D:
	var site := table()
	return Transform3D(Basis(Vector3.UP, site.facing), _point(site.place))


## In the court, facing the way out: see RoadNetwork.nearest().
func start() -> Dictionary:
	return {road = _road, position = frame() * START, heading = frame().basis.x, half_width = 0.0, distance = 0.0}


static func is_near(p: Vector3) -> bool:
	return p.distance_to(_point(table().place)) < NEAR


static func _point(p: Array) -> Vector3:
	return Vector3(p[0], p[1], p[2])


## The middle of the lane, from the last house to the court, in the world.
static func lane() -> PackedVector3Array:
	var line := PackedVector3Array()
	for p: Array in table().way:
		line.append(_point(p))
	return line


## What must be cleared in each tile: its name -> its clearings. origin: of the tiles of the route.
static func clearings(origin: Array) -> Dictionary[String, Array]:
	var found: Dictionary[String, Array] = {}
	_clear(found, origin, frame(), ChaletGrounds.bounds())
	var line := lane()
	for k in range(0, line.size() - 1, 4):
		var a := line[k]
		var along := ((line[mini(k + 4, line.size() - 1)] - a) * Vector3(1, 0, 1))
		var half := ChaletLane.HALF_WIDTH + CROWN
		var strip: Array[Rect2] = [Rect2(-half, -0.5, half * 2.0, along.length() + 1.0)]
		_clear(found, origin, Transform3D(Basis(Vector3.UP, atan2(along.x, along.z)), a), strip)
	return found


static func _clear(found: Dictionary[String, Array], origin: Array, place: Transform3D, bounds: Array[Rect2]) -> void:
	var cells := {}
	for area in bounds:
		for corner: Vector2 in [area.position, area.end, Vector2(area.position.x, area.end.y), Vector2(area.end.x, area.position.y)]:
			cells[Scenery.cell_at(place * Vector3(corner.x, 0.0, corner.y))] = true
	for cell: Vector2i in cells:
		var corner := Vector3(cell.x, 0.0, -cell.y) * Scenery.TILE
		found.get_or_add("%d_%d" % [cell.x + int(origin[0]), cell.y + int(origin[1])], []).append(Clearing.new(place.translated(-corner), bounds))


func install(world: World) -> void:
	_world = world
	name = "chalet"
	transform = frame()
	var line := PackedVector3Array()
	for p in lane():
		line.append(transform.affine_inverse() * p)
	grounds = ChaletGrounds.new(table())
	track = ChaletLane.new(line, table())
	house.build(table().depth)
	rooms.build()
	terrace.build()
	for part: Node3D in [grounds, track, house, rooms, terrace]:
		add_child(part)
	add_child(arrival)
	arrival.install(world, self)
	_road = world.network.add_road(lane(), LANE, KIND, ChaletLane.HALF_WIDTH)
	Packs.mounted.connect(func(_key: String) -> void: review())
	review()


## Nothing there as long as its scenery is missing.
func review() -> void:
	visible = _world.closures.is_open(frame().origin)


func _process(_delta: float) -> void:
	terrace.dress(_world.season.winter)
	house.smoke.emitting = visible
	var lamps := _world.day_cycle.lamps_on
	if absf(lamps - _lamps_on) > 0.004:
		_lamps_on = lamps
		rooms.light_up(lamps)
		grounds.lanterns.light_up(lamps)
		track.lanterns.light_up(lamps)
