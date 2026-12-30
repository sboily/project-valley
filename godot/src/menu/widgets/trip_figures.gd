class_name TripFigures
extends GridContainer
## Figures of a trip or of a total, each under its name.


## figures: [name, value, detail], the detail being optional.
func _init(figures: Array[Array], columns_: int, font_size: int) -> void:
	columns = columns_
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("h_separation", 14)
	add_theme_constant_override("v_separation", 10 if font_size > 20 else 4)
	for figure in figures:
		var cell := VBoxContainer.new()
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_constant_override("separation", -2)
		cell.add_child(Look.label(figure[0], 14, Look.MUTED))
		cell.add_child(Look.label(figure[1], font_size, Look.TEXT, true))
		if figure.size() > 2:
			cell.add_child(Look.label(figure[2], 14, Look.MUTED))
		add_child(cell)


## Everything that is known about a trip.
static func all(trip: Trip) -> Array[Array]:
	return [
		driven(trip), time_spent(trip), average(trip), top(trip),
		[L10n.text("Climbed"), "%s m" % L10n.whole(trip.climb)],
		[L10n.text("Fuel burnt"), "%s L" % L10n.number(trip.litres, 1), L10n.text("%s L per 100 km") % L10n.number(trip.consumption(), 1)],
		[L10n.text("Hard braking"), L10n.whole(trip.brakings)],
		[L10n.text("Impacts"), L10n.whole(trip.impacts), L10n.text("the hardest: %d km/h") % roundi(trip.hardest * 3.6) if trip.impacts > 0.0 else ""],
		[L10n.text("Breakdowns"), L10n.whole(trip.breakdowns)],
		[L10n.text("Fuel and garage bills"), L10n.text("€%s") % L10n.whole(trip.spent)],
	]


static func driven(trip: Trip) -> Array:
	return [L10n.text("Distance"), L10n.distance(trip.distance)]


static func time_spent(trip: Trip) -> Array:
	return [L10n.text("Time on the move"), L10n.hours(trip.duration)]


static func average(trip: Trip) -> Array:
	return [L10n.text("Average speed"), "%d km/h" % roundi(trip.average_speed() * 3.6)]


static func top(trip: Trip) -> Array:
	return [L10n.text("Top speed"), "%d km/h" % roundi(trip.top_speed * 3.6)]
