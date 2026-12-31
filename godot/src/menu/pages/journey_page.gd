class_name JourneyPage
extends MenuPage
## The very first page: where to go. Each journey says what it weighs; the scenery comes while one gets ready.

signal chosen(journey: Dictionary)
signal by_stretch  ## "Choose the stretches one by one"

var _cards: Array[JourneyCard] = []
var _situation: Label
var _again: Button


func _init() -> void:
	super()
	theme = Look.theme()
	var column := _add_panel(1140, 22, 12)
	var header := _add_row(column, 8)
	var title := Look.label(tr("Where shall we go?"), 30, Look.TEXT, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	header.add_child(Look.brand())
	_add_help(column, tr("The real road and its mountains are downloaded once, then stay on this computer. Take the journey you like: the others can join it later, from the menu."), 16, 1080)
	var row := _add_row(column, 14)
	for journey in Journeys.LIST:
		var card := JourneyCard.new(journey)
		card.pressed.connect(func() -> void: chosen.emit(journey))
		_cards.append(card)
		row.add_child(card)
	_situation = _add_help(column, "", 15, 1080)
	_situation.name = "situation"
	_add_buttons(column)
	_add_version()
	Packs.change.connect(_show_state)
	first = _cards[0]
	_show_state()


func _add_buttons(column: VBoxContainer) -> void:
	var row := _add_row(column, 10)
	_again = Look.primary(Look.button(tr("Try again"), Packs.retry, 18, 10), 10)
	_again.name = "again"
	var stretches := Look.button(tr("Choose the stretches one by one"), by_stretch.emit, 18, 10)
	stretches.name = "by_stretch"
	stretches.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var quit := Look.button(tr("Quit the game"), func() -> void: get_tree().quit(), 18, 10)
	quit.name = "quit"
	for b: Button in [_again, stretches, quit]:
		row.add_child(b)


func _show_state() -> void:
	for card in _cards:
		card.show_state()
	_again.visible = Packs.error != ""
	if Packs.error != "":
		_situation.text = Packs.error
	elif Packs.list.is_empty():
		_situation.text = tr("Reading the list of the scenery…")
	else:
		_situation.text = tr("You can drive as soon as the first stretch is there. Free space on this disk: %s.") % PackRow.bytes(Packs.free_space())
	if is_visible_in_tree() and (first as Button).disabled == false and get_viewport().gui_get_focus_owner() == null:
		first.grab_focus.call_deferred()
