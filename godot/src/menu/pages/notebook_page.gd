class_name NotebookPage
extends MenuPage
## The notebook of the journeys to the chalet: the pictures taken on the way, then when one left, in which car, and the hour at each stage. The
## arrows turn the pages, from the journey under way to the oldest one that is kept.

const WIDTH := 1160.0
const HEIGHT := 640.0
const LEFT := 290.0  ## width of what is written (px)
const GLUED := Vector2(776, 524)  ## room for the pictures (px)
const GAP := 16.0  ## between them (px)
const WIDEST := 560.0  ## of a picture (px)
const TILTS: Array[float] = [-0.030, 0.018, -0.012, 0.026, -0.020, 0.012, -0.024]  ## as if they had been glued by hand (rad)
const PAPER := Color("efe9dc")
const INK := Color("2b3542")
const PENCIL := Color("66727e")
const RULE := Color(0.35, 0.42, 0.5, 0.20)
const RED := Color("b3392c")

var number := 0  ## of the journey in _journeys()
var _sheet: Control  ## the page itself, made anew when it is turned
var _shade: Button  ## behind the picture that is looked at, if there is one
var _glued: Button  ## where this picture was


func _init(menu: Menu) -> void:
	super(menu)
	_darken(0.6)
	_open(0)


## The one under way first, then the others, from the last one.
func _journeys() -> Array[VoyageLog]:
	var all: Array[VoyageLog] = []
	if _world.voyage.under_way():
		all.append(_world.voyage.journey)
	all.append_array(_world.voyage.past)
	return all


func _turn(pages: int) -> void:
	var back := first and first.has_focus() and first.name == "older"
	_open(clampi(number + pages, 0, maxi(_journeys().size() - 1, 0)))
	(_sheet.find_child("older" if back else "newer", true, false) as Button).grab_focus.call_deferred()


func _open(which: int) -> void:
	number = which
	if _sheet:
		_sheet.queue_free()
	var panel := PanelContainer.new()
	var paper := Look.surface(PAPER, 30, 6)
	paper.shadow_color = Color(0, 0, 0, 0.5)
	paper.shadow_size = 22
	panel.add_theme_stylebox_override("panel", paper)
	panel.custom_minimum_size = Vector2(WIDTH, HEIGHT)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(panel)
	_sheet = panel
	var column := _add_column(panel, 12)
	_add_buttons(column)
	var all := _journeys()
	if all.is_empty():
		column.add_child(Look.label(tr("Nothing yet: the first pages are written on the way to the chalet."), 20, INK))
		return
	var halves := _add_row(column, 34)
	halves.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_write(halves, all[number])
	_glue(halves, all[number])


func _add_buttons(column: VBoxContainer) -> void:
	var header := _add_row(column, 8)
	var title := Look.label(tr("Travel notebook"), 30, INK, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var last := _journeys().size() - 1
	for turning: Array in [["newer", tr("More recent"), -1, number > 0], ["older", tr("Older"), 1, number < last]]:
		var button := _add_button(header, turning[0], turning[1], _turn.bind(turning[2]))
		button.disabled = not turning[3]
		button.visible = last > 0
	if PhotoAlbum.exists():
		_add_button(header, "folder", tr("Open the folder of the pictures"), PhotoAlbum.open)
	first = _add_button(header, "back", tr("Back"), _menu.come_back)


func _add_button(row: HBoxContainer, title: String, text: String, action: Callable) -> Button:
	var button := Look.button(text, action, 17, 10)
	button.name = title
	for state: Array in [["normal", 0.08], ["hover", 0.18], ["pressed", 0.28], ["disabled", 0.03]]:
		button.add_theme_stylebox_override(state[0], Look.surface(Color(INK, state[1]), 10))
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, INK)
	button.add_theme_color_override("font_disabled_color", Color(INK, 0.3))
	var outline := Look.focus_box()
	outline.bg_color = Color.TRANSPARENT
	outline.border_color = RED
	button.add_theme_stylebox_override("focus", outline)
	row.add_child(button)
	return button


# ------------------------------------------------------------------ the left page: what is written

func _write(halves: HBoxContainer, journey: VoyageLog) -> void:
	var column := _add_column(halves, 6)
	column.custom_minimum_size.x = LEFT
	var day := L10n.moment(journey.trip.began)
	column.add_child(Look.label(day if day != "" else tr("The journey to the chalet"), 16, RED, true))
	var route := Look.label("%s  →  %s" % [journey.from, ChaletSite.NAME], 23, INK, true)
	route.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(route)
	column.add_child(Look.label("%s  ·  %s" % [L10n.distance(journey.trip.distance), L10n.hours(journey.trip.duration)], 17, PENCIL))
	if Garage.has(journey.trip.car):
		column.add_child(Look.label(tr(Garage.MODELS[Garage.index_of(journey.trip.car)].name), 17, PENCIL))
	column.add_child(Look.space(8))
	for stage in range(Stages.after(journey.start_km), Stages.LIST.size()):
		_write_stage(column, journey, stage)


## Its hour if it is behind, otherwise it is still pale.
func _write_stage(column: VBoxContainer, journey: VoyageLog, stage: int) -> void:
	var moments := journey.passed.filter(func(moment: Dictionary) -> bool: return moment.stage == stage)
	var row := _add_row(column, 10)
	row.custom_minimum_size.y = 33
	row.draw.connect(func() -> void: row.draw_line(Vector2(0, row.size.y), row.size, RULE, 1.0))
	var tint := INK if not moments.is_empty() else Color(PENCIL, 0.55)
	var place := Look.label(Stages.LIST[stage].name, 17, tint, not moments.is_empty())
	place.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	place.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(place)
	row.add_child(Look.label(L10n.clock(moments[0].hour) if not moments.is_empty() else "…", 17, tint))


# ------------------------------------------------------------------ the right page: what is glued

func _glue(halves: HBoxContainer, journey: VoyageLog) -> void:
	var area := Control.new()
	area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	halves.add_child(area)
	if journey.photos.is_empty():
		var words := Look.label(tr("No picture yet. On the way, stop at the blue signs with a camera: the whole family gets out."), 18, PENCIL)
		words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		words.set_anchors_preset(Control.PRESET_FULL_RECT)
		words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		area.add_child(words)
		return
	var count := journey.photos.size()
	var columns := _columns_for(count)
	var width := _width_in(columns, count)
	var step := Vector2(width, Polaroid.height_of(width)) + Vector2.ONE * GAP
	var rows := ceili(float(count) / columns)
	for k in count:
		var photo := journey.photos[k]
		var in_row := mini(columns, count - k / columns * columns)
		var corner := (GLUED - step * Vector2(in_row, rows) + Vector2.ONE * GAP) / 2.0
		var card := Polaroid.new(photo, PhotoAlbum.picture(photo.file, roundi(width * 2.0)), width)
		card.position = corner + step * Vector2(k % columns, k / columns)
		card.rotation = TILTS[k % TILTS.size()]
		area.add_child(card)
		card.add_child(_cover(card))


## As many as it takes for the pictures to be as large as possible.
static func _columns_for(count: int) -> int:
	var best := 1
	for columns in range(2, count + 1):
		if _width_in(columns, count) > _width_in(best, count):
			best = columns
	return best


static func _width_in(columns: int, count: int) -> float:
	var rows := ceili(float(count) / columns)
	var across := (GLUED.x - GAP * (columns - 1)) / columns
	var down := (GLUED.y - GAP * (rows - 1)) / rows / Polaroid.height_of(1.0)
	return minf(minf(across, down), WIDEST)


## To look at a picture more closely, with the mouse or from the keyboard.
func _cover(card: Polaroid) -> Button:
	var button := Button.new()
	button.name = "photo"
	button.flat = true
	button.set_anchors_preset(Control.PRESET_FULL_RECT)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var outline := Look.focus_box()
	outline.bg_color = Color.TRANSPARENT
	outline.border_color = RED
	outline.set_expand_margin_all(3)
	button.add_theme_stylebox_override("focus", outline)
	button.pressed.connect(_enlarge.bind(card.photo, button))
	return button


func _enlarge(photo: Dictionary, from: Button) -> void:
	var shade := Button.new()
	shade.name = "large"
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	for state: String in ["normal", "hover", "pressed", "focus"]:
		shade.add_theme_stylebox_override(state, Look.surface(Color(0, 0, 0, 0.72), 0, 0))
	add_child(shade)
	var large := Polaroid.new(photo, PhotoAlbum.picture(photo.file), minf(size.x - 80.0, (size.y - 60.0) / Polaroid.height_of(1.0)))
	shade.add_child(large)
	large.position = (size - large.size) / 2.0
	shade.pressed.connect(put_back)
	shade.grab_focus.call_deferred()
	_shade = shade
	_glued = from


## The picture that is looked at goes back to its place. False if there is none.
func put_back() -> bool:
	if _shade == null:
		return false
	_shade.queue_free()
	_shade = null
	_glued.grab_focus()
	return true
