class_name LogbookCard
extends Button
## Opens the logbook on the current trip or all the recorded drives.

const SHORTEST := 100.0  ## a trip under way is only shown from this distance on (m)


func _init(trip: Trip, under_way: bool) -> void:
	name = "logbook"
	var caption := tr("This trip") if under_way else tr("Logbook")
	var figures := "%s  ·  %s" % [L10n.distance(trip.distance), L10n.hours(trip.duration)]
	Look.summary(self, MenuIcons.BOOK, caption, figures if trip.distance > 0 else tr("No trips yet"))
	var lines: Array[String] = [tr("This trip") if under_way else tr("All your trips")]
	for figure in [TripFigures.average(trip), TripFigures.top(trip)]:
		lines.append("%s   %s" % figure)
	tooltip_text = "\n".join(lines) if trip.distance > 0 else tr("What you drive will be written down here.")
