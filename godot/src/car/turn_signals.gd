class_name TurnSignals
extends Node3D
## Turn signals and hazard lights of a player's car: the lever, the rhythm of the flashes and their glow.

const LEFT := 1
const RIGHT := -1
const CYCLE := 0.70  ## length of one flash and the dark that follows (s)
const LIT_SHARE := 0.52  ## of the cycle
const LEVER_RETURN := 0.55  ## bend that sends the lever back (rad)
const TINT := Color(1.0, 0.55, 0.16)

var lever := 0  ## LEFT, RIGHT, or 0 when off
var hazard := false:
	set(yes):
		hazard = yes
		_phase = 0.0
var flashes := Vector2.ZERO  ## what is lit: left, right
var _phase := 0.0  ## progress through the cycle (0 to 1)
var _turned := 0.0  ## angle already turned towards the signal's side (rad)
var _halos: Array[MeshInstance3D] = []  ## left, right
var _glows: Array[OmniLight3D] = []  ## front left, rear left, front right, rear right


## places: of the left lamps, front and rear; hidden_layers: what their glow does not reach.
func _init(places: Array, hidden_layers: int) -> void:
	for side: int in [LEFT, RIGHT]:
		var lights: Array[Array] = []
		for i in 2:
			var p: Vector3 = places[i] * Vector3(side, 1, 1)
			var outside := Vector3(side * 0.35, 0.0, 1.0 - 2.0 * i).normalized()
			lights.append([p + outside * 0.02, outside, Color(1.0, 0.36, 0.03, 0.0) * 1.5, 0.34, 1.6])
			_glows.append(_glow(p + outside * 0.25, hidden_layers))
		var halo := MeshInstance3D.new()
		halo.mesh = LampGlow.halos(lights)
		halo.material_override = LampGlow.halo()
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		halo.extra_cull_margin = 2.0
		halo.visible = false
		add_child(halo)
		_halos.append(halo)


func _glow(place: Vector3, hidden_layers: int) -> OmniLight3D:
	var glow := OmniLight3D.new()
	glow.position = place
	glow.light_color = TINT
	glow.light_energy = 0.45
	glow.light_specular = 0.3
	glow.omni_range = 3.2
	glow.omni_attenuation = 1.4
	glow.light_cull_mask = 0xFFFFF & ~hidden_layers
	glow.visible = false
	add_child(glow)
	return glow


## The lever: the same side a second time switches it off.
func push(side: int) -> void:
	lever = 0 if lever == side else side
	_phase = 0.0
	_turned = 0.0


## Lit right now, on this side.
func is_lit(side: int) -> bool:
	return (hazard or lever == side) and _phase < LIT_SHARE


## yaw: how fast the car turns (rad/s, positive to the left). As in a real car, the lever comes back by itself once the
## bend is over. Returns true when a lamp has just gone on or off.
func update(delta: float, yaw: float, dark: bool) -> bool:
	if lever or hazard:
		_phase = fposmod(_phase + delta / CYCLE, 1.0)
	if lever:
		_turned = maxf(_turned + yaw * lever * delta, 0.0)
		if _turned > LEVER_RETURN and yaw * lever < 0.06:
			lever = 0
	var now := Vector2(float(is_lit(LEFT)), float(is_lit(RIGHT)))
	if now == flashes:
		return false
	flashes = now
	for side in 2:
		_halos[side].set_instance_shader_parameter("lit", now[side] * (1.0 if dark else 0.6))
		_halos[side].visible = now[side] > 0.0
		for i in 2:
			_glows[side * 2 + i].visible = now[side] > 0.0 and dark  # in daylight their glow does not show on the road
	return true
