class_name TwoPlayersPage
extends MenuPage
## Split screen: what each player holds, their car and their view, then the start.

var _hands: Array[Label] = []  ## what each player plays with


func _init(menu: Menu) -> void:
	super(menu)
	var two := _world.two_players()
	if not two:
		Settings.devices.deal_out(Settings.value("swapped"))
	_darken()
	var column := _add_panel(960, 26)
	_add_header(column, tr("Two players"), [Look.button(tr("Back"), menu.come_back)])
	var halves := _add_row(column, 20)
	for seat in 2:
		_add_player(halves, seat)
	var swap := Look.button(tr("Swap the controls"), Settings.swap, 18, 10)
	swap.name = "swap"
	column.add_child(swap)
	column.add_child(ChoiceRow.new(tr("Layout of the two views"), "split", [SplitScreen.SIDE_BY_SIDE, SplitScreen.TOP_AND_BOTTOM], Settings.SPLITS))
	var help := tr("One gamepad per player; with only one, the other player gets the keyboard. Press a button to see whose it is. More than %d km apart, a %d-second countdown brings player 2 back to player 1; in a race, the player who is behind joins the other.")
	_add_help(column, help % [roundi(Leash.LENGTH / 1000.0), roundi(Leash.PATIENCE)], 15, 880)
	first = Look.green(Look.button(tr("Back to the road") if two else tr("Start together"), menu.close if two else menu.play_together.bind(true), 22))
	first.name = "start"
	column.add_child(first)
	refresh()


func _add_player(halves: HBoxContainer, seat: int) -> void:
	var column := _add_column(halves, 8)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.custom_minimum_size.x = 440
	var plate := PanelContainer.new()
	plate.add_theme_stylebox_override("panel", Look.plate(Hud.TINTS[seat], Look.BLACK, 10))
	plate.add_child(Look.label(tr("Player %d") % (seat + 1), 24, Look.WHITE, true))
	column.add_child(plate)
	var hand := Look.label("", 18, Look.BLACK, true)
	hand.name = "hand_%d" % (seat + 1)
	hand.add_theme_stylebox_override("normal", Look.plate(Look.WHITE, Look.WHITE, 8))
	hand.clip_text = true
	column.add_child(hand)
	_hands.append(hand)
	var cars := Garage.MODELS.map(func(sheet: Dictionary) -> String: return sheet.key)
	var names := Garage.MODELS.map(func(sheet: Dictionary) -> String: return sheet.name)
	column.add_child(ChoiceRow.new(tr("Car"), Settings.key_of("car", seat), cars, names))
	column.add_child(ChoiceRow.new(tr("Gearbox"), Settings.key_of("gearbox", seat), [0, 1], ChoiceRow.GEARBOXES))
	column.add_child(ChoiceRow.new(tr("Driving"), Settings.key_of("assisted", seat), [false, true], ChoiceRow.DRIVING))
	column.add_child(ChoiceRow.new(tr("View"), Settings.key_of("view", seat), ChoiceRow.column(Camera.VIEWS, 0), ChoiceRow.column(Camera.VIEWS, 1)))


func refresh() -> void:
	for seat in 2:
		_hands[seat].text = Settings.controls.device_label(seat)


## Pressing a button lights up the name of the player it belongs to.
func _input(e: InputEvent) -> void:
	if not is_visible_in_tree() or Settings.devices.to_ignore(e) or not (e is InputEventKey or e is InputEventJoypadButton) or not e.is_pressed() or e.is_echo():
		return
	var seat := Settings.devices.player_of(e)
	if seat < 0:
		return
	var plate: StyleBoxFlat = _hands[seat].get_theme_stylebox("normal")
	plate.bg_color = Hud.TINTS[seat].lightened(0.55)
	create_tween().tween_property(plate, "bg_color", Look.WHITE, 0.6).set_delay(0.25)
