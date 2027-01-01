class_name PhotoScene
extends Node
## A picture on the way to the chalet: the car is parked in front of the view, the family gathers beside it, the self-timer runs, and the
## picture is shown before it goes into the notebook. Then the car is back where its driver had stopped. "Accept" goes faster.

signal taken(photo: Dictionary)

enum {WAITING, DARKENING, POSING, SHOWING, LEAVING}

const FADE := 2.6  ## of the dark, per second
const SETTLING := 0.5  ## the picture stays dark while the car comes to rest (s)
const SHOT := 3.6  ## when the picture is taken (s)
const MERRY := 2.0  ## when the girl begins to move: her arms are up when the picture is taken (s)
const WORDS := Vector2(0.3, 3.5)  ## (s)
const SHOWN := 7.0  ## how long the picture is looked at (s)
const DISTANCE := 8.4  ## of the camera from the middle of the scene (m)
const EYE := 1.5  ## its height (m)
const CAR := Vector2(-1.35, 0.9)  ## middle of the car: to the right of the scene, towards the view (m)
const TURNED := 52.0  ## the car, away from the camera (degrees)
const FAMILY := Vector2(1.95, -0.55)
const CLEAR := 28.0  ## no traffic this close (m)
const PROBE := Vector2(6.0, 20.0)  ## the ground is looked for from this far above to this far below (m)
const VOLUME := 0.6

var stage := WAITING
var time := 0.0  ## since the scene can be seen, then since the picture is shown (s)
var _world: World
var _player: Player
var _stop := {}  ## of photo_stops.gd
var _frame := Transform3D.IDENTITY  ## of the scene, in world position: x to the right of the picture, -z towards the view
var _before := {}  ## where the car was
var _keyboard := true
var _hazard := false
var _family: PhotoFamily
var _flash := SpotLight3D.new()
var _layer := CanvasLayer.new()
var _overlay := Viewfinder.new()
var _card: Polaroid
var _shooting := false
var _shutter: AudioStreamPlayer


func install(world: World) -> void:
	_world = world
	name = "photo_scene"
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_layer.layer = 5  # over the displays, under the menu
	add_child(_layer)
	_overlay.theme = Look.theme()
	_layer.add_child(_overlay)
	_layer.hide()
	_flash.spot_range = 40.0
	_flash.spot_angle = 50.0
	_flash.spot_attenuation = 0.6
	_flash.hide()
	add_child(_flash)
	_shutter = Voice.create("shutter", RoadSounds.BUS)
	add_child(_shutter)
	world.placement.departed.connect(_leave_at_once)
	world.recentred.connect(func(d: Vector3) -> void:
		if _family:
			_family.position -= d)


func _exit_tree() -> void:
	if _shutter:
		_shutter.stop()


# ------------------------------------------------------------------ what the game asks

func busy() -> bool:
	return stage != WAITING


func films(player: Player) -> bool:
	return stage in [POSING, SHOWING, LEAVING] and player == _player


func film(camera: Camera, _point: Vector3) -> void:
	camera.near = 0.1
	camera.fov = _stop.get("fov", PhotoStops.FOV)
	camera.global_transform = _eye()


## Where the camera stands, and how it looks.
func _eye() -> Transform3D:
	var tilt := Basis(Vector3.RIGHT, deg_to_rad(_stop.get("pitch", PhotoStops.PITCH)))
	return Transform3D(_frame.basis * tilt, _frame.origin - _world.offset + _frame.basis.z * DISTANCE + Vector3.UP * EYE)


# ------------------------------------------------------------------ from one step to the next

func begin(player: Player, stop: Dictionary) -> void:
	_player = player
	_stop = stop
	_keyboard = player.car.keyboard
	player.car.keyboard = false
	player.car.retained = true
	_before = {position = player.world_position(), heading = player.car.global_basis.z, half_width = 0.0}
	_hazard = player.car.signals.hazard
	player.camera.caption.hide()
	_overlay.clear()
	stage = DARKENING


func _physics_process(delta: float) -> void:
	if stage == WAITING:
		return
	if _world.two_players() or _world.race.active() or _player.aloft() or _player.camera.drone.flying:
		_leave_at_once()
		return
	_player.hud.visible = false
	match stage:
		DARKENING:
			if _overlay.dark >= 1.0:
				_compose()
		POSING:
			var before := time
			time += delta
			_family.live(delta)
			if before < MERRY and time >= MERRY:
				_family.girl_does(PhotoFamily.WAVE if PhotoStops.LIST.find(_stop) % 2 == 0 else PhotoFamily.CHEER)
		SHOWING:
			time += delta
			if time > SHOWN:
				stage = LEAVING
		LEAVING:
			if _overlay.dark >= 1.0:
				_give_back()


func _process(delta: float) -> void:
	if stage == WAITING and _overlay.dark <= 0.0:
		_layer.hide()
		return
	if _shooting:
		return
	_layer.show()
	var dark := stage in [DARKENING, LEAVING] or stage == POSING and time < 0.0
	_overlay.dark = move_toward(_overlay.dark, 1.0 if dark else 0.0, delta * FADE)
	_overlay.white = move_toward(_overlay.white, 0.0, delta * 2.2)
	_overlay.aims = stage == POSING
	_overlay.left = maxf(SHOT - time, 0.0) if stage == POSING else 0.0
	_overlay.say(tr(_stop.words), FilmFrame.fade(WORDS, time) if stage == POSING else 0.0)
	if _card:
		_card.place(_overlay.size, smoothstep(0.1, 0.7, time) if stage == SHOWING else 1.0, 1.0 - _overlay.dark)
	if stage == POSING and time >= SHOT:
		_take()


## In the dark: everybody takes their place.
func _compose() -> void:
	var direction := deg_to_rad(float(_stop.view))
	var towards := Vector3(sin(direction), 0, -cos(direction))  # north is towards -z
	_frame.basis = Basis.looking_at(towards)
	_frame.origin = Vector3(_stop.spot.x, _before.position.y, _stop.spot.y)
	_frame.origin.y = _ground(_frame.origin - _world.offset, _before.position.y - _world.offset.y) + _world.offset.y
	var car_place := _frame * Vector3(CAR.x, 0, -CAR.y)
	car_place.y = _ground(car_place - _world.offset, _frame.origin.y - _world.offset.y) + _world.offset.y
	var heading := _frame.basis * Vector3.RIGHT.rotated(Vector3.UP, -deg_to_rad(90.0 - TURNED))
	_world.traffic.clear_way(_frame.origin, CLEAR)
	_world.placement.park(_player, {position = car_place - heading * float(_player.car.spec.middle), heading = heading, half_width = 0.0})
	_family = PhotoFamily.new(_world.passers_by.figures(), _world.passers_by.dress_warmly())
	add_child(_family)
	_family.global_transform = Transform3D(_frame.basis, _frame * Vector3(FAMILY.x, 0, -FAMILY.y) - _world.offset)
	_family.stand_on(_ground.bind(NAN))
	_player.car.signals.hazard = _stop.get("hazard", false)
	_flash.global_transform = _eye()
	_flash.light_energy = lerpf(0.6, 5.0, _world.day_cycle.lamps_on)
	time = -SETTLING
	stage = POSING


## Height of what one can stand on there, as the picture sees it; otherwise, if there is nothing.
func _ground(p: Vector3, otherwise: float) -> float:
	var ray := PhysicsRayQueryParameters3D.create(p + Vector3.UP * PROBE.x, p + Vector3.DOWN * PROBE.y, Car.GROUND_LAYER)
	var hit := _world.get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.position.y if not hit.is_empty() else otherwise


## What the screen shows without anything over it becomes the picture.
func _take() -> void:
	_shooting = true
	_layer.hide()
	_flash.show()
	var screen: Image = null
	if DisplayServer.get_name() != "headless":
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		screen = get_viewport().get_texture().get_image()
	_flash.hide()
	_shooting = false
	if stage != POSING or get_tree().paused:  # the menu has opened meanwhile: it will be taken again
		return
	_shutter.volume_linear = VOLUME
	_shutter.play()
	_overlay.white = 1.0
	var journey := _world.voyage.album_for(_stop.name)
	if journey == null:
		stage = LEAVING
		return
	var photo := journey.add_photo(_stop.name, PhotoAlbum.file(screen, _stop.name), _world.day_cycle.hour, _player.car.spec.key)
	_world.voyage.save()
	var picture := ImageTexture.create_from_image(PhotoAlbum.trimmed(screen)) if screen else null
	_card = Polaroid.new(photo, picture, Polaroid.LARGE)
	_overlay.add_child(_card)
	time = 0.0
	stage = SHOWING
	taken.emit(photo)


## The player does not want to wait.
func go_on() -> void:
	if stage == POSING and time > 0.0:
		time = maxf(time, SHOT)
	elif stage == SHOWING and time > 0.7:
		stage = LEAVING


func _give_back() -> void:
	var before := _before
	_clear()
	_world.placement.park(_player, before)


## The player has gone elsewhere, or does something else.
func _leave_at_once() -> void:
	if stage != WAITING:
		_clear()
		_overlay.dark = 0.0


func _clear() -> void:
	stage = WAITING
	_overlay.clear()
	if _family:
		_family.queue_free()
		_family = null
	if _card:
		_card.queue_free()
		_card = null
	_player.camera.caption.show()
	_player.car.signals.hazard = _hazard
	_player.car.retained = false
	_player.car.keyboard = _keyboard
	_player.hud.visible = not _world.menu.is_open


func _unhandled_input(e: InputEvent) -> void:
	if stage in [POSING, SHOWING] and not e.is_echo() and e.is_action_pressed("ui_accept"):
		go_on()
		get_viewport().set_input_as_handled()
