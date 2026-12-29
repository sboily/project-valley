class_name GarageTab
extends SettingsTab
## The garage: one card per car. Picking a card changes the car on the spot.

static var _seat := 0  ## with two players: the one whose car is being chosen, remembered from one visit to the next

var _setting := "car"
var _swatch := Panel.new()  ## the paint that was chosen
var _cards := {}  ## key of the car -> card


func _init(menu: Menu) -> void:
	super(menu)
	var lower := 0
	if _world.race.active():
		lower += 16
		add_child(Look.label(tr("A race is on: the car chosen here will be used for the next one."), 17, Look.BLACK, true))
	if _world.two_players():
		lower += 22
		_setting = Settings.key_of("car", _seat)
		_add_players()
	_add_look(_seat if _world.two_players() else 0)
	var grid := _add_grid(3, 10, 8)
	for model: Dictionary in Garage.MODELS:
		var card := CarCard.new(model, lower)
		card.pressed.connect(_pick.bind(model.key))
		_cards[model.key] = card
		grid.add_child(card)
	Settings.change.connect(_show_choice)
	_show_choice()


## Paint and number plate.
func _add_look(seat: int) -> void:
	var look := _add_row(10)
	var colors := ChoiceRow.new(tr("Paint"), Settings.key_of("paint", seat), range(Paint.LIST.size()), ChoiceRow.column(Paint.LIST, 0))
	colors.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	look.add_child(colors)
	_swatch.custom_minimum_size.x = 58
	look.add_child(_swatch)
	look.add_child(PlateEditor.new(seat))
	_add_help(tr("Number plate: click on it or press Enter, then type. With a gamepad, up and down change the character, left and right the place."), 13)


func _add_players() -> void:
	var row := _add_row(10)
	for seat in 2:
		var b := Look.button(tr("Player %d's car") % (seat + 1), _change_seat.bind(seat), 16, 5)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if seat == _seat:
			Look.mark(b, Hud.TINTS[seat], Look.BLACK, 5)
		row.add_child(b)


func _change_seat(seat: int) -> void:
	_seat = seat
	_menu.show_settings("Car")


func _pick(key: String) -> void:
	Settings.adjust(_setting, key)


func _show_choice() -> void:
	for key: String in _cards:
		_cards[key].chosen = key == Settings.value(_setting)
	var seat := 1 if _setting == "car2" else 0
	var paint := Paint.chosen_by(seat, Garage.MODELS[Garage.index_of(Settings.value(_setting))], false)
	_swatch.add_theme_stylebox_override("panel", Look.plate(paint.color, Look.BLACK, 0))
