class_name Celestial
extends RefCounted
## Where the sun, the Moon and the stars are at a given moment, seen from the valley. Directions are in game axes: x to
## the east, y up, z to the south.

const LATITUDE := 45.0  ## degrees
const LONGITUDE := 6.2
const OBLIQUITY := 0.40909  ## tilt of the Earth's axis (rad)
const NEW_YEAR := 9496.5  ## 1 January 2026 at 0:00, in days since noon on 1 January 2000

var axes: Basis  ## from star axes (x towards the vernal equinox, z towards the north celestial pole) to game axes
var sun: Vector3
var _sun_longitude: float  ## on the ecliptic (rad)


## hour: universal time.
func _init(day_of_year: int, hour: float) -> void:
	var days := NEW_YEAR + day_of_year - 1 + hour / 24.0
	var sidereal := deg_to_rad(fposmod(280.46062 + 360.98564737 * days + LONGITUDE, 360.0))
	var latitude := deg_to_rad(LATITUDE)
	axes = Basis(
			Vector3(-sin(sidereal), cos(latitude) * cos(sidereal), sin(latitude) * cos(sidereal)),
			Vector3(cos(sidereal), cos(latitude) * sin(sidereal), sin(latitude) * sin(sidereal)),
			Vector3(0.0, sin(latitude), -cos(latitude)))
	var anomaly := deg_to_rad(fposmod(357.528 + 0.9856003 * days, 360.0))
	_sun_longitude = deg_to_rad(fposmod(280.460 + 0.9856474 * days, 360.0) + 1.915 * sin(anomaly) + 0.02 * sin(2.0 * anomaly))
	sun = (axes * _ecliptic(_sun_longitude)).normalized()


## gap: how far the Moon is from the sun, 0 to 360 degrees; 180: full Moon.
func moon(gap: float) -> Vector3:
	return (axes * _ecliptic(_sun_longitude + deg_to_rad(gap), 0.07)).normalized()


## In degrees above the horizon.
func sun_height() -> float:
	return rad_to_deg(asin(clampf(sun.y, -1.0, 1.0)))


## Direction, in star axes, of a point near the ecliptic (rad).
static func _ecliptic(longitude: float, latitude := 0.0) -> Vector3:
	return Vector3(
			cos(latitude) * cos(longitude),
			cos(OBLIQUITY) * cos(latitude) * sin(longitude) - sin(OBLIQUITY) * sin(latitude),
			sin(OBLIQUITY) * cos(latitude) * sin(longitude) + cos(OBLIQUITY) * sin(latitude))
