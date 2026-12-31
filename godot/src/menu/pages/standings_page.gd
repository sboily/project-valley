class_name StandingsPage
extends MenuPage
## The points of every race, players and opponents together.


func _init(menu: Menu) -> void:
	super(menu)
	_darken()
	var column := _add_panel(720 if Settings.points.size() <= MANY else 1040, 22)
	first = Look.button(tr("Back"), menu.come_back)
	_add_header(column, tr("Overall standings"), [first])
	if Settings.points.is_empty():
		var next_points := Race.POINTS.slice(1).map(func(p: int) -> String: return str(p))
		column.add_child(Look.label(tr("No race yet. The winner scores %d points, then %s.") % [Race.POINTS[0], ", ".join(next_points)], 18, Look.MUTED))
		return
	_add_table(column)
	column.add_child(_reset_button())


func _add_table(column: VBoxContainer) -> void:
	var drivers: Array = Settings.points.keys()
	drivers.sort_custom(func(a: String, b: String) -> bool: return Settings.points[a][0] > Settings.points[b][0])
	var rank := 0
	for table: Array in _halves(column, drivers, ["", "", tr("Points"), tr("Races"), tr("Wins")]):
		for driver: String in table[1]:
			rank += 1
			var score: Array = Settings.points[driver]
			var cells: Array[String] = [L10n.ordinal(rank), L10n.player(driver), str(score[0]), str(score[1]), str(score[2])]
			table[0].add_driver(cells, _tint(driver), driver.begins_with("Player "))


static func _tint(driver: String) -> Color:
	if driver.begins_with("Player "):
		return Hud.TINTS[int(driver.get_slice(" ", 1)) - 1]
	for rival in Opponents.RIVALS:
		if rival[0] == driver:
			return rival[1]
	return Look.MUTED


## Asks for a second press before erasing everything.
func _reset_button() -> Button:
	var b := Look.button(tr("Reset"), Callable(), 16, 8)
	b.name = "clear"
	b.pressed.connect(func() -> void:
		if b.has_meta("sure"):
			Settings.forget_points()
			_menu.show_page("standings")
		else:
			b.set_meta("sure", true)
			b.text = tr("Press once more to erase all points"))
	return b
