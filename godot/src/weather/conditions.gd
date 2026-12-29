class_name Conditions
extends RefCounted
## What the weather is like at one place.

const SHARES: Array[StringName] = [&"fair", &"deck", &"rain", &"fog", &"storm"]
const ALTITUDES: Array[StringName] = [&"ceiling", &"fog_top", &"snow_line"]
const HIGH := 1500.0  ## the altitudes change by so much while a share goes from 0 to 1 (m)

var fair := 0.0  ## clouds of a fine day (0 to 1)
var deck := 0.0  ## grey layer that closes the sky (0 to 1)
var rain := 0.0  ## from dry to a downpour (0 to 1); snow above the snow line
var storm := 0.0  ## how often lightning strikes (0 to 1)
var fog := 0.0  ## at the bottom of the valleys (0 to 1)
var ceiling := 4000.0  ## altitude where the grey layer begins (m)
var fog_top := 0.0  ## altitude where the fog ends (m)
var snow_line := 4000.0  ## altitude above which it snows instead of raining (m)
var wind := Vector2.ZERO  ## where it carries the rain: east, south (m/s)


static func from(values: Dictionary) -> Conditions:
	var made := Conditions.new()
	for property: StringName in values:
		made.set(property, values[property])
	return made


## Between this weather (0) and another one (1).
func blend(other: Conditions, share: float) -> Conditions:
	var between := Conditions.new()
	for property: StringName in SHARES + ALTITUDES:
		between.set(property, lerpf(get(property), other.get(property), share))
	between.wind = wind.lerp(other.wind, share)
	return between


## One step towards another weather; it never rains before the sky has closed.
func toward(other: Conditions, step: float) -> Conditions:
	var next := Conditions.new()
	next.fair = move_toward(fair, other.fair, step)
	next.deck = move_toward(deck, maxf(other.deck, 0.9) if rain > 0.05 and other.rain < 0.05 else other.deck, step)
	next.rain = move_toward(rain, other.rain if deck > 0.7 else 0.0, step)
	next.storm = move_toward(storm, other.storm if deck > 0.7 else 0.0, step)
	next.fog = move_toward(fog, other.fog, step)
	# a layer that is not there yet comes at its own altitude
	next.ceiling = move_toward(ceiling, other.ceiling, step * HIGH) if deck > 0.0 else other.ceiling
	next.fog_top = move_toward(fog_top, other.fog_top, step * HIGH) if fog > 0.0 else other.fog_top
	next.snow_line = move_toward(snow_line, other.snow_line, step * HIGH) if rain > 0.0 else other.snow_line
	next.wind = wind.move_toward(other.wind, step * 8.0)
	return next


## How far apart two weathers are: the largest of their differences.
func gap(other: Conditions) -> float:
	var widest := wind.distance_to(other.wind) * 0.1
	for property in SHARES:
		widest = maxf(widest, absf(get(property) - other.get(property)))
	for property in ALTITUDES:
		widest = maxf(widest, absf(get(property) - other.get(property)) / HIGH)
	return widest
