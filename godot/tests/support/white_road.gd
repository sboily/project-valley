extends Season
## A season that lays the same snow under every wheel, for the tests that only have a flat track.

var snow := Vector2.ZERO  ## what makes the car slide, what slows it down (0 to 1)


func under_wheel(_p: Vector3, _loose: float) -> Vector2:
	return snow
