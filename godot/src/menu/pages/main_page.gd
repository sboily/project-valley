class_name MainPage
extends MenuPage
## Home screen, or pause during a drive: a road sign with the name of the place, and the list of what can be done.

const ROUTE_SIGN: Array[Array] = [["Grenoble", ""], ["La Grave", "78"], ["Le Monêtier-les-Bains", "101"], ["Briançon", "115"]]
const MANY := 7  ## beyond this number, the buttons are tighter, to stay above the credits
const MOST := 9  ## beyond this number, the sign shrinks as well
const BACK_TO_START := 0.07  ## closer than this to the start, the car stays where it is (km)

var _full_screen: Button
var _scenery: Button  ## only when the scenery is downloaded
var _update: Button  ## only on the home screen
var _version: Label


func _init(menu: Menu) -> void:
	super(menu)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var buttons := _race_buttons() if _world.race.active() else _driving_buttons()
	_add_list(buttons)
	first = buttons[0]
	_add_corner_buttons()
	_add_logbook()
	_add_credits()
	Packs.change.connect(refresh)  # the list may arrive while the page is open
	refresh()


func refresh() -> void:
	_full_screen.text = _full_screen_text()
	_version.text = _version_text()
	if _scenery:
		_scenery.text = _scenery_text()
		_scenery.visible = Packs.busy() or Packs.to_restart() or not Packs.missing().is_empty()
	if _update:
		_update.text = tr("New version available: %s") % Packs.program
		_update.visible = ProgramVersion.is_newer(Packs.program)


# ------------------------------------------------------------------ what can be done

func _race_buttons() -> Array[Button]:
	return [
		Look.button(tr("Resume the race"), _menu.close),
		Look.button(tr("Restart the race"), func() -> void: _menu.start_race(_world.race.spec.choice, true)),
		Look.button(tr("Give up the race"), _menu.quit_race),
		_time_button(),
		_settings_button(),
		_quit_button(),
	]


func _driving_buttons() -> Array[Button]:
	var two := _world.two_players()
	var buttons: Array[Button] = []
	if _menu.at_home:
		buttons.append_array(_start_buttons())
	else:
		buttons.append(Look.button(tr("Back to the road"), _menu.close))
	buttons.append(Look.button(tr("Choose the start on the map") if _menu.at_home else tr("Map"), _menu.show_page.bind("map")))
	buttons.append(Look.button(tr("Race"), _menu.show_page.bind("race")))
	buttons.append(Look.button(tr("Race standings"), _menu.show_page.bind("standings")))
	if not _menu.at_home:
		if not two:
			buttons.append(Look.button(tr("Enjoy the view (free camera)"), _menu.launch_drone))
		buttons.append(Look.button(tr("Put the cars back on the road") if two else tr("Put the car back on the road"), _put_back))
		if two and _world.players.any(func(player: Player) -> bool: return not player.car.damage.is_new()):
			buttons.append(Look.button(tr("Repair the cars"), _repair_all))
		if _world.towing.possible():
			buttons.append(Look.button(tr("Call the breakdown lorry"), _call_lorry))
	buttons.append(Look.button(tr("Split screen: cars, views, gamepads") if two else tr("Two players (split screen)"), _menu.show_page.bind("two_players")))
	if two:
		buttons.append(Look.button(tr("Back to one player"), _menu.play_together.bind(false)))
	else:
		buttons.append(Look.button(tr("Change car"), _menu.show_settings.bind("Car")))
	buttons.append(_time_button())
	buttons.append(_settings_button())
	if not Packs.local:
		_scenery = Look.button("", _menu.show_page.bind("scenery"))
		buttons.append(_scenery)
	buttons.append(_quit_button())
	return buttons


## On the home screen: where the last drive stopped, or the beginning of the route.
func _start_buttons() -> Array[Button]:
	var buttons: Array[Button] = []
	var last: Array = Settings.last_position
	if not last.is_empty():
		buttons.append(Look.button(tr("Continue at %s") % last[3] if last[3] != "" else tr("Continue"), _menu.close))
	var start := _world.placement.first_open_km()
	var place := _world.place_name_at(_world.points[roundi(start * 1000.0 / float(_world.route.step))])
	buttons.append(Look.button(tr("Start from %s") % place, _start_at.bind(start)))
	return buttons


func _time_button() -> Button:
	var season := tr(Settings.SEASONS[Settings.value("season")][0]).to_lower()
	return Look.button(tr("Time and weather (%s, %s)") % [_world.day_cycle.text(), season], _menu.show_settings.bind("Time"))


func _settings_button() -> Button:
	return Look.button(tr("Settings and controls"), _menu.show_settings.bind("Controls"))


func _scenery_text() -> String:
	if Packs.to_restart():
		return tr("Scenery: update ready")
	var outdated := Packs.outdated()
	if not outdated.is_empty() and not Packs.busy():
		return tr("Scenery: update, %s") % PackRow.bytes(Packs.remaining(outdated))
	var there := Packs.sections().filter(func(p: Dictionary) -> bool: return Packs.state_of(p.key) == Packs.READY).size()
	if there == Packs.sections().size() and not Packs.missing().is_empty():
		var key: String = Packs.missing()[0]
		var offer := tr("Stations of the radio: download, %s") if key == Radio.PACK else tr("Climb of the Galibier: download, %s")
		return offer % PackRow.bytes(Packs.remaining([key]))
	return tr("Scenery (%d of %d installed)") % [there, Packs.sections().size()]


func _quit_button() -> Button:
	return Look.button(tr("Quit the game"), _menu.quit)


func _start_at(km: float) -> void:
	_menu.close()
	if absf(_world.players[0].km() - km) > BACK_TO_START or _world.players[0].gap > 30.0:
		_menu.skip(_world.placement.go_to.bind(km))


func _put_back() -> void:
	_menu.close()
	for player in _world.players:
		_world.placement.put_back(player)


## With two players nobody can be towed away: the cars are repaired where they are.
func _repair_all() -> void:
	_menu.close()
	for player in _world.players:
		player.car.damage.repair()


func _call_lorry() -> void:
	_menu.close()
	_world.towing.call_lorry(_world.players[0])


# ------------------------------------------------------------------ layout

func _add_list(buttons: Array[Button]) -> void:
	var tight := buttons.size() > MANY
	var crowded := buttons.size() > MOST
	var column := _add_column(self, 5 if crowded else 6 if tight else 8)
	column.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	column.grow_vertical = Control.GROW_DIRECTION_BOTH
	column.offset_left = 72
	column.offset_right = 72 + 400
	column.offset_top = -20
	column.offset_bottom = -20
	_add_sign(column, 23 if crowded else 30)
	column.add_child(Look.space(6))
	for b in buttons:
		if tight:
			Look.dress(b, 5 if crowded else 8)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		column.add_child(b)


## The title, as a green direction sign.
func _add_sign(column: VBoxContainer, font_size: int) -> void:
	var board := PanelContainer.new()
	board.add_theme_stylebox_override("panel", Look.plate(Look.GREEN, Look.WHITE, 18))
	column.add_child(board)
	var lines := _add_column(board, 0)
	if _menu.at_home:
		for place in ROUTE_SIGN:
			_add_sign_line(lines, font_size, place[0], place[1])
		return
	_add_sign_line(lines, font_size, "Pause")
	var here := _world.place_name_at(_world.world_position())
	if here != "":  # otherwise, no inhabited place nearby
		_add_sign_line(lines, font_size, here)


func _add_sign_line(lines: VBoxContainer, font_size: int, place: String, distance := "") -> void:
	var line := HBoxContainer.new()
	var label := Look.label(place, font_size, Look.WHITE, true)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(label)
	line.add_child(Look.label(distance, font_size, Look.WHITE, true))
	lines.add_child(line)


static func _full_screen_text() -> String:
	return L10n.text("Exit full screen") if Settings.value("full_screen") else L10n.text("Full screen")


## Top right: full screen, the newer version of the game when there is one (on the home screen only), and this version.
func _add_corner_buttons() -> void:
	var corner := _add_column(self, 10)
	corner.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	corner.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	corner.offset_right = -28
	corner.offset_left = -28
	corner.offset_top = 24
	_full_screen = Look.button(_full_screen_text(), Settings.window.toggle_full_screen, 18, 8)
	_full_screen.name = "full_screen"
	_full_screen.size_flags_horizontal = Control.SIZE_SHRINK_END
	corner.add_child(_full_screen)
	if _menu.at_home:
		_update = Look.green(Look.button("", ProgramVersion.open_page, 18, 8), 8)
		_update.name = "update"
		_update.size_flags_horizontal = Control.SIZE_SHRINK_END
		corner.add_child(_update)
	_version = Look.caption("", 14)
	_version.name = "version"
	_version.size_flags_horizontal = Control.SIZE_SHRINK_END
	corner.add_child(_version)


## Bottom right: the figures of the trip under way, or of all of them. It opens the logbook.
func _add_logbook() -> void:
	var trip := _world.players[0].recorder.settle()
	var under_way := not _menu.at_home and trip.distance >= LogbookCard.SHORTEST
	var card := LogbookCard.new(trip if under_way else _world.logbook.total(0), under_way)
	card.pressed.connect(_menu.show_logbook.bind(LogbookPage.UNDER_WAY if under_way else LogbookPage.TRIPS))
	add_child(card)
	card.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	card.offset_right = -28
	card.offset_left = -28 - card.custom_minimum_size.x
	card.offset_bottom = -58
	card.offset_top = -58 - card.custom_minimum_size.y


## The licences ask for these names to be shown: see CREDITS.md.
func _add_credits() -> void:
	var credits := Look.caption(tr("Roads and buildings © OpenStreetMap contributors (ODbL) and IGN. Terrain and photos © IGN (Licence Ouverte 2.0). Rain: Overcast, Alan Fischer (MIT). Passers-by: Microsoft Rocketbox (MIT). Cars (modified): Car Concept, Eric Chadwick / DGG (CC BY 4.0);\nNight sky: NASA/Goddard SVS, ESA/Gaia/DPAC and Yale Bright Star Catalogue; clouds: Poly Haven (CC0). Via Stunt Rally 3: ollitei (CC BY), lubomircenovsky (CC BY-SA 3.0), Neubi, clarabox and irokrhus (CC0)."), 12)
	credits.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	credits.offset_top = -42
	credits.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(credits)
