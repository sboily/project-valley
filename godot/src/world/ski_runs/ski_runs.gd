class_name SkiRuns
extends Node3D
## The ski runs of the valley of Serre Chevalier, in winter: groomed snow (see snow.gdshaderinc), poles along the edges,
## skiers during the day, snow groomers in the evening. The snow guns stay all year round.
##
## The workshop finds the runs (tools/workshop/ski_runs/); a scenery older than 11 has none.

const FILE := "res://assets/ski_runs.json"
const BORDERS := "res://assets/ski_runs.bin"  ## see tools/workshop/ski_runs/build.py
const PICTURE := "res://assets/ski_runs.png"
const NUMBERS := 8  ## per point of a route
const WIDTH := 512  ## of the picture that holds the borders of all the routes
## Hour -> share of the skiers of a fine day who are on the runs.
const DAY: Array[Vector2] = [
	Vector2(8.9, 0.0), Vector2(9.5, 0.35), Vector2(10.5, 0.9), Vector2(12.0, 1.0), Vector2(13.0, 0.75), Vector2(14.0, 1.0),
	Vector2(15.5, 0.9), Vector2(16.5, 0.5), Vector2(17.2, 0.0),
]
const SNOWED_UPON := 0.55  ## share of them that a snowfall sends home

var routes: Array[SkiRoute] = []
var crowd := 0.0  ## share of the skiers of a fine day who are there
var clock := 0.0  ## how long they have been skiing (s)
var snow_guns: SnowGuns
var groomers: SnowGroomers

var _world: World
var _reviewed := 0
var _skiers: Array[ShaderMaterial] = []  ## what they look like from close up, and from afar


func install(world: World) -> void:
	_world = world
	process_mode = Node.PROCESS_MODE_PAUSABLE
	if not FileAccess.file_exists(FILE):
		return
	var content: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	var numbers := FileAccess.get_file_as_bytes(BORDERS).to_float32_array()
	_show_groomed_snow(content.frame)
	for near: bool in [true, false]:
		_skiers.append(Skiers.look(near, _picture(numbers), content.pace))
	for described: Dictionary in content.routes:
		var route := SkiRoute.new()
		route.build(described, numbers, content.pace, _skiers, routes.size())
		routes.append(route)
		add_child(route)
	snow_guns = SnowGuns.new()
	snow_guns.build(content.snow_guns)
	add_child(snow_guns)
	groomers = SnowGroomers.new()
	add_child(groomers)
	groomers.install(world, routes)
	Settings.change.connect(_review_season)
	_review_season()
	_process(0.0)


## Skiers expected at this hour of a fine day: share of the largest crowd.
static func expected(hour: float) -> float:
	for k in DAY.size() - 1:
		if hour >= DAY[k].x and hour < DAY[k + 1].x:
			return lerpf(DAY[k].y, DAY[k + 1].y, inverse_lerp(DAY[k].x, DAY[k + 1].x, hour))
	return 0.0


func _process(delta: float) -> void:
	var weather := _world.weather.now
	crowd = 0.0
	if _world.season.winter and weather.storm < SkiLifts.STORMY:
		crowd = expected(_world.day_cycle.hour) * (1.0 - SNOWED_UPON * weather.rain)
	clock += delta
	for look in _skiers:
		look.set_shader_parameter("clock", clock)
		look.set_shader_parameter("crowd", crowd)
	for route in routes:
		route.skiers.visible = crowd > 0.0
	if crowd > 0.0 and not routes.is_empty():  # one route per picture: the cars never come close to them all of a sudden
		_reviewed = (_reviewed + 1) % routes.size()
		routes[_reviewed].review(PackedVector3Array(_world.players.map(func(player: Player) -> Vector3:
			return player.camera.global_position - _world.scenery.position)))


func _review_season() -> void:
	for route in routes:
		route.poles.visible = _world.season.winter


## frame: corner of the picture in the game, width and height (m).
func _show_groomed_snow(frame: Array) -> void:
	var corner := Vector2(frame[0], frame[1]) - _world.day_cycle.frame().position
	RenderingServer.global_shader_parameter_set("ski_runs", load(PICTURE))
	RenderingServer.global_shader_parameter_set("ski_run_frame", Vector4(corner.x, corner.y, 1.0 / frame[2], 1.0 / frame[3]))


static func _picture(numbers: PackedFloat32Array) -> ImageTexture:
	var texels := numbers.size() / 4
	var whole := numbers.duplicate()
	whole.resize(ceili(float(texels) / WIDTH) * WIDTH * 4)
	return ImageTexture.create_from_image(
		Image.create_from_data(WIDTH, whole.size() / 4 / WIDTH, false, Image.FORMAT_RGBAF, whole.to_byte_array()))
