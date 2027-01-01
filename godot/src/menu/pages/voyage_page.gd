class_name VoyagePage
extends MenuPage
## The journey to the chalet: the road seen from the side with its stages, then either how it goes, to take it up again, or the car, the
## season and the time of a departure.

const WIDTH := 1080.0

var _column: VBoxContainer
var _hour := 0.0  ## the time it was when the page opened


func _init(menu: Menu) -> void:
	super(menu)
	_darken(0.55)
	_column = _add_panel(WIDTH, 26, 10)
	if _world.voyage.under_way():
		_show_progress()
	else:
		_prepare()


func _clear() -> void:
	for part in _column.get_children():
		_column.remove_child(part)
		part.queue_free()


func _add_title(subtitle: String) -> void:
	_add_header(_column, tr("The journey to the chalet"), [_named("back", Look.button(tr("Back"), _menu.come_back, 18, 10))])
	_add_help(_column, subtitle, 17, WIDTH - 60.0)


func _add_profile(journey: VoyageLog) -> void:
	var profile := VoyageProfile.new(_world, journey)
	profile.custom_minimum_size.y = 236
	_column.add_child(profile)


static func _named(title: String, button: Button) -> Button:
	button.name = title
	return button


# ------------------------------------------------------------------ under way

func _show_progress() -> void:
	var voyage := _world.voyage
	var journey := voyage.journey
	var count := journey.count()
	if count.x == count.y:
		_add_title(tr("Last stage: the chalet is %s km away.") % L10n.number(journey.left(), 0))
	else:
		_add_title(tr("Stage %d of %d. %s is %s km away, the chalet %s km.") % [
			count.x, count.y, Stages.LIST[journey.next].name, L10n.number(journey.left_to_next(), 0), L10n.number(journey.left(), 0)])
	_add_profile(journey)
	_column.add_child(Look.space(2))
	_column.add_child(TripFigures.new(TripFigures.all(journey.trip), 5, 22))
	_column.add_child(Look.space(2))
	var row := _add_row(_column, 10)
	var go := Look.primary(Look.button("", _menu.resume_voyage, 20, 10), 10)
	if voyage.driving() and not _menu.at_home:
		go.text = tr("Back to the road")
	else:
		go.text = tr("Take the journey up again: %s") % journey.here
	first = _named("resume", go)
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(go)
	_add_notebook(row)
	row.add_child(_named("again", Look.button(tr("Start again from the beginning"), _start_again, 18, 10)))


## The pictures taken on the way; not before there is something in it.
func _add_notebook(row: HBoxContainer) -> void:
	var voyage := _world.voyage
	if not voyage.under_way() and voyage.past.is_empty():
		return
	var count := voyage.journey.photos.size() if voyage.under_way() else 0
	var text := tr("Travel notebook") if count == 0 else L10n.plural("Travel notebook: %d picture", "Travel notebook: %d pictures", count) % count
	row.add_child(_named("notebook", Look.button(text, _menu.show_page.bind("notebook"), 18, 10)))


func _start_again() -> void:
	_clear()
	_prepare()
	first.grab_focus.call_deferred()


# ------------------------------------------------------------------ a departure

func _prepare() -> void:
	var km := _world.placement.departure_km()
	var plan := VoyageLog.new()
	plan.start_km = km
	plan.km = km
	plan.from = _world.place_name_at(_world.points[roundi(km * 1000.0 / float(_world.route.step))])
	plan.next = Stages.after(km)
	var words := tr("%d km from %s, in %d stages. Stop wherever you like: the journey waits for you, even if you quit the game.")
	_add_title(words % [roundi(plan.left()), plan.from, plan.count().y])
	_add_profile(plan)
	_add_choices()
	_tell_the_last_one()
	var row := _add_row(_column, 10)
	var go := Look.primary(Look.button(tr("Leave for the chalet"), _leave, 20, 10), 10)
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	first = _named("go", go)
	row.add_child(go)
	_add_notebook(row)
	if _world.voyage.under_way():
		var kept := not _world.voyage.journey.photos.is_empty()
		var warning := tr("The journey under way stops there; its pictures stay in the notebook.") if kept else tr("The journey under way will be forgotten.")
		_add_help(_column, warning, 15)


func _add_choices() -> void:
	Settings.note_time(_world.day_cycle.hour)
	_hour = Settings.value("hour")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	_column.add_child(grid)
	var cars := Garage.MODELS
	for choice: ChoiceRow in [
		ChoiceRow.new(tr("Car"), "car", cars.map(func(car: Dictionary) -> String: return car.key), cars.map(func(car: Dictionary) -> String: return car.name)),
		ChoiceRow.new(tr("Season"), "season", range(Settings.SEASONS.size()), ChoiceRow.column(Settings.SEASONS, 0)),
		ChoiceRow.new(tr("Time of the departure"), "hour", ChoiceRow.column(PreparePage.HOURS, 1), ChoiceRow.column(PreparePage.HOURS, 0)),
		ChoiceRow.new(tr("Weather"), "weather", range(Settings.WEATHERS.size()), Settings.WEATHERS),
	]:
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(choice)


static func _nearest_departure(hour: float) -> float:
	var nearest: float = PreparePage.HOURS[0][1]
	for choice in PreparePage.HOURS:
		if absf(choice[1] - hour) < absf(nearest - hour):
			nearest = choice[1]
	return nearest


func _tell_the_last_one() -> void:
	if _world.voyage.past.is_empty():
		return
	var trip := _world.voyage.past[0].trip
	_add_help(_column, tr("The last time: %s  ·  %s  ·  %s") % [L10n.moment(trip.began), L10n.distance(trip.distance), L10n.hours(trip.duration)], 15)


## Someone who plays at the time it is in the valley keeps it, unless they chose another one here.
func _leave() -> void:
	if not _world.day_cycle.is_live() or Settings.value("hour") != _hour:
		_world.day_cycle.adjust(_nearest_departure(Settings.value("hour")))
	_menu.leave_for_the_chalet()
