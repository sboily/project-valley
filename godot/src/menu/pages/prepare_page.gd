class_name PreparePage
extends MenuPage
## The second page of the first start: the car, the season and the time of the departure, while the scenery comes.

signal ready_to_go
signal other_journey
signal restart  ## an update has arrived: the game is to start again to use it

const HOURS: Array[Array] = [["Early morning, 7:00", 7.0], ["Morning, 9:00", 9.0], ["Noon", 12.0], ["Afternoon, 16:00", 16.0], ["Evening, 19:00", 19.0], ["Night, 22:30", 22.5]]
const LOWER := 50  ## by how much the pictures of the cars are cut (pixels)

var _bar := DownloadBar.new()
var _go: Button
var _again: Button


func _init() -> void:
	super()
	theme = Look.theme()
	var column := _add_panel(1100, 18, 8)
	var header := _add_row(column, 8)
	var title := Look.label(tr("Getting ready"), 28, Look.TEXT, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	header.add_child(Look.brand())
	var cars := CarChoice.new(0, LOWER)
	column.add_child(cars)
	var row := _add_row(column, 10)
	for choice: ChoiceRow in [
		ChoiceRow.new(tr("Season"), "season", range(Settings.SEASONS.size()), ChoiceRow.column(Settings.SEASONS, 0)),
		ChoiceRow.new(tr("Time of the departure"), "hour", ChoiceRow.column(HOURS, 1), ChoiceRow.column(HOURS, 0)),
	]:
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(choice)
	column.add_child(_bar)
	_add_buttons(column)
	_add_version()
	Packs.change.connect(_show_state)
	Packs.mounted.connect(func(_key: String) -> void: _show_state())
	first = cars.chosen_card()
	_show_state()


func _add_buttons(column: VBoxContainer) -> void:
	var row := _add_row(column, 10)
	_go = Look.primary(Look.button("", _leave, 20, 10), 10)
	_go.name = "go"
	_go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_again = Look.button(tr("Try again"), Packs.retry, 18, 10)
	_again.name = "again"
	var other := Look.button(tr("Another journey"), other_journey.emit, 18, 10)
	other.name = "other"
	var quit := Look.button(tr("Quit the game"), func() -> void: get_tree().quit(), 18, 10)
	quit.name = "quit"
	for b: Button in [_go, _again, other, quit]:
		row.add_child(b)


func _show_state() -> void:
	_bar.show_state()
	var to_restart := Packs.to_restart() and not Packs.playable()
	_go.text = tr("Restart the game") if to_restart else tr("Drive")
	var waiting := not to_restart and not Packs.playable()
	if _go.disabled and not waiting and is_visible_in_tree() and not PlateEditor.typing:
		_go.grab_focus.call_deferred()
	_go.disabled = waiting
	_go.modulate.a = 0.45 if waiting else 1.0
	_again.visible = Packs.error != ""


func _leave() -> void:
	if Packs.playable():
		ready_to_go.emit()
	else:
		restart.emit()
