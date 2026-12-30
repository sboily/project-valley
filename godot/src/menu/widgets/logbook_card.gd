class_name LogbookCard
extends Button
## The main figures of a trip, or of all of them, on the main page of the menu. Pressing it opens the logbook.

const SHORTEST := 100.0  ## a trip under way is only shown from this distance on (m)
const SIZE := Vector2(330, 152)


func _init(trip: Trip, under_way: bool) -> void:
	name = "logbook"
	custom_minimum_size = SIZE
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 14)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)
	var title := HBoxContainer.new()
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(title)
	var what := Look.label(tr("This trip") if under_way else tr("All your trips"), 15, Look.GREY)
	what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_child(what)
	title.add_child(Look.label(tr("Logbook") + "  ›", 18, Look.BLACK, true))
	if trip.distance == 0.0:
		var help := Look.label(tr("What you drive will be written down here."), 16, Look.BLACK)
		help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(help)
		return
	column.add_child(TripFigures.new([
		TripFigures.driven(trip), TripFigures.time_spent(trip), TripFigures.average(trip), TripFigures.top(trip),
	], 2, 20))
