class_name RearLights
extends MeshInstance3D
## The red glow around the rear lamps of a player's or an opponent's car: faint with the headlights on, strong under
## braking, even by day. The lamps themselves are in the bodywork, see CarBody.light_up.

const RED := Color(0.75, 0.02, 0.012, 1.0)
const RADIUS := 0.40  ## (m)
const BY_DAY := 0.6  ## share of the glow of the brakes that shows in daylight

var braking := false
var _dark := false


## lamps: middle of those on the left, in the axes of the car.
func _init(lamps: Array) -> void:
	var lights: Array[Array] = []
	for place: Vector3 in lamps:
		for side: float in [1.0, -1.0]:
			lights.append([place * Vector3(side, 1, 1), Vector3(0, 0, -1), RED, RADIUS / sqrt(lamps.size()), 2.0])
	mesh = LampGlow.halos(lights)
	material_override = LampGlow.halo()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 2.0
	visible = false


## dark: enough for headlights.
func update(brakes: bool, dark: bool) -> void:
	if brakes == braking and dark == _dark:
		return
	braking = brakes
	_dark = dark
	visible = brakes or dark
	set_instance_shader_parameter("lit", 0.4 if dark else 0.0)
	set_instance_shader_parameter("stop", 0.0 if not brakes else 1.0 if dark else BY_DAY)
