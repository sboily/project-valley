class_name GarageTab
extends SettingsTab
## The garage: one card per car. Picking a card changes the car on the spot.

static var _seat := 0  ## with two players: the one whose car is being chosen, remembered from one visit to the next


func _init(menu: Menu) -> void:
	super(menu)
	var lower := 0
	if _world.race.active():
		lower += 16
		add_child(Look.label(tr("A race is on: the car chosen here will be used for the next one."), 17, Look.TEXT, true))
	if _world.two_players():
		lower += 22
		_add_players()
	add_child(CarChoice.new(_seat if _world.two_players() else 0, lower))


func _add_players() -> void:
	var row := _add_row(10)
	for seat in 2:
		var b := Look.button(tr("Player %d's car") % (seat + 1), _change_seat.bind(seat), 16, 5)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if seat == _seat:
			Look.mark(b, Hud.TINTS[seat], 5)
		row.add_child(b)


func _change_seat(seat: int) -> void:
	_seat = seat
	_menu.show_settings("Car")
