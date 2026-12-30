class_name LogbookPage
extends MenuPage
## The logbook: the trip under way, the last ones, the totals of each car and the best times of the races.

const UNDER_WAY := "This trip"
const TRIPS := "Trips"
const TOTALS := "Totals"
const TIMES := "Best times"
const WIDTH := 940.0
const HEIGHT := 610.0
const SCROLL_BAR := 16  ## room on the right of the lists (px)

var _column: VBoxContainer


## trip: the one of the list to show, or nothing.
func _init(menu: Menu, tab: String, trip: Trip = null) -> void:
	super(menu)
	_darken(0.55)
	_column = _add_panel(WIDTH, 26, 10)
	(_column.get_parent() as PanelContainer).custom_minimum_size.y = HEIGHT
	_add_tabs(tab)
	if trip:
		_show_trip(trip)
		return
	match tab:
		UNDER_WAY:
			_show_trip(_world.players[0].recorder.settle())
		TRIPS:
			_list_trips()
		TOTALS:
			_show_totals()
		TIMES:
			_list_times()


func _add_tabs(current: String) -> void:
	var row := _add_row(_column, 8)
	for tab: String in [TRIPS, TOTALS, TIMES] if _menu.at_home else [UNDER_WAY, TRIPS, TOTALS, TIMES]:
		var b := Look.button(tab, _menu.show_logbook.bind(tab), 19)
		b.name = "tab_" + tab.to_snake_case()
		if tab == current:
			Look.mark(b, Look.GREEN, Look.WHITE)
			first = b
		row.add_child(b)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	row.add_child(Look.button(tr("Back"), _menu.come_back))


# ------------------------------------------------------------------ one trip

func _show_trip(trip: Trip) -> void:
	if trip.distance < 1.0:
		_say(tr("This trip begins as soon as you drive off."))
		return
	_column.add_child(Look.space(2))
	_column.add_child(Look.label(TripRow.route(trip), 26, Look.BLACK, true))
	_column.add_child(Look.label(_circumstances(trip), 16, Look.GREY))
	_column.add_child(Look.space(2))
	_column.add_child(TripFigures.new(TripFigures.all(trip), 5, 24))
	var profile := TripProfile.new(trip)
	profile.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_column.add_child(profile)


## When, who, which car; and the result, if it was a race.
func _circumstances(trip: Trip) -> String:
	var parts: Array[String] = [L10n.moment(trip.began)]
	if Garage.has(trip.car):
		parts.append(tr(Garage.MODELS[Garage.index_of(trip.car)].name))
	if _shared():
		parts.append(L10n.player("Player %d" % (trip.seat + 1)))
	if trip.race != "" and trip.rank > 0.0:
		parts.append(tr("%s of %d") % [L10n.ordinal(roundi(trip.rank)), roundi(trip.racers)])
		parts.append(L10n.duration(trip.race_time))
	elif trip.race != "":
		parts.append(tr("race not finished"))
	return "  ·  ".join(parts)


## Player 2 has driven too.
func _shared() -> bool:
	return _world.two_players() or not _world.logbook.by_car(1).is_empty()


# ------------------------------------------------------------------ lists and totals

func _list_trips() -> void:
	if _world.logbook.trips.is_empty():
		_say(tr("Nothing yet: a trip is written down here once it is over, if it is longer than %d metres.") % roundi(Logbook.SHORTEST))
		return
	_column.add_child(TripRow.titles())
	var list := _add_scroll()
	list.add_theme_constant_override("separation", 5)
	for trip in _world.logbook.trips:
		var row := TripRow.new(trip, _shared())
		row.pressed.connect(_menu.show_logbook.bind(TRIPS, trip))
		list.add_child(row)


func _add_scroll() -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	scroll.follow_focus = true
	_column.add_child(scroll)
	var room := MarginContainer.new()
	room.add_theme_constant_override("margin_right", SCROLL_BAR)
	room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(room)
	return _add_column(room, 10)


func _show_totals() -> void:
	if _world.logbook.is_empty():
		_say(tr("Nothing yet: a trip counts once it is over, if it is longer than %d metres.") % roundi(Logbook.SHORTEST))
		return
	var list := _add_scroll()
	for seat in 2:
		var total := _world.logbook.total(seat)
		if total.count == 0.0:
			continue
		var title := tr_n("%d trip", "%d trips", roundi(total.count)) % roundi(total.count)
		if _shared():
			title = tr("%s: %s") % [L10n.player("Player %d" % (seat + 1)), title]
		list.add_child(Look.label(title, 24, Look.BLACK, true))
		list.add_child(TripFigures.new(TripFigures.all(total), 5, 22))
		list.add_child(Look.space(2))
		list.add_child(_table_of_cars(seat))
		list.add_child(Look.space(6))
	_column.add_child(_erase_button())


func _table_of_cars(seat: int) -> FigureTable:
	var table := FigureTable.new([tr("Car"), tr("Trips"), tr("Distance"), tr("Time on the move"), tr("Average speed"), tr("Top speed"), tr("L per 100 km")], 1)
	var cars := _world.logbook.by_car(seat)
	for key in cars:
		var total := cars[key]
		table.add_line([
			tr(Garage.MODELS[Garage.index_of(key)].name), L10n.whole(total.count), L10n.distance(total.distance), L10n.hours(total.duration),
			TripFigures.average(total)[1], TripFigures.top(total)[1], L10n.number(total.consumption(), 1),
		])
	return table


## Asks for a second press before erasing everything.
func _erase_button() -> Button:
	var b := Look.button(tr("Erase the logbook"), Callable(), 16, 8)
	b.name = "erase"
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.pressed.connect(func() -> void:
		if b.has_meta("sure"):
			_world.logbook.erase()
			_menu.show_logbook(TOTALS)
		else:
			b.set_meta("sure", true)
			b.text = tr("Press once more to erase all trips and totals"))
	return b


## In each race: the best time of each player, and the car.
func _list_times() -> void:
	var keys := Courses.RACES.map(func(race: Dictionary) -> String: return race.key)
	for key: String in Settings.records:
		if key not in keys:
			keys.append(key)
	var table := FigureTable.new([tr("Race", "column"), tr("Player"), tr("Car"), tr("Length"), tr("Best time")], 3)
	for key: String in keys:
		var race := _world.race.courses.recorded(key)
		if race.is_empty():
			continue
		var length := L10n.distance(race.km * 1000.0)
		var times: Dictionary = Settings.records.get(key, {})
		if times.is_empty():
			table.add_line([race.name, "", "", length, "–"])
		for player: String in times:
			var car: String = times[player][1]
			var car_name := tr(Garage.MODELS[Garage.index_of(car)].name) if Garage.has(car) else ""
			table.add_line([race.name, L10n.player(player), car_name, length, L10n.duration(times[player][0])])
	_add_scroll().add_child(table)
	table.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _say(text: String) -> void:
	_column.add_child(Look.space(20))
	_add_help(_column, text, 18, WIDTH - 60.0)
