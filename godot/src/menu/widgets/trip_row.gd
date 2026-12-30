class_name TripRow
extends Button
## One trip in the list of the logbook: when, from where to where, which car, and its main figures.

const WIDTHS: Array[float] = [126.0, 0.0, 128.0, 82.0, 92.0, 84.0]  ## of the columns; 0: what is left (px)
const FIGURES := 3  ## the last columns are aligned to the right


func _init(trip: Trip, with_player: bool) -> void:
	custom_minimum_size.y = 38
	Look.style(self, 16, 6)
	var car: Dictionary = Garage.MODELS[Garage.index_of(trip.car)]
	var way := route(trip)
	if with_player:
		way = L10n.text("%s: %s") % [L10n.player("Player %d" % (trip.seat + 1)), way]
	var texts: Array[String] = [
		L10n.moment(trip.began), way, tr(car.name) if Garage.has(trip.car) else "", L10n.distance(trip.distance), L10n.hours(trip.duration),
		"%d km/h" % roundi(trip.average_speed() * 3.6),
	]
	fill(Look.fill_with_row(self, 12), texts, 16, Look.TEXT, trip.race != "")


## The titles of the columns, above the list.
static func titles() -> HBoxContainer:
	var row := HBoxContainer.new()
	var margin := MarginContainer.new()
	margin.custom_minimum_size.x = 8
	row.add_child(margin)
	var names: Array[String] = ["Departure", "Route", "Car", "Distance", "Duration", "Average"]
	fill(row, names, 14, Look.MUTED, false)  # the labels translate them
	var bar := MarginContainer.new()
	bar.custom_minimum_size.x = LogbookPage.SCROLL_BAR + 16
	row.add_child(bar)
	return row


static func fill(row: HBoxContainer, texts: Array[String], font_size: int, colour: Color, bold: bool) -> void:
	for i in texts.size():
		var label := Look.label(texts[i], font_size, colour, bold and i == 1)
		label.size_flags_vertical = Control.SIZE_EXPAND_FILL
		label.custom_minimum_size.x = WIDTHS[i]
		if WIDTHS[i] == 0.0:
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			label.clip_text = true
		if i >= texts.size() - FIGURES:
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(label)


## "Vizille → Le Bourg-d'Oisans", or the name of the race.
static func route(trip: Trip) -> String:
	if trip.race != "":
		return L10n.text(trip.race)
	return trip.from if trip.from == trip.to else "%s → %s" % [trip.from, trip.to]
