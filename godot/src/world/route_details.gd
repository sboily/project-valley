extends RefCounted
## Corrections for the Grenoble–Briançon scenery packs already installed. Stationing is
## always on the main route, including where the next stretch starts at a mountain pass.
const CROSSINGS := [
	30153, 30228, 30282, 31104, 33198, 33369, 33414, 33495, 33576, 33699, 33720, 33732, 33840, 35241,
	44643, 53799, 60582, 60612, 60648, 60726, 60939, 77025, 77112, 77175, 77235, 77265, 77310,
	77337, 77418, 77457, 77490, 77541, 77571, 77658, 80955, 81153, 88056, 88140,
	100944, 101007, 101094, 101205, 101280, 101313, 101358, 101379, 101430, 101490, 101520, 101637,
	101829, 102216, 106098, 106335, 106428, 106485, 106809, 107115, 107184, 107229, 107289, 107556,
	107880, 108132, 108252, 108513, 109215, 109290, 109473, 109551, 109755, 110076, 111894, 112743,
	112893, 113127, 113166, 113283, 113547, 114108, 114390, 114465, 114498, 114615, 115326, 115443,
	115563, 115590, 115641, 115743, 115788, 115827, 115881,
]
## Kerbs on a second carriageway, turning pockets and islands. Other crossings use the
## width of the asphalt at their actual station, including on the narrower village roads.
const KERBS := {
	30153: [-10.2, -5.2, -2.8, 2.55], 30228: [-9.7, -4.4, -3.3, 2.9],
	31104: [-5.4, -1.0, 1.0, 5.4], 35241: [-5.0, -1.2, 1.2, 5.55],
	44643: [-6.0, 6.0], 60939: [-4.2, 4.5],
	77490: [-3.45, 5.5], 77658: [-7.0, 3.6], 102216: [-8.2, 2.35], 106428: [-4.7, 3.95],
	110076: [-10.7, -5.7, -3.2, 2.8], 111894: [-9.2, -5.1, -3.0, 2.7],
	112743: [-5.6, 3.95], 113547: [-5.35, 5.35],
}

const Markings := preload("res://src/world/route_markings.gd")
var _markings := {}
var _axis: PackedVector3Array
var _widths: PackedFloat32Array
var _signs := preload("res://src/world/route_signs.gd").new()
var _kerbs := {}
var _crossings := {}
var _portals := {}


func prepare(world: World) -> void:
	_signs.prepare(world)
	_markings = Markings.plan(world)
	_axis = world.points
	_widths = PackedFloat32Array(world.route.width)
	var step: float = world.route.step
	var corners := {}
	for m: int in CROSSINGS + [RoadCrossings.CHAMBON]:
		var station := m / step
		var i := floori(station)
		if i + 2 > world.stretches[0].last:
			continue
		var p := world.points[i].lerp(world.points[i + 1], station - i)
		if m != RoadCrossings.CHAMBON:
			var width := lerpf(world.route.width[i], world.route.width[i + 1], station - i) * 0.5
			_kerbs[m] = KERBS.get(m, [-width, width])
		for cell: Vector2i in TileDresser.cells_near(p, 14):
			var name: String = world.scenery.names.get(cell, "")
			if name.is_empty():
				continue
			var corner := Vector3(cell.x * Scenery.TILE, 0, -cell.y * Scenery.TILE)
			if m == RoadCrossings.CHAMBON:
				_portals[name] = StreetBlocks.road_frame(world.points, i, corner)
			else:
				corners[name] = corner
	for name: String in corners:
		_crossings[name] = PedestrianCrossings.plan(world.points, step, corners[name], _kerbs)


func build(tile: Node3D, name: String) -> void:
	_signs.build(tile, name)
	if _markings.has(name):
		Markings.new().draw(tile, _markings[name], _axis, _widths)
	if _portals.has(name):
		RoadCrossings.new().chambon(tile, _portals[name])
	if _crossings.has(name):
		PedestrianCrossings.new().draw(tile, _crossings[name], null, _kerbs)
