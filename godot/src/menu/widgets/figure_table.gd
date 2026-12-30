class_name FigureTable
extends GridContainer
## A table: texts on the left, figures aligned to the right. The first column takes the room that is left.

var _texts: int  ## how many columns hold texts


func _init(titles: Array[String], texts: int) -> void:
	columns = titles.size()
	_texts = texts
	add_theme_constant_override("h_separation", 22)
	add_theme_constant_override("v_separation", 5)
	for i in titles.size():
		_add_cell(i, titles[i], 14, Look.MUTED, false)


func add_line(cells: Array[String]) -> void:
	for i in cells.size():
		_add_cell(i, cells[i], 18, Look.TEXT, i == 0)


func _add_cell(column: int, text: String, font_size: int, colour: Color, bold: bool) -> void:
	var cell := Look.label(text, font_size, colour, bold)
	if column == 0:
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	elif column >= _texts:
		cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(cell)
