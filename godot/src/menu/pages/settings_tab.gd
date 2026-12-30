class_name SettingsTab
extends VBoxContainer
## The content of one tab of the settings page.

var _menu: Menu
var _world: World


func _init(menu: Menu) -> void:
	_menu = menu
	_world = menu.world
	add_theme_constant_override("separation", 5)


## A setting changed while the tab was shown.
func refresh() -> void:
	pass


func _choice(title: String, key: String, values: Array, names: Array) -> void:
	add_child(ChoiceRow.new(title, key, values, names))


## A choice among the lines of a table of Settings, saved by their rank.
func _choice_from(title: String, key: String, table: Array) -> void:
	_choice(title, key, range(table.size()), ChoiceRow.column(table, 0))


func _add_help(text: String, font_size := 15) -> void:
	var help := Look.label(text, font_size, Look.MUTED)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(help)


func _add_row(separation: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", separation)
	add_child(row)
	return row


func _add_grid(columns: int, h_separation: int, v_separation: int) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", h_separation)
	grid.add_theme_constant_override("v_separation", v_separation)
	add_child(grid)
	return grid
