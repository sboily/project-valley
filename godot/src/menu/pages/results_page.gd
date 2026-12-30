class_name ResultsPage
extends MenuPage
## The end of a race: the finishing order, the times and the points earned.

var _race: Race


func _init(menu: Menu) -> void:
	super(menu)
	_race = _world.race
	_darken()
	var column := _add_panel(860, 22)
	_add_header(column, _race.spec.name, [])
	column.add_child(Look.label(tr("%s, level: %s") % [_ranks(), tr(Opponents.LEVELS[_race.level].name).to_lower()], 20, Look.MUTED, true))
	_add_table(column)
	for driver in _race.records:
		column.add_child(Look.label(tr("%s: best time in this race.") % L10n.player(driver), 17, Look.GOOD, true))
	if _race.racers.any(func(c: Racer) -> bool: return c.estimated):
		_add_help(column, tr("“About”: still on the road when the race ended."), 14)
	_add_buttons(column)


## "3rd of 6", or "Player 1 3rd, Player 2 1st".
func _ranks() -> String:
	var ours := _race.racers.filter(func(c: Racer) -> bool: return c.player != null)
	if ours.size() == 1:
		return tr("%s of %d") % [L10n.ordinal(ours[0].rank), _race.racers.size()]
	return ", ".join(ours.map(func(c: Racer) -> String: return "%s %s" % [L10n.player(c.name), L10n.ordinal(c.rank)]))


func _add_table(column: VBoxContainer) -> void:
	var table := ResultsTable.new(["", "", tr("Car"), tr("Time taken"), tr("Points"), tr("Total")])
	column.add_child(table)
	for c in _race.racers:
		var time := (tr("about ") if c.estimated else "") + L10n.duration(c.time)
		var total: int = Settings.points.get(c.name, [0])[0]
		table.add_driver([L10n.ordinal(c.rank), L10n.player(c.name), c.car.spec.name, time, "+%d" % _race.gains[c.name], str(total)], c.tint, c.player != null)


func _add_buttons(column: VBoxContainer) -> void:
	first = Look.primary(Look.button(tr("Race again"), func() -> void: _menu.start_race(_race.spec.choice, true)))
	first.name = "restart"
	var row := _add_row(column, 10)
	var another := Look.button(tr("Another race"), _menu.show_page.bind("race"))
	var standings := Look.button(tr("Standings"), _menu.show_page.bind("standings"))
	for b: Button in [first, another, standings, Look.button(tr("Drive on"), _menu.quit_race)]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
