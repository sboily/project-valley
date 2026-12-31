extends "res://tests/support/game_test.gd"
## Collisions damage the car as much as the setting says: nothing at walking pace or when assisted, dents, broken headlights and a
## cracked windscreen, a car that pulls to one side, an engine that weakens and gives up. Then the lorry, or a repair on the
## spot in a race and with two players.
## GAME_TEST=1 TRAFFIC=0 DAMAGE=2 Godot --headless --audio-driver Dummy --path godot --fixed-fps 60 --script
## res://tests/damage.gd -- [FOLDER for the pictures]

enum {NONE, LIGHT, REALISTIC}

const KM := 97.0
const RUN_UP := 3.0  ## between the car and the wall (m)

var player: Node
var car: RigidBody3D
var wall := StaticBody3D.new()
var home: Transform3D


func run() -> void:
	folder = picture_folder()
	open_world(KM)
	player = world.players[0]
	car = player.car
	await wait_for_scenery()
	car.keyboard = false
	await seconds(0.5)
	home = car.global_transform
	_build_wall()
	await _hit_harder_and_harder()
	await _hit_at_the_corner()
	await _obey_the_setting()
	await _forgive_whoever_is_assisted()
	await _keep_the_damage_of_each_car()
	await _drive_with_a_tired_engine()
	await _break_down_alone()
	await _break_down_together()
	await _break_down_in_a_race()


func _build_wall() -> void:
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(4, 5, 1)
	wall.add_child(shape)
	world.add_child(wall)


# ------------------------------------------------------------------ crashes

## Drives into the wall at this speed (km/h). aside: 0, the whole front of the car; otherwise from this far to the left (m).
func _crash(speed: float, aside := 0.0) -> void:
	car.global_transform = home
	car.hold_still()
	var reach: float = car.half_size.y + car.middle + RUN_UP
	wall.global_transform = home.translated_local(Vector3(aside + 2.0 * signf(aside), 1.0, reach))
	car.launch_at(speed / 3.6)
	await seconds(1.0)
	wall.global_position.y = -500.0


func _as_new() -> void:
	car.damage.repair()


func _hit_harder_and_harder() -> void:
	await seconds(1.0)
	verify("a car that has hit nothing is as new", car.damage.is_new())
	await _crash(12.0)
	verify("12 km/h: not a scratch", car.damage.is_new())
	var before := 0.0
	for speed: float in [20.0, 30.0, 50.0]:
		_as_new()
		await _crash(speed)
		verify("%d km/h: wear %.2f, more than %.2f" % [speed, car.damage.wear, before], car.damage.wear > before)
		verify("%d km/h: dented at the front" % speed, car.damage.dents.list.size() == 1 and car.damage.dents.list[0].place.z > 1.5)
		before = car.damage.wear
	verify("50 km/h: both headlights broken", car.damage.broken_lamps == Vector2.ONE and not _shines(0) and not _shines(1))
	verify("50 km/h: the windscreen is cracked", car.damage.blows.size() == 1 and car.find_children("*", "CrackedGlass", true, false)[0].visible)
	await photo("fifty")
	_as_new()
	await _crash(90.0)
	verify("90 km/h: the car is done for", car.damage.broken_down())
	_as_new()
	await frames(2)
	verify("once repaired, no trace is left", car.damage.is_new() and _bent_materials() == 0 and _shines(0)
			and not car.find_children("*", "CrackedGlass", true, false)[0].visible)


func _shines(lamp: int) -> bool:
	car.headlights.wanted = true
	car.headlights.review(false, 1.0)
	return car.headlights.find_children("*", "SpotLight3D", true, false)[lamp].visible


func _bent_materials() -> int:
	return car._body._bending.filter(func(material: ShaderMaterial) -> bool: return material.get_shader_parameter("dent_count") > 0).size()


func _hit_at_the_corner() -> void:
	await _crash(40.0, 0.3)
	verify("on the left: only this headlight", car.damage.broken_lamps == Vector2(1, 0) and not _shines(0) and _shines(1))
	verify("the bodywork is bent (%d materials)" % _bent_materials(), _bent_materials() > 10)
	verify("the car pulls to the left (%.4f rad)" % car.damage.pull, car.damage.pull > 0.002)
	await photo("corner")
	car.global_transform = home
	car.hold_still()
	car.launch_at(20.0)
	await seconds(1.2)
	var aside: float = (home.affine_inverse() * car.global_position).x
	_as_new()
	car.global_transform = home
	car.hold_still()
	car.launch_at(20.0)
	await seconds(1.2)
	var straight: float = (home.affine_inverse() * car.global_position).x
	verify("hands off, it leaves its way by %.2f m more than a new car" % (aside - straight), aside - straight > 0.15 and aside - straight < 4.0)


# ------------------------------------------------------------------ settings

func _obey_the_setting() -> void:
	await _crash(50.0)
	var full: float = car.damage.wear
	_as_new()
	settings.adjust("damage", LIGHT)
	await _crash(50.0)
	verify("light: %.2f instead of %.2f" % [car.damage.wear, full], car.damage.wear > 0.05 and car.damage.wear < full * 0.5)
	settings.adjust("damage", NONE)
	verify("none: the car is as new at once", car.damage.is_new())
	await _crash(90.0)
	verify("none: nothing at 90 km/h either", car.damage.is_new())
	settings.adjust("damage", REALISTIC)


func _forgive_whoever_is_assisted() -> void:
	await _crash(50.0)
	settings.adjust("assisted", true)
	verify("assisted driving: the car is as new at once", car.damage.is_new())
	await _crash(90.0)
	verify("assisted driving: nothing at 90 km/h", car.damage.is_new())
	settings.adjust("assisted", false)


func _keep_the_damage_of_each_car() -> void:
	await _crash(40.0)
	var wear: float = car.damage.wear
	settings.adjust("car", "truck")
	await seconds(0.3)
	verify("another car is as new", car.damage.is_new() and _bent_materials() == 0)
	settings.adjust("car", "concept")
	await seconds(0.3)
	verify("the first one is as it was left", is_equal_approx(car.damage.wear, wear) and _bent_materials() > 10)
	_as_new()


# ------------------------------------------------------------------ the engine

func _drive_with_a_tired_engine() -> void:
	var fresh := await _speed_after(4.0)
	car.damage.wear = 0.95
	var tired := await _speed_after(4.0)
	verify("a tired engine: %.0f km/h instead of %.0f" % [tired * 3.6, fresh * 3.6], tired < fresh * 0.85 and tired > fresh * 0.3)
	verify("it smokes", car.find_children("*", "EngineSmoke", true, false)[0].emitting)
	car.damage.wear = 1.0
	verify("a dead one does not move (%.1f km/h)" % (await _speed_after(2.0) * 3.6), car.linear_velocity.length() < 1.2 and car.drivetrain.rpm < 50.0)
	_as_new()


func _speed_after(duration: float) -> float:
	car.global_transform = home
	car.hold_still()
	car.gas = 1.0
	await seconds(duration)
	car.gas = 0.0
	return car.linear_velocity.length()


# ------------------------------------------------------------------ breakdowns

func _break_down_alone() -> void:
	car.global_transform = home
	car.hold_still()
	car.keyboard = true
	await _crash(90.0)
	await happens_within(5.0, func() -> bool: return player.assistance.is_stopped())
	verify("breakdown: the hazard lights flash", car.signals.hazard)
	verify("the screen says what to do: %s" % [player.assistance.instruction()], "breakdown lorry" in player.assistance.instruction()[1])
	verify("it does not talk about fuel meanwhile", player.fuel.instruction().is_empty())
	await photo("breakdown")
	await gestures.tap_key(KEY_E)
	verify("the key calls the lorry", world.towing.busy())
	await loads_within(PATIENCE, func() -> bool: return world.towing.stage == world.towing.LEAVING)
	verify("the garage gives back a new car", car.damage.is_new() and not car.signals.hazard or await _is_repaired())
	verify("the bill is in the logbook (€%.0f)" % player.recorder.trip.spent, player.recorder.trip.spent > 500.0 and player.recorder.trip.breakdowns > 0.0)
	verify("and it drives off", await happens_within(9.0, func() -> bool: return not world.towing.busy()) and car.drivetrain.is_turning())
	await photo("bill")


func _is_repaired() -> bool:
	await steps(3)
	return car.damage.is_new() and not car.signals.hazard


func _break_down_together() -> void:
	settings.adjust("damage", REALISTIC)
	world.play_together(true)
	await wait_for_scenery()
	var other: Node = world.players[1]
	other.car.damage.wear = 1.0
	await seconds(1.0)
	verify("two players: nobody is towed, %s" % [other.assistance.instruction()], "on the spot" in other.assistance.instruction()[1])
	await photo("together")
	verify("the car is repaired where it is", await happens_within(8.0, func() -> bool: return not other.car.damage.broken_down()))
	verify("it runs, but it is not new", other.car.drivetrain.is_turning() and not other.car.damage.is_new())
	world.menu.open("pause")
	await frames(3)
	button_saying("Repair the cars").pressed.emit()
	await frames(2)
	verify("the menu repairs both", world.players.all(func(one: Node) -> bool: return one.car.damage.is_new()))
	world.play_together(false)


func _break_down_in_a_race() -> void:
	car.damage.wear = 0.6
	settings.adjust("opponents", 1)
	world.race.start(settings.value("race_id"))
	verify("a race starts with a new car", car.damage.is_new())
	await wait_for_scenery()
	verify("the race is on", await loads_within(PATIENCE, func() -> bool: return world.race.state == world.race.RACING))
	car.damage.wear = 1.0
	var start: float = world.race.stopwatch
	await steps(3)
	verify("a breakdown in a race: %s" % [player.assistance.instruction()], "on the spot" in player.assistance.instruction()[1])
	await happens_within(20.0, func() -> bool: return not car.damage.broken_down())
	var lost: float = world.race.stopwatch - start
	verify("it costs %.1f s" % lost, lost > 11.0 and lost < 13.5)
	world.race.put_away()
