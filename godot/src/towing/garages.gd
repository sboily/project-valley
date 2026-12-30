class_name Garages
extends Node3D
## The garages along the route (repair_shop.gd), about one per town: where the breakdown lorry takes the cars. Their
## places are in garages.json, with the heights of the ground that their yards cover: tests/garages.gd measures them.

const TABLE := "res://src/towing/garages.json"
const COLOURS: Array[Color] = [Color(0.62, 0.55, 0.42), Color(0.66, 0.64, 0.59), Color(0.55, 0.43, 0.29), Color(0.60, 0.50, 0.44)]  ## of the walls, in turn
const CROWN := 1.6  ## no tree this close: its branches would go through the walls (m)

static var _read: Array = []

var shops: Array[RepairShop] = []
var _world: World
var _lamps_on := -1.0


## The garages, from Grenoble to Briançon: name of the town, km, side of the road (1 on the left), gap between the road
## and the front (m), place of the front, direction it faces (rad), and what repair_shop.gd needs.
static func table() -> Array:
	if _read.is_empty():
		_read = JSON.parse_string(FileAccess.get_file_as_string(TABLE))
	return _read


static func frame(garage: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, garage.facing), Vector3(garage.place[0], garage.place[1], garage.place[2]))


## What must be cleared in each tile: its name -> its clearings. origin: of the tiles of the route.
static func clearings(origin: Array) -> Dictionary[String, Array]:
	var found: Dictionary[String, Array] = {}
	for garage: Dictionary in table():
		var place := frame(garage)
		var bounds := RepairShop.bounds(garage.reach.max())
		for shift: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:  # it may stand on several tiles
			var cell := Scenery.cell_at(place * Vector3(shift.x * 8.0, 0.0, -2.0 + shift.y * 10.0))
			var tile := "%d_%d" % [cell.x + int(origin[0]), cell.y + int(origin[1])]
			if not found.has(tile):
				found[tile] = []
				var corner := Vector3(cell.x, 0.0, -cell.y) * Scenery.TILE
				found[tile].append(Clearing.new(place.translated(-corner), bounds))
	return found


func install(world: World) -> void:
	_world = world
	for k in table().size():
		var garage: Dictionary = table()[k]
		var shop := RepairShop.new(COLOURS[k % COLOURS.size()], garage.yard, garage.reach, garage.depth)
		shop.name = "garage_%d" % k
		shop.transform = frame(garage)
		add_child(shop)
		shops.append(shop)
	Packs.mounted.connect(func(_key: String) -> void: review())
	review()


## Those whose scenery is not there are not either.
func review() -> void:
	for k in shops.size():
		shops[k].visible = _world.closures.is_open(shops[k].position)


## Number of the nearest garage, or -1 if the scenery of all of them is missing.
func nearest(p: Vector3) -> int:
	var found := -1
	for k in shops.size():
		if shops[k].visible and (found < 0 or shops[k].position.distance_to(p) < shops[found].position.distance_to(p)):
			found = k
	return found


func _process(_delta: float) -> void:
	if absf(_world.day_cycle.lamps_on - _lamps_on) > 0.004:
		_lamps_on = _world.day_cycle.lamps_on
		RepairShop.light_up(_lamps_on)
