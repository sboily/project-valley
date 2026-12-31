class_name Towing
extends Node3D
## The breakdown lorry. It takes a car to the nearest garage (garages.gd), where it starts again as good as new: the player
## watches two short scenes, on the road (tow_loading.gd) then at the garage (garage_exit.gd), and the picture is dark
## between them. A car that only lacks fuel stays where it is: someone brings a jerrycan (fuel_delivery.gd). "Accept" cuts
## the scenes short.
##
## Only for someone who plays alone, outside a race: elsewhere nobody can be taken away from the others.

signal repaired(player: Player)  ## the car leaves the garage
signal paid(player: Player, amount: float)  ## what it costs (€)

enum {IDLE, CALLED, LOADING, TRAVELLING, LEAVING, REFUELLING}

const FADE := 3.2  ## of the dark, per second
const ON_ITS_WHEELS := 0.7  ## the car leans less than this (cosine)
const FUEL := 0.25  ## share of the tank that the garage makes sure of
const HUM_VOLUME := 0.5
const LORRY_VOLUME := 0.7
const POUR_VOLUME := 0.9

var stage := IDLE
var _world: World
var _player: Player
var _scene: TowingScene  ## the one being played, or nothing
var _shop: RepairShop
var _town := ""
var _bill := 0.0  ## of the last repair (€)
var _heading := Vector3.FORWARD  ## the way the player was going
var _keyboard := true  ## whether the car obeyed the player before
var _veil := ColorRect.new()
var _dark := 0.0
var _hum: AudioStreamPlayer  ## winch, deck, gate
var _thud: AudioStreamPlayer
var _lorry: AudioStreamPlayer
var _pour: AudioStreamPlayer


func install(world: World) -> void:
	_world = world
	process_mode = Node.PROCESS_MODE_PAUSABLE
	var layer := CanvasLayer.new()
	layer.layer = 5  # over the displays, under the menu
	add_child(layer)
	_veil.color = Look.NIGHT
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.hide()
	layer.add_child(_veil)
	_hum = _add_sound("pump")
	_thud = _add_sound("clunk")
	_lorry = _add_sound("truck_800_off")
	_pour = _add_sound("pour")
	world.recentred.connect(func(shift: Vector3) -> void:
		if _scene:
			_scene.moved(shift))


func _add_sound(sound: String) -> AudioStreamPlayer:
	var player := Voice.create(sound, RoadSounds.BUS)
	add_child(player)
	return player


## Everything stops before quitting, otherwise Godot reports sounds still playing.
func _exit_tree() -> void:
	for player: AudioStreamPlayer in [_hum, _thud, _lorry, _pour]:
		if player:
			player.stop()


# ------------------------------------------------------------------ what the game asks

## Someone is waiting for the lorry, or being towed: nothing else can be asked meanwhile.
func busy() -> bool:
	return stage != IDLE


## This car is moved by hand: neither gravity nor its driver has a say.
func holds(car: Car) -> bool:
	return stage in [LOADING, LEAVING, REFUELLING] and car == _player.car


## The camera shows a scene.
func films(player: Player) -> bool:
	return _scene != null and player == _player


func film(camera: Camera, point: Vector3) -> void:
	_scene.film(camera, point)


## Nobody is left behind, and a garage can be reached; a car that only lacks fuel does not need one.
func possible() -> bool:
	if _world.two_players() or _world.race.active() or _world.players[0].aloft():
		return false
	return _only_lacks_fuel(_world.players[0]) or _world.garages.nearest(_world.world_position()) >= 0


static func _only_lacks_fuel(player: Player) -> bool:
	return player.assistance.reason() == Assistance.OUT_OF_FUEL and player.car.global_basis.y.y > ON_ITS_WHEELS


func call_lorry(player: Player) -> void:
	if busy() or not possible():
		return
	_player = player
	_keyboard = player.car.keyboard
	stage = CALLED
	player.camera.drone.land()


# ------------------------------------------------------------------ from one scene to the next

func _physics_process(delta: float) -> void:
	if stage == IDLE:
		return
	_player.hud.visible = false
	match stage:
		CALLED:
			_player.car.retained = true
			if _dark >= 1.0:
				_load()
		LOADING:
			if _scene.advance(delta):
				_travel()
		TRAVELLING:
			if not _world.menu.loading.active and not _player.car.freeze:
				_leave_garage()
		LEAVING:
			if _scene.advance(delta):
				_hand_over()
		REFUELLING:
			if _scene.advance(delta):
				_drive_on()


func _process(delta: float) -> void:
	var dark := stage in [CALLED, TRAVELLING] or _scene != null and _scene.ends_within(1.0 / FADE)
	_dark = move_toward(_dark, 1.0 if dark else 0.0, delta * FADE)
	_veil.visible = _dark > 0.0
	_veil.modulate.a = _dark
	var quiet := 1.0 - _dark
	Voice.hold(_hum, HUM_VOLUME * quiet if _scene and _scene.humming > 0.0 else 0.0, _scene.humming if _scene else 1.0)
	Voice.hold(_lorry, LORRY_VOLUME * quiet if _scene and _scene.revving > 0.0 else 0.0, _scene.revving if _scene else 1.0)
	Voice.hold(_pour, POUR_VOLUME * quiet if _scene and _scene.pouring > 0.0 else 0.0, _scene.pouring if _scene else 1.0)
	if _scene and _scene.thud:
		_scene.thud = false
		_thud.play()


## The lorry is there, if the road is.
func _load() -> void:
	var car := _player.car
	var place := _player.way_back.find()
	if place.is_empty():
		place = _world.placement.on_route(_player.index)
	if _only_lacks_fuel(_player):
		_refuel(place)
		return
	_heading = place.heading
	var n := _world.garages.nearest(place.position)
	_shop = _world.garages.shops[n]
	_town = Garages.table()[n].town
	car.keyboard = false
	car.retained = false
	if not _world.scenery.ground_ready(place.position):
		_travel()
		return
	stage = LOADING
	_scene = TowLoading.new(_world, _player, place, self)
	_player.camera.caption.announce(tr("%s: straight to the garage") % _skip_key())


func _travel() -> void:
	_drop_scene()
	stage = TRAVELLING
	_dark = 1.0
	_world.menu.skip(func() -> void:
		_world.placement.set_around(_shop.position, _set_inside)
		_world.menu.loading.say(tr("On the way to the garage of %s") % _town))


## On the floor of the garage, looking at the road.
func _set_inside() -> void:
	var spot := _shop.transform * Vector3(RepairShop.gate_x(), 0.0, -RepairShop.DEPTH / 2.0)
	_world.placement.park(_player, {position = spot, heading = _shop.transform.basis.z, half_width = 0.0})


func _leave_garage() -> void:
	stage = LEAVING
	_player.car.freeze = true
	_player.car.hold_still()
	_world.traffic.clear_way(_shop.position, 160.0)
	_scene = GarageExit.new(_world, _player, _shop, _heading)
	_player.fuel.top_up(FUEL)
	_bill = 0.0 if _player.car.damage.is_new() else _player.car.damage.bill()
	_player.car.damage.repair()
	repaired.emit(_player)
	paid.emit(_player, _bill)


func _hand_over() -> void:
	var speed := (_scene as GarageExit).speed
	_give_back()
	_player.car.launch_at(speed)
	_player.way_back.reset()
	_player.find_axis()
	var news := tr("Garage of %s: the car is as good as new") % _town
	if _bill > 0.0:
		news += " " + tr("(repairs: €%s)") % L10n.number(roundf(_bill / 5.0) * 5.0, 0)
	_player.camera.caption.announce(news)


## The player drives again.
func _give_back() -> void:
	var car := _player.car
	_drop_scene()
	stage = IDLE
	car.retained = false
	car.freeze = false
	car.keyboard = _keyboard
	car.reset_physics_interpolation()
	_player.hud.visible = not _world.menu.is_open


# ------------------------------------------------------------------ out of fuel

func _refuel(place: Dictionary) -> void:
	stage = REFUELLING
	_player.car.keyboard = false
	_player.car.retained = false
	_scene = FuelDelivery.new(_world, _player, place, self)
	_player.camera.caption.announce(tr("%s: drive on straight away") % _skip_key())


func _drive_on() -> void:
	_give_back()
	_player.camera.reposition()
	_player.fuel.pour_jerrycan()
	var price: float = Damage.BILL.towing + _player.fuel.jerrycan_price()
	paid.emit(_player, price)
	_player.camera.caption.announce(tr("%d litres of %s, and off you go (breakdown service: €%s)") % [
		int(Fuel.BACKUP), tr(_player.fuel.fuel_type()), L10n.number(roundf(price), 0)])


func _drop_scene() -> void:
	if _scene:
		_scene.clear()
	_scene = null


# ------------------------------------------------------------------ cutting it short

func _skip_key() -> String:
	var devices := Settings.devices
	if not devices.gamepad_active or devices.gamepads().is_empty():
		return ControlNames.key(KEY_ENTER)
	return SteeringWheel.NAMES[0] if devices.wheel_active else ControlNames.gamepad("b0", devices.gamepads()[0])


func _unhandled_input(e: InputEvent) -> void:
	if e.is_echo() or not e.is_action_pressed("ui_accept"):
		return
	if stage == LOADING:
		_travel()
	elif stage == LEAVING:
		_scene.skip()
	elif stage == REFUELLING:
		_dark = 1.0
		_drive_on()
	else:
		return
	get_viewport().set_input_as_handled()
