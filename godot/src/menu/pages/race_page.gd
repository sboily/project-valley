class_name RacePage
extends MenuPage
## Choose the race and the opponents, then go.

const SHORTEST := 1.5  ## a race between two villages must be at least this long (km)

var _rows := {}  ## key of the race -> RaceRow
var _custom: Array[Control] = []  ## start and finish, for the race one makes up
var _detail := Look.label("", 16, Look.GREY)
var _go: Button


func _init(menu: Menu) -> void:
	super(menu)
	_darken()
	var column := _add_panel(1010, 22)
	_add_header(column, tr("Race"), [Look.button(tr("Overall standings"), menu.show_page.bind("standings")), Look.button(tr("Back"), menu.come_back)])
	var halves := _add_row(column, 18)
	_add_races(_add_column(halves, 5))
	_add_conditions(_add_column(halves, 5))
	_detail.name = "detail"
	column.add_child(_detail)
	_go = Look.green(Look.button("", func() -> void: menu.start_race(Settings.value("race_id")), 22))
	_go.name = "start"
	column.add_child(_go)
	first = _rows[Settings.value("race_id")]
	Settings.change.connect(_show_choice)


func _ready() -> void:
	_show_choice()


func _add_races(column: VBoxContainer) -> void:
	column.custom_minimum_size.x = 470
	for race: Dictionary in Courses.RACES:
		var row := RaceRow.new(race)
		row.pressed.connect(func() -> void: Settings.adjust("race_id", race.key))
		_rows[race.key] = row
		column.add_child(row)


func _add_conditions(column: VBoxContainer) -> void:
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var villages: Array = _world.race.courses.places().map(func(place: Dictionary) -> String: return place.name)
	_custom = [ChoiceRow.new(tr("Start point"), "custom_from", villages, villages), ChoiceRow.new(tr("Finish"), "custom_to", villages, villages)]
	for row in _custom:
		column.add_child(row)
	var numbers := range(1, Opponents.RIVALS.size() + 1)
	column.add_child(ChoiceRow.new(tr("Opponents"), "opponents", numbers, numbers.map(func(n: int) -> String: return str(n))))
	var levels := Opponents.LEVELS.map(func(level: Dictionary) -> String: return level.name)
	column.add_child(ChoiceRow.new(tr("Their level"), "level", range(levels.size()), levels))
	column.add_child(ChoiceRow.new(tr("They wait for you"), "opponents_wait", [false, true], ChoiceRow.NO_YES))
	column.add_child(ChoiceRow.new(tr("Traffic"), "race_traffic", [false, true], [tr("Road closed"), tr("Yes")]))
	for j in _world.players:
		var whose := ", %s" % L10n.player(j.saved_name()).to_lower() if _world.two_players() else ""
		column.add_child(ChoiceRow.new(tr("Driving") + whose, Settings.key_of("assisted", j.seat), [false, true], ChoiceRow.DRIVING))
	_add_help(column, tr("Assisted driving, for a child: the car stays on the road and brakes before bends. Accelerating is enough; left and right move it across the road."), 14, 440)


## Marks the chosen race, and says whether it can start.
func _show_choice() -> void:
	var chosen: String = Settings.value("race_id")
	for row in _custom:
		row.visible = chosen == Courses.CUSTOM
	for key: String in _rows:
		var row: RaceRow = _rows[key]
		var course := _world.race.courses.describe(key)
		row.display(course.km, course.open, key == chosen)
		if key == chosen:
			_detail.text = _description(course)
			_go.disabled = course.km < SHORTEST or not course.open
			_go.text = tr("Choose two different villages") if course.km < SHORTEST else tr("To the start!") if course.open else tr("Scenery not downloaded")
			if _go.is_inside_tree():
				_go.focus_neighbor_top = _go.get_path_to(row)  # with a gamepad, the way back to the list


## Length, climb and best times.
func _description(course: Dictionary) -> String:
	var text := "%s km" % L10n.number(course.km, 1)
	if _world.race.courses.missing_branch(course.choice) != "":
		return text + tr(": this road is a download of its own, on the page Scenery of the menu")
	if absi(course.climb) > 20:
		text += tr(", %d m %s") % [absi(course.climb), tr("higher at the finish") if course.climb > 0 else tr("lower at the finish")]
	var records: Dictionary = Settings.records.get(course.key, {})
	for j in _world.players:
		if records.has(j.saved_name()):
			var time := L10n.duration(records[j.saved_name()][0])
			text += ", " + (tr("%s's best: %s") % [L10n.player(j.saved_name()).to_lower(), time] if _world.two_players() else tr("best: %s") % time)
	return text


## A race of the list: its name and its length.
class RaceRow extends Button:
	var race: Dictionary  ## an entry of Courses.RACES
	var _chosen := false
	var _name := Look.label("", 18, Look.BLACK, true)
	var _length := Look.label("", 18, Look.BLACK)

	func _init(race_: Dictionary) -> void:
		race = race_
		name = "race_" + race.key
		custom_minimum_size.y = 42
		Look.style(self, 18, 8)
		var row := Look.fill_with_row(self, 14)
		_name.text = race.name
		_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for label: Label in [_name, _length]:
			label.size_flags_vertical = Control.SIZE_EXPAND_FILL
			row.add_child(label)
		focus_entered.connect(_tint)
		focus_exited.connect(_tint)

	func display(km: float, open: bool, chosen: bool) -> void:
		_length.text = "%s km" % L10n.number(km, 1) if km < 99.5 else "%d km" % roundi(km)
		for label: Label in [_name, _length]:
			label.modulate.a = 1.0 if open else 0.4
		_chosen = chosen
		_tint()

	## White on green for the chosen one, except when the yellow of the selection covers it.
	func _tint() -> void:
		add_theme_stylebox_override("normal", Look.plate(Look.GREEN if _chosen else Look.WHITE, Look.BLACK, 8))
		for label: Label in [_name, _length]:
			label.add_theme_color_override("font_color", Look.WHITE if _chosen and not has_focus() else Look.BLACK)
