class_name PhotoSigns
extends Node3D
## Beside the road, a little before each place where the family may stop for a picture: a blue square with a camera, like the signs of the
## viewpoints. Only on the way to the chalet, and until the picture is taken.

const AHEAD := 45.0  ## of the place (m)
const ASIDE := 1.5  ## from the edge of the road (m)
const SIDE := 0.8  ## of the plate (m)
const MIDDLE := 2.25  ## its height above the road (m)
const DEEP := 0.8  ## the post goes down this far (m)
const TURNED := 0.12  ## towards the driver (rad)
const SEEN := 400.0  ## (m)
const BLUE := Color(0.006, 0.06, 0.32)
const WHITE := Color(0.82, 0.84, 0.84)
const BETWEEN_REVIEWS := 0.5  ## (s)

var _world: World
var _signs: Array[MeshInstance3D] = []
var _wait := 0.0


func install(world: World) -> void:
	_world = world
	name = "photo_signs"
	var mesh := _draw_sign()
	for stop in PhotoStops.LIST:
		var one := MeshInstance3D.new()
		one.mesh = mesh
		one.visibility_range_end = SEEN
		one.visible = false
		one.transform = _place(stop)
		add_child(one)
		_signs.append(one)


## On the right of someone who comes from Grenoble, whom it faces.
func _place(stop: Dictionary) -> Transform3D:
	var i := roundi((stop.km * 1000.0 - float(stop.get("sign", AHEAD))) / float(_world.route.step))
	var forward := _world.road_path.forward(i)
	var half := float(_world.route.width[i]) / 2.0
	var place := _world.points[i] + forward.cross(Vector3.UP).normalized() * (half + float(stop.get("aside", ASIDE)))
	return Transform3D(Basis.looking_at(forward.slide(Vector3.UP), Vector3.UP).rotated(Vector3.UP, TURNED), place)


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = BETWEEN_REVIEWS
	for i in _signs.size():
		_signs[i].visible = not PhotoStops.is_the_chalet(i) and _world.voyage.album_for(PhotoStops.LIST[i].name) != null


## Looks towards +z.
static func _draw_sign() -> ArrayMesh:
	var shapes := PaintedShapes.new()
	shapes.steel()
	shapes.tube(Vector3(0, -DEEP, -0.05), Vector3(0, MIDDLE + SIDE * 0.5, -0.05), 0.035, 0.035, 8)
	shapes.box(Vector3(0, MIDDLE, -0.01), Vector3(SIDE, SIDE, 0.02))
	shapes.use(WHITE, 0.0, 0.4)
	shapes.box(Vector3(0, MIDDLE, 0.002), Vector3(SIDE, SIDE, 0.008))
	shapes.use(BLUE, 0.0, 0.4)
	shapes.box(Vector3(0, MIDDLE, 0.006), Vector3(SIDE - 0.05, SIDE - 0.05, 0.008))
	shapes.use(WHITE, 0.0, 0.4)
	shapes.box(Vector3(0, MIDDLE - 0.03, 0.010), Vector3(0.50, 0.30, 0.008))
	shapes.box(Vector3(0, MIDDLE + 0.15, 0.010), Vector3(0.18, 0.08, 0.008))
	shapes.use(BLUE, 0.0, 0.4).polygon(_disc(0.105, 0.0155))
	shapes.use(WHITE, 0.0, 0.4).polygon(_disc(0.058, 0.0170))
	return shapes.mesh(ChaletRooms.paint())


## The lens of the camera: a circle on the plate.
static func _disc(radius: float, forwards: float) -> PackedVector3Array:
	var outline := PackedVector3Array()
	for k in 24:
		outline.append(Vector3(cos(TAU * k / 24.0) * radius, MIDDLE - 0.03 + sin(TAU * k / 24.0) * radius, forwards))
	return outline
