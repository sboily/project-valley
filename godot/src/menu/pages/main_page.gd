class_name MainPage
extends MenuPage
## The home and pause menus share a column of actions and shortcuts over the live view of the road.

const LEFT := 62
const WIDTH := 395
const VOYAGE_WIDTH := 703  ## of the card of the journey: as wide as the three others (px)

var _full_screen: Button
var _scenery: Button  ## only when the scenery is downloaded
var _update: Button  ## only on the home screen
var _version: Label
var _weather: Button


func _init(menu: Menu) -> void:
	super(menu)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_add_shade()
	_add_list()
	_add_corner_buttons()
	_add_shortcuts()
	_version = _add_version(42, 16)
	Packs.change.connect(refresh)  # the list may arrive while the page is open
	refresh()


func refresh() -> void:
	_full_screen.text = _full_screen_text()
	_full_screen.icon = MenuIcons.icon(MenuIcons.WINDOW if Settings.value("full_screen") else MenuIcons.SCREEN)
	_version.text = version_text()
	if _scenery:
		_scenery.text = _scenery_text()
		_scenery.visible = Packs.busy() or Packs.to_restart() or not Packs.missing().is_empty()
	if _update:
		refresh_update(_update)
	_link_corner()


## Up from the weather follows the right edge, even if a download just appeared.
func _link_corner() -> void:
	var above := _full_screen
	for b: Button in [_update, _scenery, _weather]:
		if b and b.visible:
			above.focus_neighbor_bottom = above.get_path_to(b)
			b.focus_neighbor_top = b.get_path_to(above)
			above = b


# ------------------------------------------------------------------ what can be done

func _add_list() -> void:
	var buttons := _race_buttons() if _world.race.active() else _driving_buttons()
	first = buttons[0]
	var compact := not _menu.at_home and buttons.size() > 6
	var column := _add_column(self, 3 if compact else 6)
	column.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	column.grow_vertical = Control.GROW_DIRECTION_BOTH
	column.offset_left = LEFT
	column.offset_right = LEFT + WIDTH
	column.offset_top = -10
	column.offset_bottom = -10
	var km := roundi(_world.stretches[0].last * float(_world.route.step) / 1000.0)
	var subtitle := "Grenoble   →   Briançon     /     %d km" % km if _menu.at_home else _world.place_name_at(_world.world_position())
	if _menu.at_home and _world.voyage.driving():
		var journey := _world.voyage.journey
		subtitle = "%s   →   %s     /     %d km" % [journey.here, ChaletSite.NAME, roundi(journey.left())]
	column.add_child(Heading.new(_menu.at_home, subtitle))
	column.add_child(first)
	column.add_child(Look.space(6))
	for i in range(1, buttons.size()):
		var b := buttons[i]
		b.custom_minimum_size.y = 40 if compact else 46
		column.add_child(b)
	var line := ColorRect.new()
	line.color = Look.LINE
	line.custom_minimum_size.y = 1
	column.add_child(line)
	column.add_child(_action(tr("Settings and controls"), _menu.show_settings.bind("Controls"), MenuIcons.SLIDERS))
	column.add_child(_action(tr("Quit the game"), _menu.quit, MenuIcons.POWER))
	column.ready.connect(func() -> void:
		var reveal := column.create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		reveal.tween_property(column, "position:x", LEFT, 0.18).from(LEFT - 16)
		reveal.tween_property(column, "modulate:a", 1.0, 0.18).from(0.35))


func _race_buttons() -> Array[Button]:
	return [
		_drive(tr("Resume the race"), _menu.close),
		_action(tr("Restart the race"), _menu.start_race.bind(_world.race.spec.choice, true), MenuIcons.RESET),
		_action(tr("Give up the race"), _menu.quit_race, MenuIcons.FLAG),
	]


func _driving_buttons() -> Array[Button]:
	var two := _world.two_players()
	var aloft := _world.players[0].aloft()
	var buttons: Array[Button] = []
	if _menu.at_home:
		buttons.append_array(_start_buttons())
	else:
		buttons.append(_drive(tr("Back to the flight") if aloft else tr("Back to the road"), _menu.close))
	var map := tr("Choose the start on the map") if _menu.at_home else tr("Map")
	buttons.append(_action(map, _menu.show_page.bind("map"), MenuIcons.MAP))
	buttons.append(_action(tr("Race"), _menu.show_page.bind("race"), MenuIcons.FLAG))
	buttons.append(_action(tr("Race standings"), _menu.show_page.bind("standings"), MenuIcons.TROPHY))
	if not _menu.at_home:
		if not two:
			buttons.append(_action(tr("Enjoy the view (free camera)"), _menu.launch_drone, MenuIcons.CAMERA))
		if aloft:
			buttons.append(_action(tr("Back to the car"), _land, MenuIcons.CAR))
		else:
			if not two:
				buttons.append(_action(tr("Fly a microlight"), _menu.launch_microlight, MenuIcons.WING))
			var reset := tr("Put the cars back on the road") if two else tr("Put the car back on the road")
			buttons.append(_action(reset, _put_back, MenuIcons.RESET))
		if two and _world.players.any(func(player: Player) -> bool: return not player.car.damage.is_new()):
			buttons.append(_action(tr("Repair the cars"), _repair_all, MenuIcons.REPAIR))
		if _world.towing.possible():
			buttons.append(_action(tr("Call the breakdown lorry"), _call_lorry, MenuIcons.REPAIR))
	var split := tr("Split screen: cars, views, gamepads") if two else tr("Two players (split screen)")
	buttons.append(_action(split, _menu.show_page.bind("two_players"), MenuIcons.PEOPLE))
	if two:
		buttons.append(_action(tr("Back to one player"), _menu.play_together.bind(false), MenuIcons.BACK))
	return buttons


## On the home screen: the journey to the chalet if it was under way, otherwise where the last drive stopped.
func _start_buttons() -> Array[Button]:
	var last: Array = Settings.last_position
	var show_journey := _menu.show_page.bind("voyage")
	if _world.voyage.driving():
		return [_drive(tr("Take the journey up again"), _menu.resume_voyage), _action(tr("The journey to the chalet"), show_journey, MenuIcons.ROAD)]
	if last.is_empty() and _world.voyage.possible():
		return [_drive(tr("Leave for the chalet"), show_journey)]
	var buttons: Array[Button] = [_drive(tr("Continue at %s") % last[3] if not last.is_empty() and last[3] != "" else tr("Continue"), _menu.close)]
	if _world.voyage.possible():
		buttons.append(_action(tr("The journey to the chalet"), show_journey, MenuIcons.ROAD))
	return buttons


static func _drive(title: String, action: Callable) -> Button:
	var font_size := 23 if Lettering.width(title, 23, Look.bold()) <= WIDTH - 80 else 19
	var b := Look.primary(Look.button(title, action, font_size))
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size.y = 60
	for state: String in ["normal", "hover", "pressed"]:
		var box := b.get_theme_stylebox(state)
		box.content_margin_left = 22
		box.content_margin_right = 58
	b.draw.connect(func() -> void:
		var tip := Vector2(b.size.x - 22, b.size.y / 2.0)
		b.draw_line(tip - Vector2(26, 0), tip, Look.BLACK, 2.5, true)
		b.draw_polyline([tip - Vector2(10, 10), tip, tip + Vector2(-10, 10)], Look.BLACK, 2.5, true))
	return b


static func _action(title: String, action: Callable, icon: String) -> Button:
	var b := Look.button(title, action, 20, 7)
	b.icon = MenuIcons.icon(icon)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size.y = 44
	b.add_theme_constant_override("h_separation", 18)
	b.add_theme_color_override("icon_normal_color", Look.MUTED)
	b.add_theme_color_override("icon_focus_color", Look.ACCENT)
	b.add_theme_color_override("icon_hover_color", Look.ACCENT)
	b.add_theme_stylebox_override("normal", Look.surface(Color.TRANSPARENT, 7))
	return b


func _scenery_text() -> String:
	if Packs.to_restart():
		return tr("Scenery: update ready")
	var outdated := Packs.outdated()
	if not outdated.is_empty() and not Packs.busy():
		return tr("Scenery: update, %s") % PackRow.bytes(Packs.remaining(outdated))
	var there := Packs.sections().filter(func(p: Dictionary) -> bool: return Packs.state_of(p.key) == Packs.READY).size()
	if there == Packs.sections().size() and not Packs.missing().is_empty():
		var key: String = Packs.missing()[0]
		return tr("%s: download, %s") % [tr(str(Packs.find(key).title)), PackRow.bytes(Packs.remaining([key]))]
	return tr("Scenery (%d of %d installed)") % [there, Packs.sections().size()]


func _land() -> void:
	_menu.close()
	_world.microlight.come_back()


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


static func _full_screen_text() -> String:
	return L10n.text("Exit full screen") if Settings.value("full_screen") else L10n.text("Full screen")


# ------------------------------------------------------------------ landscape, shortcuts and title

func _add_shade() -> void:
	var ink := Color("070f19")
	var left := GradientTexture2D.new()
	left.width = 256
	left.height = 1
	left.gradient = Gradient.new()
	left.gradient.offsets = [0.0, 0.22, 0.35, 0.52, 1.0]
	left.gradient.colors = [Color(ink, 0.98), Color(ink, 0.85), Color(ink, 0.7), Color(ink, 0.06), Color(ink, 0.0)]
	left.fill_to = Vector2.RIGHT
	var bottom := GradientTexture2D.new()
	bottom.width = 1
	bottom.height = 256
	bottom.gradient = Gradient.new()
	bottom.gradient.offsets = [0.0, 0.2, 0.65, 0.87, 1.0]
	bottom.gradient.colors = [Color(ink, 0.4), Color(ink, 0), Color(ink, 0), Color(ink, 0.75), ink]
	bottom.fill_to = Vector2.DOWN
	for gradient: GradientTexture2D in [left, bottom]:
		var shade := TextureRect.new()
		shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		shade.texture = gradient
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		shade.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(shade)


func _add_corner_buttons() -> void:
	var corner := _add_column(self, 8)
	corner.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	corner.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	corner.offset_right = -42
	corner.offset_left = -42
	corner.offset_top = 32
	_full_screen = _corner_button(corner, "full_screen", Settings.window.toggle_full_screen)
	first.focus_neighbor_top = first.get_path_to(_full_screen)
	_full_screen.focus_neighbor_left = _full_screen.get_path_to(first)
	if _menu.at_home:
		_update = _corner_button(corner, "update", ProgramVersion.open_page)
	if not Packs.local and not _world.race.active():
		_scenery = _corner_button(corner, "scenery", _menu.show_page.bind("scenery"))
		_scenery.icon = MenuIcons.icon(MenuIcons.DOWNLOAD)


static func _corner_button(corner: VBoxContainer, key: String, action: Callable) -> Button:
	var b := Look.button("", action, 16, 10)
	b.add_theme_stylebox_override("normal", Look.surface(Color(Look.PANEL, 0.81), 10))
	b.add_theme_stylebox_override("hover", Look.surface(Look.PANEL, 10))
	b.add_theme_stylebox_override("pressed", Look.surface(Look.PANEL, 10))
	b.name = key
	b.size_flags_horizontal = Control.SIZE_SHRINK_END
	corner.add_child(b)
	return b


func _add_shortcuts() -> void:
	var row := _add_row(self, 8)
	row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	row.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	row.offset_left = -42
	row.offset_right = -42
	row.offset_top = -48
	row.offset_bottom = -48
	var trip := _world.players[0].recorder.settle()
	var under_way := not _menu.at_home and trip.distance >= LogbookCard.SHORTEST
	var card := LogbookCard.new(trip if under_way else _world.logbook.total(0), under_way)
	card.pressed.connect(_menu.show_logbook.bind(LogbookPage.UNDER_WAY if under_way else LogbookPage.TRIPS))
	row.add_child(card)
	first.focus_neighbor_right = first.get_path_to(card)
	card.focus_neighbor_left = card.get_path_to(first)
	if not _world.two_players() and not _world.race.active():
		var car := Look.button("", _menu.show_settings.bind("Car"))
		car.name = "garage"
		Look.summary(car, MenuIcons.CAR, tr("Change car"), tr(_world.car.spec.name))
		row.add_child(car)
	_weather = Look.button("", _menu.show_settings.bind("Time"))
	_weather.name = "weather"
	var season := tr(Settings.SEASONS[Settings.value("season")][0])
	Look.summary(_weather, MenuIcons.SKY, tr("Time and weather"), "%s  ·  %s" % [_world.day_cycle.text(), season])
	row.add_child(_weather)
	_add_voyage_card(card)


## During a pause, above the other shortcuts: how far the journey to the chalet has got.
func _add_voyage_card(below: Control) -> void:
	if _menu.at_home or not _world.voyage.possible():
		return
	var card := VoyageCard.new(_world)
	card.pressed.connect(_menu.show_page.bind("voyage"))
	card.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	card.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	card.offset_right = -42
	card.offset_left = -42 - VOYAGE_WIDTH
	card.offset_bottom = -48 - 76 - 8
	card.offset_top = card.offset_bottom - 76
	add_child(card)
	below.focus_neighbor_top = below.get_path_to(card)
	card.focus_neighbor_bottom = card.get_path_to(below)
	card.focus_neighbor_left = card.get_path_to(first)


## The wordmark and the peaks are vector drawings, so they also stay sharp at full screen.
class Heading extends Control:
	var _home: bool
	var _subtitle: String
	var _large := Look.bold(900).duplicate() as FontVariation

	func _init(home: bool, subtitle: String) -> void:
		_home = home
		_subtitle = subtitle
		custom_minimum_size.y = 168 if home else 125
		add_child(Look.brand(home))
		_large.spacing_glyph = -4
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var height := 104 if _home else 82
		draw_set_transform_matrix(Transform2D(Vector2.RIGHT, Vector2(-0.2, 1), Vector2(-5, height)))
		draw_string(_large, Vector2.ZERO, "VALLEY" if _home else tr("Pause").to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 98 if _home else 68, Look.TEXT)
		draw_set_transform_matrix(Transform2D.IDENTITY)
		draw_string(Look.bold(600), Vector2(5, height + 29), _subtitle, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Look.MUTED)
