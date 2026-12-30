class_name SceneryPage
extends MenuPage
## The scenery to download, stretch by stretch: shown at the first start (boot.gd), then from the menu.

signal left  ## "Drive" or "Back"
signal restart  ## an update has arrived: the game is to start again to use it

const TEXT_WIDTH := 800.0

var _first_start: bool  ## nothing is installed yet: there is no landscape behind the page, nor a menu
var _rows: Array[PackRow] = []
var _column: VBoxContainer
var _detail: Label
var _all: Button
var _leave: Button
var _version: Label


func _init(first_start: bool) -> void:
	super()
	_first_start = first_start
	theme = Look.theme()
	if not first_start:
		_darken()
	_column = _add_panel(860, 24, 8)
	_version = _add_version()
	Packs.change.connect(_build)
	_build()


## The page is rebuilt when the list or the queue changes; the button that was selected stays selected.
func _build() -> void:
	var selected := ""
	for b in _column.find_children("*", "Button", true, false):
		if b.has_focus():
			selected = b.name
	for part in _column.get_children():
		_column.remove_child(part)
		part.queue_free()
	_column.add_child(Look.label(tr("Scenery of the route"), 28, Look.BLACK, true))
	var explanation := tr("The road is closed where its scenery is missing. What you download joins the game while you play.")
	if _first_start:
		explanation = tr("The mountains, the villages and the road are downloaded separately, stretch by stretch. You can drive as soon as the first one is there; the others join the game while you play.")
	_add_help(_column, explanation, 16, TEXT_WIDTH)
	_add_packs()
	_detail = _add_help(_column, "", 16, TEXT_WIDTH)
	_detail.name = "detail"
	_detail.add_theme_color_override("font_color", Look.BLACK)
	_detail.custom_minimum_size.y = 24
	_add_buttons()
	_show_state()
	first = _column.find_child(selected, true, false) if selected else null
	if first == null or (first as Button).disabled or not first.visible:
		first = _all if _all.visible else _leave
	if is_visible_in_tree():
		first.grab_focus.call_deferred()


func _add_packs() -> void:
	_rows.clear()
	if Packs.list.is_empty():
		return
	_rows.append(PackRow.new("base", tr("Cars, sounds and distant mountains (always needed)"), "", Packs.BASE))
	for pack: Dictionary in Packs.sections():
		_rows.append(PackRow.new(pack.key, pack.title, tr("km %d to %d") % [pack.get("from", 0), pack.get("to", 0)], [pack.key]))
	for pack: Dictionary in Packs.extras():
		_rows.append(PackRow.new(pack.key, _title(pack), tr("%d km, side road") % pack.length if pack.has("length") else "", [pack.key]))
	for row in _rows:
		_column.add_child(row)


static func _title(pack: Dictionary) -> String:
	var titles := {Radio.PACK: "Stations of the car radio", "galibier": "Climb of the Col du Galibier"}
	return TranslationServer.translate(titles.get(pack.key, str(pack.title)))


func _add_buttons() -> void:
	var row := _add_row(_column, 10)
	_all = Look.button("", _on_all)
	_all.name = "all"
	_leave = Look.button(tr("Drive") if _first_start else tr("Back"), left.emit)
	_leave.name = "leave"
	for b: Button in [_all, _leave]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	if _first_start:
		var quit := Look.button(tr("Quit the game"), func() -> void: get_tree().quit())
		quit.name = "quit"
		row.add_child(quit)


func _process(_delta: float) -> void:
	if is_visible_in_tree() and Packs.job:
		_show_state()


func _show_state() -> void:
	_version.text = _version_text()
	for row in _rows:
		row.show_state()
	var stopped := Packs.error != ""
	var to_come := _next_ones()
	_all.visible = stopped or Packs.busy() or Packs.to_restart() or not to_come.is_empty() or Packs.list.is_empty()
	_all.disabled = Packs.list.is_empty() and not stopped
	if stopped or not Packs.busy():
		Look.green(_all)
	else:
		Look.dress(_all, Look.THEME_MARGIN)
	_all.add_theme_color_override("font_color", Look.BLACK if Packs.busy() else Look.WHITE)
	if stopped:
		_all.text = tr("Try again")
	elif Packs.busy():
		_all.text = tr("Pause the download")
	elif Packs.to_restart():
		_all.text = tr("Restart the game")
	else:
		var offer := tr("Download everything, %s") if Packs.outdated().is_empty() else tr("Update, %s")
		_all.text = offer % PackRow.bytes(Packs.remaining(to_come))
	_leave.disabled = _first_start and not Packs.playable()
	_detail.text = _situation()


## What the main button downloads: the updates of what is installed, and only then the rest.
static func _next_ones() -> Array:
	var outdated := Packs.outdated()
	return Packs.missing() if outdated.is_empty() else outdated


func _situation() -> String:
	if Packs.error != "":
		return tr("Download stopped. %s") % Packs.error
	if Packs.list.is_empty():
		return tr("Reading the list of the scenery…")
	if Packs.busy():
		var remaining := Packs.remaining(_queued())
		var speed := Packs.job.speed if Packs.job else 0.0
		var pace := tr(", at %s per second, about %s") % [PackRow.bytes(int(speed)), _duration(remaining / speed)] if speed > 1000.0 else ""
		return tr("Still to download: %s") % PackRow.bytes(remaining) + pace
	if Packs.to_restart():
		return tr("The new version of the scenery is ready: the game has to restart to use it.")
	if Packs.missing().is_empty():
		return tr("Everything is installed.")
	return tr("Free space on this disk: %s.") % PackRow.bytes(DirAccess.open(Packs.folder).get_space_left())


static func _queued() -> Array:
	var keys := Packs.list.map(func(pack: Dictionary) -> String: return pack.key)
	return keys.filter(func(key: String) -> bool: return Packs.state_of(key) in [Packs.BUSY, Packs.WAITING])


func _on_all() -> void:
	if Packs.error != "":
		Packs.retry()
	elif Packs.busy():
		Packs.cancel(_queued())
	elif Packs.to_restart():
		restart.emit()
	else:
		Packs.fetch(_next_ones())


static func _duration(s: float) -> String:
	return L10n.text("%d min") % ceili(s / 60.0) if s > 90.0 else L10n.text("%d s") % ceili(s)
