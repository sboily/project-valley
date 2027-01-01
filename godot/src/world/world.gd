class_name World
extends Node3D
## The game itself: Grenoble → Briançon, the players and all that surrounds them.
##
## The world is 63 km wide: to keep the physics accurate, it is recentred on the car about every kilometre. A "world"
## position = Godot position + offset.
##
## With two players (split screen), both cars drive in this same world, recentred between them; the scenery loads around
## each of them. Each part has its own file: the landscape (scenery.gd), putting the cars on the road (placement.gd),
## the distance between two players (leash.gd), traffic, race, seasons, day and night…

signal recentred(movement: Vector3)

const REACH := 1024.0  ## recentred beyond this distance from the origin (m)
const GRID := 512.0  ## by whole steps of this length (m)
const BETWEEN_REVIEWS := 0.2  ## of the tiles, of the closed roads… (s)
const LOST := 60.0  ## this far from the centre line, the whole route is searched for the nearest point (m)

@export var start_km := Placement.GRENOBLE
@export var home := true  ## false: no menu at start-up (tests)

var route: Dictionary
var points: PackedVector3Array  ## centre line of the road, one point every 6 m, in world position: see stretches
var players: Array[Player] = [Player.new()]  ## one, or two in split screen
var offset := Vector3.ZERO
var split_screen: SplitScreen  ## the two halves of the split screen, or nothing
var network := RoadNetwork.new()
var road_path: RoadPath  ## the road as the autopilots see it
var stretches: Array[Stretch] = []  ## the route, then the side roads
var branches := Branches.new(self)
var tunnels: Tunnels
var placement := Placement.new(self)
var leash := Leash.new(self)
var race := Race.new()
var closures := Closures.new()
var snow_gates := SnowGates.new()
var waterfalls := Waterfalls.new()
var ski_lifts := SkiLifts.new()
var ski_runs := SkiRuns.new()
var garages := Garages.new()
var chalet := ChaletSite.new()
var bus_stops := BusStops.new()
var message_boards := MessageBoards.new()
var towing := Towing.new()
var microlight := Microlight.new()
var logbook := Logbook.new()
var voyage := Voyage.new()  ## to the chalet
var traffic := Traffic.new()
var passers_by := PassersBy.new()
var road_sounds := RoadSounds.new()
var radio := Radio.new()  ## one for everybody
var day_cycle := DayCycle.new()
var night_lights := NightLights.new()
var season := Season.new()
var weather := Weather.new()
var _tunnel_lights := TunnelLights.new()
var _footprints := CarFootprints.new()
var _timer := 0.0
var _depths := Vector2.ZERO  ## each player's tunnel, as the shaders know it
var _villages: Array = []  ## the places along the route, without the hamlets

@onready var scenery: Scenery = $Scenery
@onready var car: Car = $Car  ## player 1's
@onready var menu: Menu = $Menu
@onready var camera: Camera = $Camera  ## player 1's
@onready var _sun: DirectionalLight3D = $Sun


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # the scenery keeps loading behind the menu
	_read_route()
	Materials.prepare()
	scenery.install(self)
	_join_branches()
	_tunnel_lights.install(self)
	scenery.add_child(_tunnel_lights)
	_equip(players[0], car, camera, $Hud, _sun, $Sky.environment)
	traffic.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(traffic)
	traffic.install(self)
	_add_sounds(players[0])
	add_child(road_sounds)
	road_sounds.install(self)
	for part: Node in [day_cycle, night_lights, season, weather, race, radio, towing]:
		add_child(part)
		part.install(self)
	scenery.add_child(closures)
	closures.install(self)
	scenery.add_child(snow_gates)
	snow_gates.install(self)
	scenery.add_child(waterfalls)
	waterfalls.install(self)
	scenery.add_child(ski_lifts)
	ski_lifts.install(self)
	scenery.add_child(ski_runs)
	ski_runs.install(self)
	scenery.add_child(garages)
	garages.install(self)
	scenery.add_child(chalet)
	chalet.install(self)
	scenery.add_child(bus_stops)
	bus_stops.install(self)
	if route.has("briancon"):
		var shuttle := preload("res://src/world/briancon/shuttle.gd").new()
		shuttle.name = "BrianconShuttle"
		scenery.add_child(shuttle)
		shuttle.install(self)
	scenery.add_child(message_boards)
	message_boards.install(self)
	add_child(passers_by)
	passers_by.install(self)
	Packs.mounted.connect(_welcome_pack)
	Settings.change.connect(_apply_settings)
	_apply_settings()
	_add_followers(players[0])
	add_child(microlight)
	microlight.install(self)
	add_child(logbook)
	logbook.install(self)
	var last: Array = Settings.last_position
	if home and not last.is_empty():
		placement.set_down({position = last[0], heading = last[1], half_width = last[2]})
	else:
		placement.go_to(placement.departure_km() if home and is_equal_approx(start_km, Placement.GRENOBLE) else start_km)
	add_child(voyage)  # last: being set down above is not leaving the journey
	voyage.install(self)
	var signs := PhotoSigns.new()
	scenery.add_child(signs)
	signs.install(self)


func _read_route() -> void:
	route = JSON.parse_string(FileAccess.get_file_as_string("res://assets/route.json"))
	points = line_of(route)
	var whole := Stretch.new()
	whole.last = points.size() - 1
	stretches.append(whole)
	road_path = RoadPath.new(float(route.step))
	road_path.add(points, "res://assets/driving_lines.bin")
	Rondeau.align(points, road_path)
	network.read("res://assets/road_network.bin")


## The centre line that a file route.json describes.
static func line_of(described: Dictionary) -> PackedVector3Array:
	var line := PackedVector3Array()
	for p: Array in described.points:
		line.append(Vector3(p[0], p[1], p[2]))
	return line


func _join_branches() -> void:
	branches.join()
	_villages.clear()
	tunnels = Tunnels.new(points, route)


## A pack of scenery has just been downloaded.
func _welcome_pack(_key: String) -> void:
	scenery.list_installed()
	_join_branches()
	closures.review()
	review_soon()


func _apply_settings() -> void:
	scenery.apply_settings()
	var shadows: Array = Settings.SHADOWS[Settings.value("shadows")]
	var shadow_range: float = shadows[2]
	RenderingServer.global_shader_parameter_set("shadow_range", shadow_range)
	for j in players:
		j.sun.directional_shadow_max_distance = shadow_range
		j.ambience.ssao_enabled = shadows[4]
		j.car.stability = Settings.value("stability")
		_assist(j)
		if not race.active():  # otherwise, at the end of the race
			var same: bool = Settings.value("car") == Settings.value("car2") and Settings.value("paint") == Settings.value("paint2")
			j.car.change_to(Garage.index_of(Settings.of_player("car", j.seat)), j.seat > 0 and same)
		if j.car.assisted or Damage.harshness() == 0.0:
			j.car.damage.repair()
		j.camera.review()


## Assisted driving, if this player chose it. In a race, their autopilot follows the same line as the opponents.
func _assist(j: Player) -> void:
	if not Settings.of_player("assisted", j.seat):
		j.car.assisted = null
		return
	if j.car.assisted == null:
		j.car.assisted = Driver.new(self, j.car)
	var driver := j.car.assisted
	driver.line = RoadPath.CLOSED if race.active() and not race.with_traffic else RoadPath.OUTBOUND
	driver.share = 0.44
	driver.top_speed = 22.0
	if race.active():  # enough to keep up with the opponents, without ever driving like an expert
		driver.share = clampf(Opponents.LEVELS[race.level].grip * 1.15, 0.44, 0.62)
		driver.top_speed = clampf(Opponents.LEVELS[race.level].top_speed * 1.1, 28.0, 40.0)


# ------------------------------------------------------------------ players

func two_players() -> bool:
	return players.size() > 1


## Every car driving freely: the players' first, then the opponents of a race.
func cars() -> Array[Car]:
	var found: Array[Car] = []
	for j in players:
		found.append(j.car)
	found.append_array(race.cars())
	return found


func _equip(j: Player, its_car: Car, its_camera: Camera, hud: Hud, sun: DirectionalLight3D, ambience: Environment) -> void:
	j.name = "Player%d" % (j.seat + 1)
	j.car = its_car
	j.camera = its_camera
	j.hud = hud
	j.sun = sun
	j.ambience = ambience
	its_car.process_mode = Node.PROCESS_MODE_PAUSABLE
	its_car.player = j
	its_camera.player = j
	hud.install(self, j)
	add_child(j)
	j.install(self)


func _add_sounds(j: Player) -> void:
	j.sounds = CarSounds.new()
	add_child(j.sounds)
	j.sounds.install(self, j)


## What goes with a car and its driver: fuel, help, and the figures of the trip.
func _add_followers(j: Player) -> void:
	j.fuel = Fuel.new()
	add_child(j.fuel)
	j.fuel.install(self, j)
	j.sounds.connect_to(j.fuel)
	j.assistance = Assistance.new(self, j)
	j.hud.add_child(j.assistance)
	j.hud.add_child(DamageDisplay.new(j))
	j.recorder = TripRecorder.new()
	add_child(j.recorder)
	j.recorder.install(self, j)
	j.hud.add_child(BusNotice.new(self, j))
	j.closed_road = ClosedRoadNotice.new(self, j)
	j.hud.add_child(j.closed_road)
	if j.seat == 0:
		j.hud.add_child(VoyageNotice.new(self))
		j.photo_stop = PhotoPrompt.new(self, j)
		j.hud.add_child(j.photo_stop)


## Switches to split screen, or back. Player 1's car does not move; player 2's lines up behind it.
func play_together(yes: bool) -> void:
	if yes == two_players():
		return
	if yes:
		_welcome_second_player()
	else:
		_dismiss_second_player()
	leash.forget()
	traffic.count_cars()
	Settings.change.emit()
	day_cycle.update_state(true)
	review_soon()


func _welcome_second_player() -> void:
	camera.drone.land()
	microlight.come_back()
	var j := Player.new()
	j.seat = 1
	var its_car: Car = preload("res://src/car/car.tscn").instantiate()
	its_car.name = "Car2"
	its_car.seat = 1
	its_car.season = season
	its_car.weather = weather
	var its_camera := Camera.new()
	its_camera.name = "Camera2"
	its_camera.far = camera.far
	its_camera.seat = 1
	var hud: Hud = preload("res://src/player/hud.tscn").instantiate()
	hud.name = "Hud2"
	hud.visible = players[0].hud.visible
	var sun: DirectionalLight3D = _sun.duplicate()
	sun.name = "Sun2"
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	sun.layers = Camera.VIEW_LAYERS[1]
	_sun.layers = Camera.VIEW_LAYERS[0]
	for part: Node in [sun, its_car, its_camera]:
		add_child(part)
	camera.make_current()
	add_child(hud)
	players.append(j)
	_equip(j, its_car, its_camera, hud, sun, players[0].ambience.duplicate())
	_add_sounds(j)
	season.assist(j)
	_add_followers(j)
	Settings.share_out(true)
	split_screen = SplitScreen.new()
	add_child(split_screen)
	split_screen.install(self)
	placement.line_up(j)


func _dismiss_second_player() -> void:
	logbook.turn_page(players[-1].recorder)
	var j: Player = players.pop_back()
	split_screen.take_down()
	split_screen = null
	season.forget(j)
	_sun.layers = 1
	for part: Node in [j.sounds, j.fuel, j.recorder, j.car, j.camera, j.sun, j.hud, j]:
		part.process_mode = Node.PROCESS_MODE_DISABLED  # they only disappear at the end of the frame
		part.queue_free()
	Settings.share_out(false)


# ------------------------------------------------------------------ places

## The road that has this point of the centre line.
func stretch_at(i: int) -> Stretch:
	for stretch in stretches:
		if stretch.holds(i):
			return stretch
	return stretches[0]


## Those of the route first, then those of the side roads.
func villages() -> Array:
	if _villages.is_empty():
		_villages = route.places.filter(func(l: Dictionary) -> bool: return l.type != "hamlet")
	return _villages


## Index of the point of the centre line nearest to a place, to within three points. flat: whatever the altitude, for a
## place picked on a map.
func nearest_point(p: Vector3, flat := false) -> int:
	var shortest := INF
	var nearest := 0
	for i in range(0, points.size(), 4):
		var gap := points[i] - p
		if flat:
			gap.y = 0.0
		if gap.length_squared() < shortest:
			shortest = gap.length_squared()
			nearest = i
	return nearest


## What shows this player a scene now, with a camera of its own (films, film): the breakdown lorry, the arrival at the chalet, a picture on the
## way, or nothing.
func scene_of(player: Player) -> Node:
	for part: Node in [towing, chalet.arrival, voyage.photos]:
		if part.films(player):
			return part
	return null


## Nearest village or hamlet (less than 2.5 km), or an empty string; at the chalet, its name.
func place_name_at(p: Vector3) -> String:
	if ChaletSite.is_near(p):
		return ChaletSite.NAME
	var better := 2500.0
	var place_name := ""
	for l: Dictionary in route.places:
		var d := points[mini(int(l.point), points.size() - 1)].distance_to(p) + (300.0 if l.type == "hamlet" else 0.0)
		if d < better:
			better = d
			place_name = l.name
	return place_name


## Where player 1's car is.
func world_position() -> Vector3:
	return players[0].world_position()


## Where the world is being looked at from: one camera, or two.
func looks() -> PackedVector3Array:
	var found := PackedVector3Array()
	for j in players:
		found.append(j.camera.global_position + offset)
	return found


# ------------------------------------------------------------------ every frame

func _process(_delta: float) -> void:
	_footprints.update(players)


func _physics_process(delta: float) -> void:
	var middle := players[0].focus()
	if two_players():
		middle = (middle + players[1].focus()) * 0.5
	if maxf(absf(middle.x), absf(middle.z)) > REACH:
		recenter_on(middle + offset)
	leash.watch(delta)
	_timer -= delta
	var review := _timer <= 0.0
	if review:
		_timer = BETWEEN_REVIEWS
		_tunnel_lights.follow(players.map(func(j: Player) -> Vector3: return j.focus() + offset))
		scenery.review()
	for j in players:
		j.follow_axis()
		if review:
			if j.gap > LOST:
				j.find_axis()
			placement.watch(j, BETWEEN_REVIEWS)
		if j.car.freeze and not towing.holds(j.car) and not j.aloft() and ground_ready(j):
			j.car.freeze = false
		j.adapt_light(delta)
	var depths := Vector2(players[0].tunnel, players[-1].tunnel)
	if depths != _depths:
		_depths = depths
		RenderingServer.global_shader_parameter_set("tunnel_background", depths)


## Looks at the scenery again from the next frame on.
func review_soon() -> void:
	_timer = 0.0


## Brings the origin of Godot under a "world" position.
func recenter_on(p: Vector3) -> void:
	var movement := Vector3(snappedf(p.x - offset.x, GRID), 0, snappedf(p.z - offset.z, GRID))
	if movement == Vector3.ZERO:
		return
	offset += movement
	scenery.position = -offset
	for j in players:
		j.car.global_position -= movement
		j.car.reset_physics_interpolation()
	recentred.emit(movement)


# ------------------------------------------------------------------ loading

## A car is still waiting for its ground.
func still() -> bool:
	return players.any(func(j: Player) -> bool: return j.car.freeze and not j.aloft())


func ground_ready(j: Player) -> bool:
	return scenery.ground_ready(j.world_position())


## Share of the nearby scenery already loaded (0 to 1). With two players, the cars are side by side whenever it is used.
func progress() -> float:
	return scenery.progress(world_position())


## Nothing left to load (used by the tests).
func at_rest() -> bool:
	return scenery.at_rest() and not still()
