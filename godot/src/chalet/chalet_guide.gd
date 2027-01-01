class_name ChaletGuide
extends RefCounted
## Tells someone who drives towards the chalet where to leave the main road: nothing on it shows the way.

const TURN := 107.89  ## where the road that climbs to the chalet begins (km)
const TOLD := Vector2(0.35, 0.75)  ## between these distances before the turn (km)
const FORGOTTEN := 3.0  ## further than this, it can be told again (km)

var _told := false


## To be called several times a second; the sentence to show, or an empty one.
func review(player: Player, toward_briancon: bool) -> String:
	if player.road().is_branch():
		return ""
	var before := (TURN - player.km()) * (1.0 if toward_briancon else -1.0)
	if absf(before) > FORGOTTEN:
		_told = false
	if _told or before < TOLD.x or before > TOLD.y:
		return ""
	_told = true
	if toward_briancon:
		return L10n.text("The chalet: turn left just after the bridge, then drive up along the stream")
	return L10n.text("The chalet: turn right just before the bridge, then drive up along the stream")
