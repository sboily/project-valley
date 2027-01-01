class_name Stages
extends RefCounted
## The stages of the journey to the chalet, in route order. Nobody has to stop there: driving through is enough.

## name: of the place; km: of the route, where one arrives there; words: what is said in the car at that moment.
const LIST: Array[Dictionary] = [
	{name = "Vizille", km = 17.3, words = "The plain ends here: now for the gorges of the Romanche."},
	{name = "Le Bourg-d'Oisans", km = 49.3, words = "Mountains on every side. From here on, the road really climbs."},
	{name = "Lac du Chambon", km = 62.95, words = "Look, the lake! We are already above a thousand metres."},
	{name = "La Grave", km = 77.2, words = "Everyone looks up: La Meije, 3,983 metres."},
	{name = "Col du Lautaret", km = 88.15, words = "2,058 metres, the top of the road. From here on, it is all downhill."},
	{name = "Le Monêtier-les-Bains", km = 100.9, words = "This is our valley. The chalet is only a few villages away."},
	{name = ChaletSite.NAME, km = ChaletSite.KM, words = ""},
]
const LAST_CLIMB := 0.3  ## from the main road to the door of the chalet (km)


## The first stage ahead of someone who leaves from this kilometre of the route.
static func after(km: float) -> int:
	for i in LIST.size():
		if LIST[i].km > km + 0.5:
			return i
	return LIST.size() - 1


## Kilometres left from this one to a stage.
static func left_to(stage: int, km: float) -> float:
	var end: float = LIST[stage].km + (LAST_CLIMB if stage == LIST.size() - 1 else 0.0)
	return maxf(end - km, 0.0)
