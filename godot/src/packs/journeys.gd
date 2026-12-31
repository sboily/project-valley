class_name Journeys
extends RefCounted
## What the first start offers: a few ways of going to the mountains, each with the stretches of the route it needs. The
## list of the packs, stretch by stretch, is one page further.

## from, to: the part of the route (km); start: where the car waits (km).
const LIST: Array[Dictionary] = [
	{
		key = "valley", title = "Serre Chevalier", road = "Villar-d'Arêne   →   Briançon", from = 79, to = 116, start = 80.88,
		about = "The glaciers of La Meije, the Col du Lautaret, then the villages of the valley.",
	},
	{
		key = "grenoble", title = "Leaving Grenoble", road = "Grenoble   →   Vizille", from = 0, to = 19, start = 0.078,
		about = "The streets of the city, the motorway, then Vizille at the foot of the mountains.",
	},
	{
		key = "whole", title = "The whole route", road = "Grenoble   →   Briançon", from = 0, to = 116, start = 0.078,
		about = "116 km: the gorges of the Romanche, the lake of Le Chambon, La Grave and the Lautaret.",
	},
]


## Keys of the stretches this journey goes through, in route order.
static func sections_of(journey: Dictionary) -> Array:
	var crossed := Packs.sections().filter(func(pack: Dictionary) -> bool:
		return float(pack.get("from", INF)) < journey.to - 1.0 and float(pack.get("to", -INF)) > journey.from + 1.0)
	return crossed.map(func(pack: Dictionary) -> String: return pack.key)


## All it needs, down to the cars and the distant mountains.
static func packs_of(journey: Dictionary) -> Array:
	return Packs.BASE + sections_of(journey)


## The beginning of a journey, if one starts less than this far after this place of the route (km); otherwise the place itself.
static func start_after(km: float, reach := 3.0) -> float:
	var nearest := km + reach
	for journey in LIST:
		if journey.start >= km - 0.01 and journey.start < nearest:
			nearest = journey.start
	return nearest if nearest < km + reach else km
