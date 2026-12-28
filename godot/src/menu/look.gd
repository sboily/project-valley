class_name Look
extends RefCounted
## The look of the menus, after French road signs: white panels with a black border, the green of main directions, and
## the yellow of detours for the selected item. Shared by the menu, the map, the race pages and the scenery page.

const GREEN := Color("00683c")
const WHITE := Color("f3f3ee")
const BLACK := Color("15171a")
const YELLOW := Color("ffc800")
const RED := Color("c1121f")
const GREY := Color("5b6068")
const NIGHT := Color("1d2126")  ## background of the waiting screens
const THEME_MARGIN := 12
const FONT := preload("res://fonts/Overpass.ttf")

static var _bold_ones := {}


## The font of the road signs, bold; weight from 100 to 900.
static func bold(weight := 750) -> FontVariation:
	if not _bold_ones.has(weight):
		var f := FontVariation.new()
		f.base_font = FONT
		f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
		_bold_ones[weight] = f
	return _bold_ones[weight]


## Road sign background: rounded plate with a border.
static func plate(background: Color, seam: Color, margin: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = background
	s.border_color = seam
	s.set_border_width_all(2)
	s.set_corner_radius_all(6)
	s.set_expand_margin_all(0)
	s.set_content_margin_all(margin)
	return s


static func theme() -> Theme:
	var t := Theme.new()
	t.default_font = FONT
	t.default_font_size = 18
	t.set_stylebox("normal", "Button", plate(WHITE, BLACK, 12))
	t.set_stylebox("hover", "Button", plate(Color("ffe48a"), BLACK, 12))
	t.set_stylebox("pressed", "Button", plate(YELLOW, BLACK, 12))
	t.set_stylebox("focus", "Button", plate(YELLOW, BLACK, 12))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(c, "Button", BLACK)
	return t


static func button(text: String, action: Callable, font_size := 20, margin := THEME_MARGIN) -> Button:
	var b := Button.new()
	b.text = text
	style(b, font_size, margin)
	if action.is_valid():
		b.pressed.connect(action)
	return b


static func style(b: Button, font_size: int, margin: int) -> void:
	b.add_theme_font_override("font", bold())
	b.add_theme_font_size_override("font_size", font_size)
	if margin != THEME_MARGIN:
		dress(b, margin)


## Gives a button a different margin from the theme's.
static func dress(b: Button, margin: int) -> void:
	for x: Array in [["normal", WHITE], ["hover", Color("ffe48a")], ["pressed", YELLOW], ["focus", YELLOW]]:
		b.add_theme_stylebox_override(x[0], plate(x[1], BLACK, margin))


## The button of the main action of a page.
static func green(b: Button, margin := THEME_MARGIN) -> Button:
	b.add_theme_stylebox_override("normal", plate(GREEN, WHITE, margin))
	b.add_theme_color_override("font_color", WHITE)
	return b


## Marks a button as the chosen one of a group: coloured even under the mouse.
static func mark(b: Button, tint: Color, border: Color, margin := THEME_MARGIN) -> void:
	for state: String in ["normal", "hover"]:
		b.add_theme_stylebox_override(state, plate(tint, border, margin))
	b.add_theme_color_override("font_color", WHITE)
	b.add_theme_color_override("font_hover_color", WHITE)


## A row that covers a button, to put several texts on it; the mouse goes through.
static func fill_with_row(b: Button, side_margin: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = side_margin
	row.offset_right = -side_margin
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row)
	return row


static func label(t: String, font_size: int, c: Color, in_bold := false) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", c)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if in_bold:
		l.add_theme_font_override("font", bold())
	return l


## White text over the landscape, on a dark background that keeps it readable.
static func caption(t: String, font_size: int) -> Label:
	var l := label(t, font_size, Color(WHITE, 0.85))
	var background := StyleBoxFlat.new()
	background.bg_color = Color(0.06, 0.07, 0.08, 0.7)
	background.set_content_margin_all(5)
	l.add_theme_stylebox_override("normal", background)
	return l


static func space(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = h
	return c


static func gauge() -> ProgressBar:
	var g := ProgressBar.new()
	g.show_percentage = false
	g.custom_minimum_size.y = 10
	var background := StyleBoxFlat.new()
	background.bg_color = Color("3a4048")
	g.add_theme_stylebox_override("background", background)
	var fill := StyleBoxFlat.new()
	fill.bg_color = YELLOW
	g.add_theme_stylebox_override("fill", fill)
	return g
