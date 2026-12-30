extends "res://tests/support/game_test.gd"
## The breakdown lorry: called from the menu, it pulls the car up its deck and drives off; the car comes out of the
## nearest garage, in its lane, and obeys its driver again. From a ravine, on its roof and out of fuel as well.
## GAME_TEST=1 TRAFFIC=2 FUEL=1 Godot --headless --audio-driver Dummy --path godot --fixed-fps 60 --script
## res://tests/towing.gd -- [FOLDER for the pictures]

const KM := 97.0
const CALL := "Call the breakdown lorry"

var player: Node
var car: RigidBody3D
var towing: Node3D


func run() -> void:
	folder = picture_folder()
	open_world(KM)
	player = world.players[0]
	car = player.car
	towing = world.towing
	await wait_for_scenery()
	await _be_towed_from_the_road()
	await _be_towed_from_the_fields()
	await _cut_it_short()
	await _nowhere_to_go()
	await _with_others()


func _call_from_menu() -> void:
	world.menu.open("pause")
	await frames(3)
	verify("the menu offers to call the lorry", _offered())
	button_saying(CALL).pressed.emit()
	await frames(2)
	verify("the menu closes and the lorry is on its way", not world.menu.is_open and towing.busy())


func _offered() -> bool:
	return world.menu.page.find_children("*", "Button", true, false).any(func(button: Button) -> bool: return button.text == CALL)


func _lorries() -> int:
	return towing.find_children("*", "TowTruck", true, false).size() + towing.get_children().filter(func(n: Node) -> bool: return n is Node3D).size()


# ------------------------------------------------------------------ both scenes, to the end

func _be_towed_from_the_road() -> void:
	var before: Vector3 = player.world_position()
	await _call_from_menu()
	verify("the lorry comes", await happens_within(2.0, func() -> bool: return towing.stage == towing.LOADING))
	await seconds(0.5)
	await photo("at_the_foot_of_the_deck")
	var lowest := car.global_position.y
	verify("the car is on the road, a little ahead or behind", player.world_position().distance_to(before) < 70.0 and player.gap < 4.0)
	verify("nothing else can be done meanwhile", await _keys_are_ignored())
	await seconds(2.2)
	verify("the car is on the deck (%.2f m higher)" % (car.global_position.y - lowest), car.global_position.y - lowest > 0.5)
	await photo("on_the_deck")
	await seconds(1.3)
	verify("the deck is level again (%.2f)" % car.global_basis.z.y, absf(car.global_basis.z.y - world.placement.on_route(player.index).heading.y) < 0.03)
	verify("the lorry takes it to the garage", await happens_within(4.0, func() -> bool: return towing.stage == towing.TRAVELLING))
	verify("the lorry is gone", await happens_within(1.0, func() -> bool: return _lorries() == 0))
	await _come_out("Le Monêtier-les-Bains", 102.192, 1.0)


func _keys_are_ignored() -> bool:
	var view: int = player.camera.view
	var at := car.global_position
	await gestures.tap_key(KEY_C)
	await gestures.tap_key(KEY_R)
	await gestures.tap_key(KEY_ESCAPE)
	return not world.menu.is_open and player.camera.view == view and car.global_position.distance_to(at) < 3.0 and towing.stage == towing.LOADING


## The end of the second scene: in the right-hand lane, rolling, and under control.
func _come_out(town: String, km: float, way: float) -> void:
	var there := func() -> bool: return towing.stage == towing.LEAVING
	verify("%s: the landscape of the garage loads" % town, await loads_within(PATIENCE, there))
	await seconds(1.4)
	verify("%s: the gate is open" % town, world.garages.shops.any(func(shop: Node3D) -> bool: return shop.open > 0.99))
	await photo("gate_open")
	verify("%s: the car comes out" % town, await happens_within(8.0, func() -> bool: return not towing.busy()))
	await _check_the_end(town, km, way)


func _check_the_end(town: String, km: float, way: float) -> void:
	await steps(2)
	player.find_axis()
	var road: Dictionary = world.placement.on_route(player.index, way)
	var aside: float = (player.world_position() - road.position).dot(road.heading.cross(Vector3.UP).normalized())
	verify("%s: near km %.1f (%.2f)" % [town, km, player.km()], absf(player.km() - km) < 0.05)
	verify("%s: in the right-hand lane (%.1f m)" % [town, aside], aside > 0.4 and aside < 3.0)
	verify("%s: facing the way they were going" % town, car.global_basis.z.dot(road.heading) > 0.95)
	verify("%s: rolling (%.1f m/s), and the player drives" % [town, car.linear_velocity.length()],
			car.linear_velocity.dot(car.global_basis.z) > 4.0 and car.keyboard and not car.freeze and not car.retained)
	verify("%s: the displays are back" % town, player.hud.visible)
	await seconds(1.0)
	verify("%s: the four wheels on the road" % town, car.running_gear.wheels.all(func(wheel: RefCounted) -> bool: return wheel.contact and not wheel.on_terrain))
	await photo("back_on_the_road")
	verify("%s: the gate closes" % town, await happens_within(4.0, func() -> bool:
		return world.garages.shops.all(func(shop: Node3D) -> bool: return shop.open < 0.01)))


# ------------------------------------------------------------------ from elsewhere

## On its roof in a field, without fuel, facing Grenoble.
func _be_towed_from_the_fields() -> void:
	world.placement.go_to(106.0, -1.0)
	await wait_for_scenery()
	await seconds(0.5)
	car.global_transform = car.global_transform.translated_local(Vector3(9.0, 1.5, 0.0)).rotated_local(Vector3.BACK, PI)
	player.fuel.litres = 0.0
	await seconds(0.5)
	towing.call_lorry(player)
	verify("a car on its roof is on its wheels again behind the lorry", await happens_within(3.0, func() -> bool:
		return towing.stage == towing.LOADING and car.global_basis.y.y > 0.9 and player.gap < 4.0))
	await happens_within(9.0, func() -> bool: return towing.stage == towing.TRAVELLING)
	await _come_out("Villeneuve", 108.222, -1.0)
	verify("there is fuel again (%.0f %%)" % (player.fuel.share() * 100.0), player.fuel.share() > 0.24 and car.drivetrain.running)


func _cut_it_short() -> void:
	world.placement.go_to(113.9, 1.0)
	await wait_for_scenery()
	towing.call_lorry(player)
	await happens_within(2.0, func() -> bool: return towing.stage == towing.LOADING)
	await gestures.tap_key(KEY_ENTER)
	verify("Enter cuts the first scene short", towing.stage != towing.LOADING)
	await loads_within(PATIENCE, func() -> bool: return towing.stage == towing.LEAVING)
	await gestures.tap_key(KEY_ENTER)
	verify("and the second one", await happens_within(0.2, func() -> bool: return not towing.busy()))
	await _check_the_end("Briançon", 114.372, 1.0)


# ------------------------------------------------------------------ when it cannot come

func _nowhere_to_go() -> void:
	for shop: Node3D in world.garages.shops:
		shop.visible = false
	world.menu.open("pause")
	await frames(3)
	verify("without the scenery of any garage, no lorry", not _offered())
	world.menu.close()
	world.garages.review()


func _with_others() -> void:
	world.play_together(true)
	await wait_for_scenery()
	world.menu.open("pause")
	await frames(3)
	verify("no lorry with two players", not _offered())
	world.menu.close()
	towing.call_lorry(player)
	verify("even if it is called", not towing.busy())
	world.play_together(false)
	await frames(3)
