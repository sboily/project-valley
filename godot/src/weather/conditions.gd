class_name Conditions
extends RefCounted
## What the weather is like at one place.

var fair := 0.0  ## clouds of a fine day (0 to 1)
var deck := 0.0  ## grey layer that closes the sky (0 to 1)
var rain := 0.0  ## from dry to a downpour (0 to 1); snow where it is cold enough
var wind := Vector2.ZERO  ## where it carries the rain: east, south (m/s)


func _init(its_fair := 0.0, its_deck := 0.0, its_rain := 0.0, its_wind := Vector2.ZERO) -> void:
	fair = its_fair
	deck = its_deck
	rain = its_rain
	wind = its_wind


## Between this weather (0) and another one (1).
func blend(other: Conditions, share: float) -> Conditions:
	return Conditions.new(lerpf(fair, other.fair, share), lerpf(deck, other.deck, share), lerpf(rain, other.rain, share), wind.lerp(other.wind, share))


## One step towards another weather; it never rains before the sky has closed.
func toward(other: Conditions, step: float) -> Conditions:
	var its_rain := other.rain if deck > 0.7 else 0.0
	var its_deck := maxf(other.deck, 0.9) if rain > 0.05 and other.rain < 0.05 else other.deck
	return Conditions.new(
		move_toward(fair, other.fair, step), move_toward(deck, its_deck, step), move_toward(rain, its_rain, step), wind.move_toward(other.wind, step * 8.0))


## How far apart two weathers are: the largest of their differences.
func gap(other: Conditions) -> float:
	return maxf(maxf(absf(fair - other.fair), absf(deck - other.deck)), maxf(absf(rain - other.rain), wind.distance_to(other.wind) * 0.1))
