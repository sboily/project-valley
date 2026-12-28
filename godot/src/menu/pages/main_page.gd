class_name MainPage
extends MenuPage
## Home screen, or pause during a drive: a road sign with the name of the place, and the list of what can be done.

const ROUTE_SIGN: Array[Array] = [["Grenoble", ""], ["La Grave", "78"], ["Le Monêtier-les-Bains", "101"]]
const MANY := 7  ## beyond this number, the buttons are tighter, to stay above the credits
const BACK_TO_START := 0.07  ## closer than this to the start, the car stays where it is (km)

var _full_screen: Button


func _init(menu: Menu) -> void:
	super(menu)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var buttons := _race_buttons() if _world.race.active() else _driving_buttons()
	_add_list(buttons)
	first = buttons[0]
	_add_full_screen_button()
	_add_credits()


func refresh() -> void:
	_full_screen.text = _full_screen_text()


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
	buttons.append(Look.button(tr("Split screen: cars, views, gamepads") if two else tr("Two players (split screen)"), _menu.show_page.bind("two_players")))
	if two:
		buttons.append(Look.button(tr("Back to one player"), _menu.play_together.bind(false)))
	else:
		buttons.append(Look.button(tr("Change car"), _menu.show_settings.bind("Car")))
	buttons.append(_time_button())
	buttons.append(_settings_button())
	if not Packs.local and (Packs.busy() or not Packs.missing().is_empty()):
		var there := Packs.sections().filter(func(p: Dictionary) -> bool: return Packs.state_of(p.key) == Packs.READY).size()
		buttons.append(Look.button(tr("Scenery (%d of %d installed)") % [there, Packs.sections().size()], _menu.show_page.bind("scenery")))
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
	return Look.button(tr("Time and season (%s, %s)") % [_world.day_cycle.text(), season], _menu.show_settings.bind("Time"))


func _settings_button() -> Button:
	return Look.button(tr("Settings and controls"), _menu.show_settings.bind("Controls"))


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


# ------------------------------------------------------------------ layout

func _add_list(buttons: Array[Button]) -> void:
	var tight := buttons.size() > MANY
	var column := _add_column(self, 6 if tight else 8)
	column.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	column.grow_vertical = Control.GROW_DIRECTION_BOTH
	column.offset_left = 72
	column.offset_right = 72 + 400
	column.offset_top = -20
	column.offset_bottom = -20
	_add_sign(column)
	column.add_child(Look.space(6))
	for b in buttons:
		if tight:
			Look.dress(b, 8)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		column.add_child(b)


## The title, as a green direction sign.
func _add_sign(column: VBoxContainer) -> void:
	var board := PanelContainer.new()
	board.add_theme_stylebox_override("panel", Look.plate(Look.GREEN, Look.WHITE, 18))
	column.add_child(board)
	var lines := _add_column(board, 0)
	if _menu.at_home:
		for place in ROUTE_SIGN:
			_add_sign_line(lines, place[0], place[1])
		return
	_add_sign_line(lines, "Pause")
	var here := _world.place_name_at(_world.world_position())
	if here != "":  # otherwise, no inhabited place nearby
		_add_sign_line(lines, here)


func _add_sign_line(lines: VBoxContainer, place: String, distance := "") -> void:
	var line := HBoxContainer.new()
	var label := Look.label(place, 30, Look.WHITE, true)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(label)
	line.add_child(Look.label(distance, 30, Look.WHITE, true))
	lines.add_child(line)


static func _full_screen_text() -> String:
	return L10n.text("Exit full screen") if Settings.value("full_screen") else L10n.text("Full screen")


func _add_full_screen_button() -> void:
	_full_screen = Look.button(_full_screen_text(), Settings.window.toggle_full_screen, 18, 8)
	_full_screen.name = "full_screen"
	_full_screen.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_full_screen.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_full_screen.offset_right = -28
	_full_screen.offset_left = -28
	_full_screen.offset_top = 24
	_full_screen.offset_bottom = 24
	add_child(_full_screen)


## The licences ask for these names to be shown: see CREDITS.md.
func _add_credits() -> void:
	var credits := Look.label(tr("Roads and buildings © OpenStreetMap contributors (ODbL) and IGN. Terrain and photos © IGN (Licence Ouverte 2.0). Cars (modified): Car Concept, Eric Chadwick / DGG (CC BY 4.0);\nNight sky: NASA/Goddard SVS, ESA/Gaia/DPAC and Yale Bright Star Catalogue; clouds: Poly Haven (CC0). Via Stunt Rally 3: ollitei (CC BY), lubomircenovsky (CC BY-SA 3.0), Neubi, clarabox and irokrhus (CC0)."), 12, Color(Look.WHITE, 0.85))
	var banner := StyleBoxFlat.new()
	banner.bg_color = Color(0.06, 0.07, 0.08, 0.7)
	banner.set_content_margin_all(5)
	credits.add_theme_stylebox_override("normal", banner)
	credits.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	credits.offset_top = -42
	credits.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(credits)
