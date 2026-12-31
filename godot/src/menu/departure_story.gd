class_name DepartureStory
extends RefCounted
## What the film of a departure shows and says. Grenoble and the foot of the Lautaret have their own; anywhere else, a shorter one shows the
## road and the car.

var end := 0.0  ## (s)
var ignition := 0.0  ## when the engine starts (s)
var place := ""  ## written with the time
var goal := ""  ## under the title
var place_shown := Vector2.ZERO  ## from, to (s)
var title_shown := Vector2.ZERO  ## from, to (s)
var lines: Array[Array] = []  ## what is said: text, from, to (s)
var shoot: Callable  ## places the camera: (camera, position of the car, time)


## The one of the place where the player's car stands.
static func at(world: World) -> DepartureStory:
	var km := world.players[0].km()
	if absf(km - Placement.GRENOBLE) < 0.1:
		return _grenoble()
	var here := world.place_name_at(world.world_position())
	return _foot_of_the_pass(here) if absf(km - ValleyShots.START) < 0.1 else _anywhere(here, world)


static func _grenoble() -> DepartureStory:
	var story := DepartureStory.new()
	story.end = DepartureShots.END
	story.ignition = DepartureShots.IGNITION
	story.place = "Grenoble"
	story.goal = "Grenoble   →   Serre Chevalier"
	story.place_shown = Vector2(0.9, 6.6)
	story.title_shown = Vector2(21.0, 25.9)
	story.lines = [
		[L10n.text("The boot barely closed. Our holiday starts here."), 1.6, 6.6],
		[L10n.text("The keys to the chalet are waiting for us in Serre Chevalier."), 7.35, 13.55],
		[L10n.text("First the Oisans valley, then over the Col du Lautaret."), 14.25, 19.8],
		[L10n.text("Next stop, the mountains."), 28.1, 32.35],
	]
	story.shoot = DepartureShots.film
	return story


## Same holiday, further on: the city is already far behind.
static func _foot_of_the_pass(here: String) -> DepartureStory:
	var story := DepartureStory.new()
	story.end = ValleyShots.END
	story.ignition = ValleyShots.IGNITION
	story.place = here
	story.goal = here + "   →   Serre Chevalier"
	story.title_shown = Vector2(1.3, 6.6)
	story.place_shown = Vector2(7.6, 13.4)
	story.lines = [
		[L10n.text("One last stop, facing the glaciers of La Meije."), 8.1, 13.4],
		[L10n.text("Only the Col du Lautaret is left before the valley."), 14.4, 19.6],
		[L10n.text("The keys to the chalet are waiting for us in Serre Chevalier."), 21.6, 26.4],
	]
	story.shoot = ValleyShots.film
	return story


static func _anywhere(here: String, world: World) -> DepartureStory:
	var story := DepartureStory.new()
	story.end = RoadShots.END
	story.ignition = RoadShots.IGNITION
	story.place = here
	story.goal = (here + "   →   " if here != "" else "") + world.players[0].road().ends[1]
	story.title_shown = Vector2(0.9, 5.4)
	story.place_shown = Vector2(6.2, 10.6)
	story.lines = [[L10n.text("Next stop, the mountains."), 6.9, 10.6]]
	story.shoot = RoadShots.film
	return story
