class_name PhotoStops
extends RefCounted
## Where the family may stop on the way to the chalet for a picture in front of the car. Nobody has to. See photo_scene.gd.

## name: as it is written under the picture; km: of the route, where one turns off the road or stops; spot: the middle of the scene (world x, z),
## clear of the parked cars; view: what lies behind it, as a bearing (degrees); reach: one may stop this far from the middle (m); sight: what
## there is to be seen; words: what is said before the picture. Then, if they are not the usual ones: fov and pitch of the camera (degrees), and
## hazard: the car has its warning lights on, as it stands on the road. sign, aside: where its sign is, see photo_signs.gd.
const LIST: Array[Dictionary] = [
	{name = "Vizille", km = 18.2, spot = Vector2(-19438.0, -2253.0), view = 150.0, reach = 48.0, sight = "the last of the plain",
		words = "One picture before the mountains. Everybody over here!"},
	{name = "Le Bourg-d'Oisans", km = 49.99, spot = Vector2(2089.5, -1651.0), view = 350.0, reach = 34.0, fov = 46.0, pitch = 9.0, sight = "the cliffs of the Oisans",
		words = "Cliffs wherever you look. Come closer together!"},
	{name = "Lac du Chambon", km = 63.07, spot = Vector2(9972.3, -325.7), view = 80.0, reach = 45.0, hazard = true, sight = "the lake, from the dam",
		words = "Warning lights on, backs to the lake, and quickly!"},
	{name = "La Grave", km = 76.97, spot = Vector2(22898.0, -738.0), view = 183.0, reach = 38.0, fov = 50.0, pitch = 11.0, sight = "La Meije and its glaciers",
		words = "Is La Meije in the picture? All of it? Then smile!"},
	{name = "Col du Lautaret", km = 88.1, spot = Vector2(31068.0, -83.0), view = 240.0, reach = 60.0, sign = 90.0, sight = "the glaciers, from the pass",
		words = "2,058 metres! Quick, it is windy up here."},
	{name = "Le Monêtier-les-Bains", km = 101.6, spot = Vector2(39850.0, 6145.0), view = 220.0, reach = 38.0, sight = "our valley",
		words = "Nearly there. One more, and nobody makes a face!"},
	{name = ChaletSite.NAME, km = ChaletSite.KM, spot = Vector2(44626.6, 9644.9), view = 195.0, reach = 22.0, sight = "all of us, in front of the chalet",
		words = "We made it! One last picture, in front of our chalet."},
]
const FOV := 44.0
const PITCH := 6.0


## That picture ends the journey: it is taken once the family has arrived.
static func is_the_chalet(i: int) -> bool:
	return i == LIST.size() - 1


## For someone who drives towards Briançon.
static func is_on_the_right(world: World, i: int) -> bool:
	var point := roundi(LIST[i].km * 1000.0 / float(world.route.step))
	var forward := world.road_path.forward(point)
	var way := Vector2(world.points[point].x, world.points[point].z).direction_to(LIST[i].spot)
	return Vector2(forward.x, forward.z).cross(way) > 0.0


## The one where a car at this world position may stop, or -1.
static func at(p: Vector3) -> int:
	for i in LIST.size():
		if Vector2(p.x, p.z).distance_to(LIST[i].spot) < LIST[i].reach:
			return i
	return -1
