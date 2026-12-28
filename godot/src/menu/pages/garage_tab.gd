class_name GarageTab
extends SettingsTab
## The garage: one card per car. Picking a card changes the car on the spot.

static var _seat := 0  ## with two players: the one whose car is being chosen, remembered from one visit to the next

var _setting := "car"
var _cards := {}  ## key of the car -> card


func _init(menu: Menu) -> void:
	super(menu)
	if _world.race.active():
		add_child(Look.label(tr("A race is on: the car chosen here will be used for the next one."), 17, Look.BLACK, true))
	if _world.two_players():
		_setting = Settings.key_of("car", _seat)
		_add_players()
	var grid := _add_grid(3, 10, 10)
	for model: Dictionary in Garage.MODELS:
		var card := CarCard.new(model)
		card.pressed.connect(_pick.bind(model.key))
		_cards[model.key] = card
		grid.add_child(card)
	_show_choice()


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
	_show_choice()


func _show_choice() -> void:
	for key: String in _cards:
		_cards[key].chosen = key == Settings.value(_setting)
