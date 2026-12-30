extends Weather
## A weather that spreads the same water under every wheel, for the tests that only have a flat track.

var water := 0.0  ## (0 to 1)


func road_water(_p: Vector3) -> float:
	return water
