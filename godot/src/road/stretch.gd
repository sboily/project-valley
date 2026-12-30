class_name Stretch
extends RefCounted
## A road known point by point, from one end to the other: the route itself, or a side road that leaves it (branches.gd).
## The points of all of them follow one another in World.points, the route first; no road goes from the last point of one
## to the first of the next.

var key := ""  ## nothing for the route itself
var first := 0  ## its points of World.points
var last := 0
var junction := 0  ## point of the route near which a side road starts
var ends: Array[String] = ["Grenoble", "Briançon"]  ## where one gets to by driving towards each end
var winter_gate := 0.0  ## place of the barrier that shuts it in winter, from its first point (m); 0: it stays open
var goes_on := false  ## the real road goes on after its last point, where the scenery stops


func holds(i: int) -> bool:
	return i >= first and i <= last


func is_branch() -> bool:
	return key != ""


## The point of the route that stands for this one, where only the route counts: weather, filling stations…
func on_route(i: int) -> int:
	return junction if is_branch() else i
