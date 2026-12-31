extends "res://tests/support/game_test.gd"
## Out of fuel, the breakdown lorry comes as it does after a collision: its driver brings a jerrycan along the car, pours it
## into the tank and waves goodbye. The car drives on from the place where it was.
## GAME_TEST=1 TRAFFIC=2 Godot --headless --audio-driver Dummy --path godot --fixed-fps 60 --script
## res://tests/fuel_delivery.gd -- [FOLDER for the pictures]

const KM := 97.0
const LITRES := 10.0
const NORMAL := 2  ## value of the setting "fuel_use"
const CALL := "Call the breakdown lorry"
const WALKING := 2.7  ## s
const POURING := 4.7

var player: Node
var car: RigidBody3D
var towing: Node3D


func run() -> void:
	folder = picture_folder()
	open_world(KM)
	settings.adjust("fuel_use", NORMAL)
	player = world.players[0]
	car = player.car
	towing = world.towing
	await wait_for_scenery()
	await _run_dry()
	await _get_a_jerrycan()
	await _drive_on()
	await _cut_it_short()
	await _be_moved_to_the_road()
	await _with_two_players()


func _run_dry() -> void:
	car.launch_at(8.0)
	player.fuel.litres = 0.0
	await steps(20)
	verify("out of fuel: the hazard lights flash", car.signals.hazard and not car.drivetrain.running)
	verify("rolling: %s" % [_words()], "coast" in _words()[1] and _words()[0] == "")
	await _stop()
	verify("stopped: %s" % [_words()], "call the breakdown lorry (10 litres)" in _words()[1] and _words()[0] != "")
	verify("the pumps have nothing to add", player.fuel.instruction().is_empty())
	await photo("out_of_fuel")


func _words() -> Array:
	return player.assistance.instruction()


func _stop() -> void:
	car.keyboard = false
	car.gas = 0.0
	car.handbrake = 1.0
	await happens_within(9.0, func() -> bool: return player.assistance.is_stopped())
	await seconds(0.5)
	car.keyboard = true


func _call() -> void:
	await gestures.tap_key(KEY_E)
	verify("the key calls the lorry", await happens_within(2.0, func() -> bool: return towing.stage == towing.REFUELLING))


# ------------------------------------------------------------------ the scene

func _get_a_jerrycan() -> void:
	var before := car.global_transform
	await _call()
	await seconds(0.5)
	var lorry := _one("TowTruck")
	var someone := _one("Rescuer")
	var there: Vector3 = before.affine_inverse() * lorry.global_position
	verify("the car stays where it is", car.global_position.distance_to(before.origin) < 0.1)
	verify("the lorry stands behind it (%.1f m)" % there.z, absf(there.x) < 0.6 and there.z < -7.0 and there.z > -9.5)
	verify("someone comes along the car", _aside(someone) > 1.2 and _aside(someone) < 2.6 and _on_the_ground(someone))
	await photo("coming")
	await seconds(WALKING - 0.9)
	await photo("nearly_there")
	await seconds(1.6)
	verify("the fuel flows (%s)" % _spill(someone), towing._scene.pouring > 0.0 and _spill(someone) < 0.06 and car.fuel_flap()._open.x == 1.0)
	await photo("pouring")
	verify("nothing else can be done meanwhile", await _keys_are_ignored())
	await seconds(1.4)
	await photo("still_pouring")
	verify("they wave", await happens_within(5.0, func() -> bool: return someone._motion == someone.WAVE))
	await seconds(1.3)
	await photo("goodbye")
	verify("it ends", await happens_within(2.0, func() -> bool: return not towing.busy()))
	verify("the lorry and its driver are gone", await happens_within(0.3, func() -> bool: return _one("TowTruck") == null and _one("Rescuer") == null))
	verify("the flap is shut", await happens_within(1.0, func() -> bool: return car.fuel_flap()._open == Vector2.ZERO))
	verify("the car has not moved", car.global_position.distance_to(before.origin) < 0.3)


func _one(type: String) -> Node3D:
	var found := towing.find_children("*", type, true, false)
	return found[0] if not found.is_empty() else null


func _aside(node: Node3D) -> float:
	return absf((car.global_transform.affine_inverse() * node.global_position).x)


func _on_the_ground(node: Node3D) -> bool:
	return absf((car.global_transform.affine_inverse() * node.global_position).y) < 0.25


## From the end of the spout to the inside of the filler neck (m).
func _spill(someone: Node3D) -> float:
	var axis: PackedVector3Array = someone._spout.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var neck: Vector3 = car.global_transform * car.fuel_flap().mouth(towing._scene._side).origin
	return neck.distance_to(someone.global_transform * axis[-1])


func _keys_are_ignored() -> bool:
	await gestures.tap_key(KEY_R)
	await gestures.tap_key(KEY_ESCAPE)
	return not world.menu.is_open and towing.stage == towing.REFUELLING


func _drive_on() -> void:
	verify("%.1f litres" % player.fuel.litres, absf(player.fuel.litres - LITRES) < 0.1)
	verify("the engine starts, the hazard lights stop", await happens_within(2.0, func() -> bool: return car.drivetrain.running and not car.signals.hazard))
	verify("the displays are back and nothing is asked any more", player.hud.visible and _words().is_empty())
	verify("the bill is in the logbook (€%.0f)" % player.recorder.trip.spent, player.recorder.trip.spent > 95.0 and player.recorder.trip.breakdowns == 1.0)
	await photo("bill")
	gestures.hold_key(KEY_UP)
	await seconds(2.5)
	gestures.release_key(KEY_UP)
	verify("the player drives (%.1f m/s)" % car.linear_velocity.length(), car.linear_velocity.length() > 3.0)


# ------------------------------------------------------------------ otherwise

func _cut_it_short() -> void:
	for shop: Node3D in world.garages.shops:
		shop.visible = false
	await _stop()
	player.fuel.litres = 0.0
	await steps(20)
	world.menu.open("pause")
	await frames(3)
	verify("no garage is needed: the menu offers the lorry", _button() != null)
	_button().pressed.emit()
	verify("which brings a jerrycan", await happens_within(2.0, func() -> bool: return towing.stage == towing.REFUELLING))
	world.garages.review()
	await seconds(1.0)
	await gestures.tap_key(KEY_ENTER)
	verify("Enter cuts the scene short", not towing.busy() and absf(player.fuel.litres - LITRES) < 0.1)


func _button() -> Button:
	for button: Button in world.menu.page.find_children("*", "Button", true, false):
		if button.text == CALL:
			return button
	return null


## Across the road: the lorry could not stand behind the car.
func _be_moved_to_the_road() -> void:
	world.placement.go_to(KM + 1.0)
	await wait_for_scenery()
	await seconds(0.5)
	car.global_transform = car.global_transform.translated_local(Vector3(0.0, 0.3, 0.0)).rotated_local(Vector3.UP, 1.3)
	player.fuel.litres = 0.0
	await _stop()
	await _call()
	await steps(3)
	player.find_axis()
	var road: Dictionary = world.placement.on_route(player.index)
	verify("the car is in its lane, along the road", player.gap < 3.5 and car.global_basis.z.dot(road.heading) > 0.98)
	await seconds(1.5)
	await photo("moved_to_the_road")
	await gestures.tap_key(KEY_ENTER)
	await seconds(1.0)
	verify("on its four wheels", car.running_gear.wheels.all(func(wheel: RefCounted) -> bool: return wheel.contact))


func _with_two_players() -> void:
	world.play_together(true)
	await wait_for_scenery()
	var other: Node = world.players[1]
	other.fuel.litres = 0.0
	await seconds(1.0)
	var words: Array = other.assistance.instruction()
	verify("two players: %s" % [words], "jerrycan" in words[1] and other.car.signals.hazard)
	await photo("together")
	verify("they get it on the spot", await happens_within(8.0, func() -> bool: return other.fuel.litres > LITRES - 0.5 and other.car.drivetrain.running))
	verify("and the hazard lights stop", not other.car.signals.hazard and other.assistance.instruction().is_empty())
	world.play_together(false)
