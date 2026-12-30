class_name Look
extends RefCounted
## Shared type, colours and controls for the menus, and the lettering and plates of the road signs.

const TEXT := Color("f6f8fb")
const MUTED := Color("b0bfce")
const ACCENT := Color("ffce32")
const PANEL := Color("0d151ff7")
const ROW := Color("ffffff0f")
const HOVER := Color("ffffff21")
const LINE := Color("ffffff26")
const GOOD := Color("7fe2b2")

const GREEN := Color("00683c")
const WHITE := Color("f3f3ee")
const BLACK := Color("15171a")
const YELLOW := Color("ffc800")
const RED := Color("c1121f")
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


## Menu surfaces are separate from the plates used on the road and on the instruments.
static func surface(tint: Color, margin := 0, radius := 4) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = tint
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(margin)
	return s


static func panel(margin: int) -> StyleBoxFlat:
	var s := surface(PANEL, margin, 8)
	s.border_color = LINE
	s.set_border_width_all(1)
	s.shadow_color = Color(0, 0, 0, 0.3)
	s.shadow_size = 12
	return s


static func focus_box() -> StyleBoxFlat:
	var s := surface(Color(ACCENT, 0.1))
	s.border_color = ACCENT
	s.set_border_width_all(2)
	return s


static func theme() -> Theme:
	var t := Theme.new()
	t.default_font = FONT
	t.default_font_size = 18
	t.set_stylebox("normal", "Button", surface(ROW, THEME_MARGIN))
	t.set_stylebox("hover", "Button", surface(HOVER, THEME_MARGIN))
	t.set_stylebox("pressed", "Button", surface(Color(ACCENT, 0.25), THEME_MARGIN))
	t.set_stylebox("disabled", "Button", surface(ROW, THEME_MARGIN))
	t.set_stylebox("focus", "Button", focus_box())
	t.set_constant("h_separation", "Button", 10)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(state, "Button", TEXT)
	t.set_color("font_disabled_color", "Button", MUTED)
	t.set_stylebox("scroll", "VScrollBar", surface(ROW, 4))
	for state: String in ["grabber", "grabber_highlight", "grabber_pressed"]:
		t.set_stylebox(state, "VScrollBar", surface(MUTED if state == "grabber" else ACCENT, 4))
	return t


static func button(text: String, action: Callable, font_size := 20, margin := THEME_MARGIN) -> Button:
	var b := Button.new()
	b.text = text
	style(b, font_size, margin)
	if action.is_valid():
		b.pressed.connect(action)
	return b


static func style(b: Button, font_size: int, margin: int) -> void:
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", bold())
	b.add_theme_font_size_override("font_size", font_size)
	if margin != THEME_MARGIN:
		b.add_theme_stylebox_override("normal", surface(ROW, margin))
		b.add_theme_stylebox_override("hover", surface(HOVER, margin))
		b.add_theme_stylebox_override("pressed", surface(Color(ACCENT, 0.25), margin))
		b.add_theme_stylebox_override("disabled", surface(ROW, margin))


## Solid yellow for starting or resuming a drive. A separate outline keeps keyboard focus visible.
static func primary(b: Button, margin := THEME_MARGIN) -> Button:
	b.add_theme_stylebox_override("normal", surface(ACCENT, margin))
	b.add_theme_stylebox_override("hover", surface(ACCENT.lightened(0.25), margin))
	b.add_theme_stylebox_override("pressed", surface(ACCENT.darkened(0.15), margin))
	var outline := focus_box()
	outline.bg_color = Color.TRANSPARENT
	outline.border_color = TEXT
	outline.set_expand_margin_all(3)
	b.add_theme_stylebox_override("focus", outline)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(state, BLACK)
	return b


## A selected tab stays marked when the focus moves to its contents.
static func mark(b: Button, tint := ACCENT, margin := THEME_MARGIN) -> void:
	for state: String in ["normal", "hover"]:
		var s := surface(Color(tint, 0.13 if state == "normal" else 0.22), margin, 2)
		s.border_color = tint
		s.border_width_bottom = 3
		b.add_theme_stylebox_override(state, s)
	if tint == ACCENT:
		for state: String in ["font_color", "font_hover_color", "font_focus_color", "icon_normal_color", "icon_focus_color", "icon_hover_color"]:
			b.add_theme_color_override(state, ACCENT)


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


static func space(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = h
	return c


## Two peaks beside the name. On the home screen the second word has a line of its own.
static func brand(short := false) -> Control:
	var brand := Control.new()
	brand.custom_minimum_size = Vector2(214 if short else 345, 24)
	brand.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	brand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var font := bold(800).duplicate() as FontVariation
	font.spacing_glyph = 7
	brand.draw.connect(func() -> void:
		brand.draw_colored_polygon([Vector2(4, 22), Vector2(22, 1), Vector2(31, 12), Vector2(26, 17), Vector2(22, 12), Vector2(14, 22)], ACCENT)
		brand.draw_colored_polygon([Vector2(24, 22), Vector2(40, 4), Vector2(55, 22), Vector2(46, 22), Vector2(40, 15), Vector2(34, 22)], ACCENT)
		brand.draw_string(font, Vector2(69, 22), "PROJECT" if short else "PROJECT VALLEY", HORIZONTAL_ALIGNMENT_LEFT, -1, 21, ACCENT))
	return brand


## The road while the scenery loads or is downloaded.
static func backdrop() -> TextureRect:
	var picture := TextureRect.new()
	picture.texture = load("res://src/menu/backdrop.jpg")
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return picture


static func gauge() -> ProgressBar:
	var g := ProgressBar.new()
	g.show_percentage = false
	g.custom_minimum_size.y = 10
	var background := StyleBoxFlat.new()
	background.bg_color = Color("3a4048")
	g.add_theme_stylebox_override("background", background)
	var fill := StyleBoxFlat.new()
	fill.bg_color = ACCENT
	g.add_theme_stylebox_override("fill", fill)
	return g


## The quick links over the landscape show the setting or trip before opening it.
static func summary(b: Button, symbol: String, title: String, value: String) -> void:
	style(b, 16, 0)
	b.custom_minimum_size = Vector2(229, 76)
	b.add_theme_stylebox_override("normal", surface(Color(PANEL, 0.78)))
	b.add_theme_stylebox_override("hover", surface(PANEL))
	b.add_theme_stylebox_override("pressed", surface(PANEL))
	var row := fill_with_row(b, 17)
	row.add_theme_constant_override("separation", 14)
	var picture := TextureRect.new()
	picture.texture = MenuIcons.icon(symbol)
	picture.modulate = ACCENT
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(picture)
	var words := VBoxContainer.new()
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", 0)
	words.add_child(label(title.to_upper(), 13, MUTED, true))
	words.add_child(label(value, 19, TEXT, true))
	row.add_child(words)
	b.custom_minimum_size.x = maxf(b.custom_minimum_size.x, row.get_combined_minimum_size().x + 34)
