class_name StartChoice
extends RefCounted
## The place picked on the map: where the car would be set down and which way it would face, and how to describe it.

const COMPASS: Array[String] = ["the south", "the south-east", "the east", "the north-east", "the north", "the north-west", "the west", "the south-west"]

var position: Vector3
var half_width: float
var km: float  ## of the route, at its nearest point
var reversed := false  ## facing the other way than the one first proposed
var _road: int  ## number of the road; 0 is the route
var _proposed: Vector3  ## heading
var _world: World


## spot: see RoadNetwork.nearest().
func _init(world: World, spot: Dictionary) -> void:
	_world = world
	position = spot.position
	half_width = spot.half_width
	_proposed = spot.heading
	_road = spot.road
	km = world.nearest_point(position) * float(world.route.step) / 1000.0


func heading() -> Vector3:
	return -_proposed if reversed else _proposed


## As Placement.set_down() wants it.
func place() -> Dictionary:
	return {position = position, heading = heading(), half_width = half_width}


func is_open() -> bool:
	return _world.closures.is_open(position)


func one_way() -> bool:
	if _road > 0:
		return _world.network.one_way(_road)
	return _world.route.get("unique", []).any(func(stretch: Array) -> bool: return km >= stretch[0] and km <= stretch[1])


## The road, then the nearest village.
func title() -> String:
	var road := _world.network.names[_road]
	if _road == 0:
		for r: Array in _world.route.roads:
			if r[0] <= km + 0.02:
				road = " · ".join([r[1], r[2]].filter(func(x: String) -> bool: return x != ""))
	return " – ".join([road if road != "" else tr("Unnamed road"), _world.place_name_at(position)].filter(func(x: String) -> bool: return x != ""))


func detail() -> String:
	var altitude := tr("altitude %d m") % roundi(position.y)
	return tr("km %.1f of the route, ") % km + altitude if _road == 0 else altitude


## Which way the car would face.
func direction() -> String:
	if one_way():
		return tr("One way")
	if _road == 0:
		return tr("Towards ") + ("Le Monêtier" if _faces_finish() else "Grenoble")
	var d := heading()
	return tr("Towards ") + tr(COMPASS[posmod(roundi(atan2(d.x, d.z) / (PI / 4.0)), 8)])


func _faces_finish() -> bool:
	var i := clampi(roundi(km * 1000.0 / float(_world.route.step)), 1, _world.points.size() - 3)
	return (_world.points[i + 1] - _world.points[i]).dot(heading()) >= 0.0
