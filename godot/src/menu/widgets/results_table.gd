class_name ResultsTable
extends GridContainer
## A table of drivers: rank, coloured dot, name, then figures aligned to the right.

const NAME := 1  ## column of the names
const FIGURES := 3  ## the last columns hold figures


## titles: of the columns, the dot left out. A column of the middle, if any, is aligned to the left.
func _init(titles: Array[String]) -> void:
	columns = titles.size() + 1
	add_theme_constant_override("h_separation", 18)
	add_theme_constant_override("v_separation", 3)
	for i in titles.size():
		var title := Look.label(titles[i], 14, Look.GREY)
		if _is_figure(i):
			title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		add_child(title)
		if i == 0:
			add_child(Control.new())  # above the dots


func add_driver(cells: Array[String], tint: Color, bold: bool) -> void:
	for i in cells.size():
		var cell := Look.label(cells[i], 20, Look.BLACK, bold or i == 0)
		if i == NAME:
			cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		elif _is_figure(i):
			cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		add_child(cell)
		if i == 0:
			add_child(_dot(tint))


func _is_figure(i: int) -> bool:
	return i >= columns - 1 - FIGURES


static func _dot(tint: Color) -> Panel:
	var dot := Panel.new()
	dot.custom_minimum_size = Vector2(22, 22)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var disc := StyleBoxFlat.new()
	disc.bg_color = tint
	disc.border_color = Look.BLACK
	disc.set_border_width_all(2)
	disc.set_corner_radius_all(11)
	dot.add_theme_stylebox_override("panel", disc)
	return dot
