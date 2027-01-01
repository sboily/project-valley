class_name TripCard
extends PanelContainer
## The figures of the trip that has just ended, over the view from the terrace of the chalet.

signal closed

const WIDTH := 900.0  ## (px)


## journey: the one that ends with this trip, or nothing.
func _init(trip: Trip, journey: VoyageLog, world: World) -> void:
	add_theme_stylebox_override("panel", Look.panel(26))
	custom_minimum_size.x = WIDTH
	theme = Look.theme()
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	add_child(column)
	column.add_child(Look.label(tr("You have arrived").to_upper(), 16, Look.ACCENT, true))
	column.add_child(Look.label(TripRow.route(trip), 30, Look.TEXT, true))
	var car := tr(Garage.MODELS[Garage.index_of(trip.car)].name) if Garage.has(trip.car) else ""
	column.add_child(Look.label("  ·  ".join([L10n.moment(trip.began), car]), 16, Look.MUTED))
	column.add_child(Look.space(4))
	column.add_child(TripFigures.new(TripFigures.all(trip), 5, 24))
	var profile: Control = VoyageProfile.new(world, journey) if journey else TripProfile.new(trip)
	profile.custom_minimum_size.y = 210
	column.add_child(profile)
	if journey and not journey.photos.is_empty():
		column.add_child(PhotoStrip.new(journey, WIDTH - 52.0))
	var go_on := Look.primary(Look.button("%s  (%s)" % [tr("Continue"), ControlNames.accept()], closed.emit, 18, 10), 10)
	go_on.focus_mode = Control.FOCUS_NONE
	go_on.size_flags_horizontal = Control.SIZE_SHRINK_END
	column.add_child(go_on)
