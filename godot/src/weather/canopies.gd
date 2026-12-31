class_name Canopies
## Roofs of the filling stations: no car can touch them, so the physics engine knows nothing of them, but rain does not go
## through. Same places and sizes as in tools/workshop/village/tables/ ("canopy" lines).

## Middle of the underside (position in the world), heading (degrees), then length and width (m).
const ALL: Array[Array] = [
	[Vector3(-19406.4, 285.8, -2296.6), 294.0, Vector2(17.0, 6.8)],  # Vizille
	[Vector3(785.4, 721.5, -2406.0), 58.0, Vector2(15.0, 7.8)],  # Le Bourg-d'Oisans
	[Vector3(22441.4, 1445.2, -723.4), 341.0, Vector2(12.4, 6.2)],  # La Grave
	[Vector3(40424.0, 1455.1, 6507.4), 31.0, Vector2(8.6, 8.6)],  # Le Monêtier-les-Bains
	[Vector3(43666.0, 1389.6, 9091.6), 224.6, Vector2(19.2, 6.6)],  # Villeneuve
	[Vector3(44915.4, 1378.3, 9991.6), 18.6, Vector2(9.1, 8.4)],  # Le Moulin Baron
	[Vector3(-24051.13, 227.62, -12159.01), 101.05, Vector2(11.6, 12.9)],  # Libération
	[Vector3(-24748.70, 252.04, -6490.15), 86.37, Vector2(11.6, 12.9)],  # N85
]
const REACH := 60.0  ## further away, a canopy does not matter (m)


## The canopy close to a position in the world, or nothing.
static func near(p: Vector3) -> Array:
	for canopy in ALL:
		if Vector2(p.x - canopy[0].x, p.z - canopy[0].z).length() < REACH:
			return canopy
	return []


## Whether it covers this position in the world.
static func covers(canopy: Array, x: float, z: float) -> bool:
	var heading := deg_to_rad(canopy[1])
	var gap := Vector2(x - canopy[0].x, z - canopy[0].z)
	var along := absf(gap.x * cos(heading) + gap.y * sin(heading))
	var across := absf(gap.x * sin(heading) - gap.y * cos(heading))
	return along < canopy[2].x * 0.5 and across < canopy[2].y * 0.5
