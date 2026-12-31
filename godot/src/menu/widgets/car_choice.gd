class_name CarChoice
extends VBoxContainer
## The car of a player: paint, number plate, and one card per car.

var _seat: int
var _setting: String
var _swatch := Panel.new()  ## the paint that was chosen
var _cards := {}  ## key of the car -> card


## lower: by how much the pictures are cut to leave room on the page (pixels).
func _init(seat: int, lower := 0) -> void:
	_seat = seat
	_setting = Settings.key_of("car", seat)
	add_theme_constant_override("separation", 5)
	_add_look()
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	add_child(grid)
	for model: Dictionary in Garage.MODELS:
		var card := CarCard.new(model, lower)
		card.pressed.connect(func() -> void: Settings.adjust(_setting, model.key))
		_cards[model.key] = card
		grid.add_child(card)
	Settings.change.connect(_show_choice)
	_show_choice()


## Paint and number plate.
func _add_look() -> void:
	var look := HBoxContainer.new()
	look.add_theme_constant_override("separation", 10)
	add_child(look)
	var colors := ChoiceRow.new(tr("Paint"), Settings.key_of("paint", _seat), range(Paint.LIST.size()), ChoiceRow.column(Paint.LIST, 0))
	colors.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	look.add_child(colors)
	_swatch.custom_minimum_size.x = 58
	look.add_child(_swatch)
	look.add_child(PlateEditor.new(_seat))
	var help := Look.label(tr("Number plate: click on it or press Enter, then type. With a gamepad, up and down change the character, left and right the place."), 13, Look.MUTED)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(help)


## The card of the car that is chosen.
func chosen_card() -> CarCard:
	return _cards.get(Settings.value(_setting))


func _show_choice() -> void:
	for key: String in _cards:
		_cards[key].chosen = key == Settings.value(_setting)
	var paint := Paint.chosen_by(_seat, Garage.MODELS[Garage.index_of(Settings.value(_setting))], false)
	_swatch.add_theme_stylebox_override("panel", Look.plate(paint.color, Look.LINE, 0))
