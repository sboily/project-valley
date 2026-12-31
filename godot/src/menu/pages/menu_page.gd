class_name MenuPage
extends Control
## A page of the menu. Pages are built anew each time they open, except the map.

const MANY := 12  ## drivers in a table: beyond this, it is cut in two halves, side by side

var first: Control  ## what is selected when the page opens
var _menu: Menu
var _world: World


func _init(menu: Menu = null) -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if menu:
		_menu = menu
		_world = menu.world


## A setting changed while the page was shown.
func refresh() -> void:
	pass


## To be told when something is reported: the version of the program, and of the scenery when it is downloaded.
static func version_text() -> String:
	var scenery := Packs.release_in_use()
	if scenery == 0:
		return L10n.text("Version %s") % ProgramVersion.current()
	return L10n.text("Version %s, scenery %d") % [ProgramVersion.current(), scenery]


static func refresh_update(button: Button) -> void:
	button.text = L10n.text("New version available: %s") % Packs.program
	button.visible = ProgramVersion.is_newer(Packs.program)


## A discreet version number at the bottom right, aligned with the shortcuts on the home screen.
func _add_version(right := 14, bottom := 8) -> Label:
	var version := Look.label(version_text(), 13, Color(Look.TEXT, 0.62))
	version.name = "version"
	version.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
	version.add_theme_constant_override("outline_size", 3)
	version.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	version.offset_right = -right
	version.offset_left = -right
	version.offset_top = -bottom
	version.offset_bottom = -bottom
	version.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	version.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(version)
	return version


## Darkens the landscape behind the page.
func _darken(strength := 0.45) -> void:
	var background := ColorRect.new()
	background.color = Color(0, 0, 0, strength)
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)


## A centred panel and the column to fill inside it.
func _add_panel(width: float, margin: int, separation := 10) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Look.panel(margin))
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size.x = width
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(panel)
	return _add_column(panel, separation)


## The title of the page and its buttons, on one line.
func _add_header(column: VBoxContainer, title: String, buttons: Array[Button]) -> void:
	var header := _add_row(column, 10)
	var label := Look.label(title, 28, Look.TEXT, true)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(label)
	for b in buttons:
		header.add_child(b)


## A table of drivers, or two halves of it side by side if they are many: [table, those to write in it] each.
func _halves(column: VBoxContainer, drivers: Array, titles: Array[String]) -> Array[Array]:
	var row := _add_row(column, 40)
	var share := drivers.size() if drivers.size() <= MANY else ceili(drivers.size() / 2.0)
	var found: Array[Array] = []
	for from in range(0, drivers.size(), share):
		var table := ResultsTable.new(titles)
		table.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(table)
		found.append([table, drivers.slice(from, from + share)])
	return found


static func _add_column(parent: Control, separation: int) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", separation)
	parent.add_child(column)
	return column


static func _add_row(parent: Control, separation: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", separation)
	parent.add_child(row)
	return row


## A longer text, on several lines.
static func _add_help(column: VBoxContainer, text: String, font_size: int, width := 0.0) -> Label:
	var help := Look.label(text, font_size, Look.MUTED)
	if width > 0.0:
		help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		help.custom_minimum_size.x = width
	column.add_child(help)
	return help
