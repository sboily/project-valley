class_name RacePage
extends MenuPage
## Choose the race, what makes someone win, and the opponents, then go.

const SHORTEST := 1.5  ## a race between two villages must be at least this long (km)

var _rows := {}  ## key of the race -> RaceRow
var _custom: Array[Control] = []  ## start and finish, for the race one makes up
var _by_kind := {}  ## row of settings -> the kinds of race that it concerns, see race_rules.gd
var _detail := Look.label("", 16, Look.MUTED)
var _go: Button


func _init(menu: Menu) -> void:
	super(menu)
	_darken()
	var column := _add_panel(1010, 18, 8)
	_add_header(column, tr("Race"), [Look.button(tr("Overall standings"), menu.show_page.bind("standings")), Look.button(tr("Back"), menu.come_back)])
	var halves := _add_row(column, 18)
	_add_races(_add_column(halves, 5))
	_add_conditions(_add_column(halves, 5))
	_detail.name = "detail"
	column.add_child(_detail)
	_go = Look.primary(Look.button("", _start, 22))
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
	column.add_child(ChoiceRow.new(tr("Kind of race"), "race_kind", range(RaceRules.NAMES.size()), RaceRules.NAMES))
	_add_numbers(column, tr("Opponents"), "opponents", range(1, Opponents.MOST + 1), [RaceRules.USUAL])
	_add_numbers(column, tr("Cars at the start"), "race_cars", Elimination.CARS, [RaceRules.ELIMINATION])
	_add_numbers(column, tr("Out at each checkpoint"), "race_cars_out", Elimination.CARS_OUT, [RaceRules.ELIMINATION])
	var levels := Opponents.LEVELS.map(func(level: Dictionary) -> String: return level.name)
	var against_someone := [RaceRules.USUAL, RaceRules.ELIMINATION]
	_add_for(column, ChoiceRow.new(tr("Their level"), "level", range(levels.size()), levels), against_someone)
	var paces := Settings.OPPONENTS_PACES
	_add_for(column, ChoiceRow.new(tr("Their pace"), "opponents_pace", range(paces.size()), paces), against_someone)
	var difficulty := ChoiceRow.new(tr("Difficulty"), "level", range(levels.size()), levels)
	difficulty.name = "choice_difficulty"
	_add_for(column, difficulty, [RaceRules.CLOCK])
	column.add_child(ChoiceRow.new(tr("Traffic"), "race_traffic", [false, true], [tr("Road closed"), tr("Yes")]))
	for j in _world.players:
		var whose := ", %s" % L10n.player(j.saved_name()).to_lower() if _world.two_players() else ""
		column.add_child(ChoiceRow.new(tr("Driving") + whose, Settings.key_of("assisted", j.seat), [false, true], ChoiceRow.DRIVING))
	_add_help(column, tr("Assisted driving, for a child: the car stays on the road and brakes before bends. Accelerating is enough; left and right move it across the road."), 14, 440)


func _add_numbers(column: VBoxContainer, title: String, key: String, numbers: Array, kinds: Array) -> void:
	_add_for(column, ChoiceRow.new(title, key, numbers, numbers.map(func(n: int) -> String: return str(n))), kinds)


## A row that only shows for these kinds of race.
func _add_for(column: VBoxContainer, row: ChoiceRow, kinds: Array) -> void:
	_by_kind[row] = kinds
	column.add_child(row)


## Marks the chosen race, and says whether it can start.
func _show_choice() -> void:
	var chosen: String = Settings.value("race_id")
	var kind: int = Settings.value("race_kind")
	for row: ChoiceRow in _by_kind:
		row.visible = kind in _by_kind[row]
	for row in _custom:
		row.visible = chosen == Courses.CUSTOM
	for key: String in _rows:
		var row: RaceRow = _rows[key]
		var course := _world.race.courses.describe(key)
		row.display(course.km, course.open, key == chosen)
		if key == chosen:
			_detail.text = _description(course)
			if course.open and kind != RaceRules.USUAL:
				_detail.text += "  ·  " + RaceRules.outline(kind, course.km)
			_go.disabled = course.km < SHORTEST
			_go.text = tr("Choose two different villages") if course.km < SHORTEST else tr("To the start!") if course.open else tr("Download its scenery")
			if _go.is_inside_tree():
				_go.focus_neighbor_top = _go.get_path_to(row)  # with a gamepad, the way back to the list


## Off to the race, or to the page that downloads what it lacks.
func _start() -> void:
	var chosen: String = Settings.value("race_id")
	if _world.race.courses.describe(chosen).open:
		_menu.start_race(chosen)
	else:
		_menu.show_page("scenery")


## Length, climb and best times.
func _description(course: Dictionary) -> String:
	var text := "%s km" % L10n.number(course.km, 1)
	if _world.race.courses.missing_branch(course.choice) != "":
		return text + tr(": this road is a download of its own, on the page Scenery of the menu")
	if absi(course.climb) > 20:
		text += tr(", %d m %s") % [absi(course.climb), tr("higher at the finish") if course.climb > 0 else tr("lower at the finish")]
	var records: Dictionary = Settings.records.get(RaceRules.record_key(course.key, Settings.value("race_kind")), {})
	for j in _world.players:
		if records.has(j.saved_name()):
			var time := L10n.duration(records[j.saved_name()][0])
			text += ", " + (tr("%s's best: %s") % [L10n.player(j.saved_name()).to_lower(), time] if _world.two_players() else tr("best: %s") % time)
	return text


## A race of the list: its name and its length.
class RaceRow extends Button:
	var race: Dictionary  ## an entry of Courses.RACES
	var _name := Look.label("", 18, Look.TEXT, true)
	var _length := Look.label("", 18, Look.TEXT)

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

	func display(km: float, open: bool, chosen: bool) -> void:
		_length.text = "%s km" % L10n.number(km, 1) if km < 99.5 else "%d km" % roundi(km)
		if not open:
			_length.text = tr("to download")
		var tint := Look.ACCENT if chosen else Look.TEXT
		for label: Label in [_name, _length]:
			label.modulate.a = 1.0 if open else 0.55
			label.add_theme_color_override("font_color", tint)
		add_theme_stylebox_override("normal", Look.surface(Color(Look.ACCENT, 0.13) if chosen else Look.ROW, 8))
