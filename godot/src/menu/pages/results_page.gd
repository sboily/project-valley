class_name ResultsPage
extends MenuPage
## The end of a race: the finishing order, the times and the points earned; or how far the players got against the clock.

var _race: Race


func _init(menu: Menu) -> void:
	super(menu)
	_race = _world.race
	_darken()
	var column := _add_panel(1040 if _race.racers.size() > MANY else 860, 22)
	var kind := _race.rules.kind
	_add_header(column, tr(_race.spec.name) + ("  ·  " + tr(RaceRules.NAMES[kind]) if kind != RaceRules.USUAL else ""), [])
	column.add_child(Look.label(tr("%s, level: %s") % [_ranks(), tr(Opponents.LEVELS[_race.level].name).to_lower()], 20, Look.MUTED, true))
	if kind == RaceRules.CLOCK:
		_add_times_left(column)
	elif kind == RaceRules.ELIMINATION:
		_add_stages(column)
	else:
		_add_table(column)
	for driver in _race.records:
		column.add_child(Look.label(tr("%s: best time in this race.") % L10n.player(driver), 17, Look.GOOD, true))
	if _race.racers.any(func(c: Racer) -> bool: return c.estimated):
		_add_help(column, tr("“About”: still on the road when the race ended."), 14)
	_add_buttons(column)


## "3rd of 6", or "Player 1 3rd, Player 2 1st". Alone against the clock: in time or not.
func _ranks() -> String:
	var ours := _race.racers.filter(func(c: Racer) -> bool: return c.player != null)
	if _race.racers.size() == 1:
		return tr("The time ran out") if ours[0].out else tr("Finished in time")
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


## Elimination: how far each racer got.
func _add_stages(column: VBoxContainer) -> void:
	var titles: Array[String] = ["", "", tr("Result"), tr("Points"), tr("Total")]
	for table: Array in _halves(column, _race.racers, titles):
		for c: Racer in table[1]:
			var total := str(Settings.points.get(c.name, [0])[0])
			var cells: Array[String] = [L10n.ordinal(c.rank), L10n.player(c.name), _stage(c), "+%d" % _race.gains[c.name], total]
			table[0].add_driver(cells, c.tint, c.player != null)


func _stage(c: Racer) -> String:
	if c.out:
		return tr("Out at checkpoint %d") % (c.gates + 1)
	if not c.has_finished():
		return tr("Still racing")
	return (tr("about ") if c.estimated else "") + L10n.duration(c.time)


func _add_times_left(column: VBoxContainer) -> void:
	var table := ResultsTable.new(["", "", tr("Car"), tr("Checkpoints"), tr("Time taken"), tr("Time left")])
	column.add_child(table)
	var clock := _race.rules as AgainstTheClock
	for c in _race.racers:
		var time := L10n.duration(c.time) if c.has_finished() else "–"
		var left := "%s s" % L10n.number(clock.left(c), 1) if c.has_finished() else "–"
		var passed := tr("%d of %d") % [c.gates, clock.gates.size()]
		var rank := L10n.ordinal(c.rank) if _race.racers.size() > 1 else ""
		table.add_driver([rank, L10n.player(c.name), c.car.spec.name, passed, time, left], c.tint, c.player != null)


func _add_buttons(column: VBoxContainer) -> void:
	first = Look.primary(Look.button(tr("Race again"), func() -> void: _menu.start_race(_race.spec.choice, true)))
	first.name = "restart"
	var row := _add_row(column, 10)
	var another := Look.button(tr("Another race"), _menu.show_page.bind("race"))
	var standings := Look.button(tr("Standings"), _menu.show_page.bind("standings"))
	var all: Array[Button] = [first, another, standings, Look.button(tr("Drive on"), _menu.quit_race)]
	if not _race.rules.gives_points():
		all.erase(standings)
		standings.queue_free()
	for b in all:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
