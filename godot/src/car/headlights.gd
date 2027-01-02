class_name Headlights
extends Node3D
## The two headlights of a car: dipped or full beam, and the halo seen from the front.

const DIPPED := Vector2(70.0, 110.0)  ## strength, range (m)
const FULL := Vector2(105.0, 230.0)
const BY_DAY := 0.2  ## share of the strength that shows in daylight
const TINT := Color(1.0, 0.95, 0.86)
## What the headlights of the other cars reach: without shadows, they would light up the cockpits from the front.
const OUTSIDE_MASK := 0xFFFFF & ~(Car.CARS_VISUAL_LAYER | Car.PLAYER_LAYERS[0] | Car.PLAYER_LAYERS[1] | Car.INSIDE_LAYERS[0] | Car.INSIDE_LAYERS[1])

## Render layer of the headlights whose beam is a picture: the mirrors, which have no shadows, leave them out.
const PICTURED_LAYER := 1 << 15

var lit := false:  ## on, whether by the player or by themselves
	set(yes):
		if yes != lit:
			lit = yes
			_adjust_beam()
var full_beam := false
var wanted := false  ## switched on in daylight by the player
var _automatic := false  ## tunnel, night, rain or fog: they come on by themselves
var _share := 1.0  ## of their light that shows: hardly any in daylight
var _rival: bool
var _lamps: Array[SpotLight3D] = []
var _halos := MeshInstance3D.new()
var _place: Vector3  ## of the left one
var _broken := Vector2.ZERO  ## 1 for the left one, the right one


## place: of the left one, in the axes of the car. rival: a race opponent's, simpler to compute.
func _init(place: Vector3, rival: bool) -> void:
	_rival = rival
	_place = place
	for side: float in [1.0, -1.0]:
		var lamp := SpotLight3D.new()
		lamp.transform = Transform3D(Basis.looking_at(Vector3(0, -0.012, 1.0)), Vector3(place.x * side, place.y, place.z + 0.2))
		lamp.spot_angle = LampGlow.OPENING
		lamp.spot_angle_attenuation = 0.05
		lamp.spot_attenuation = 1.15
		lamp.light_color = TINT
		lamp.light_specular = 0.6
		lamp.shadow_bias = 0.12
		lamp.shadow_normal_bias = 4.0
		lamp.shadow_blur = 0.7
		if rival:
			lamp.light_cull_mask = OUTSIDE_MASK
			LampGlow.make_plain(lamp)
		else:
			lamp.layers = PICTURED_LAYER
			lamp.shadow_enabled = true
		_lamps.append(lamp)
		add_child(lamp)
	_make_halos()
	_halos.material_override = LampGlow.halo()
	_halos.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_halos.extra_cull_margin = 2.0
	add_child(_halos)
	_adjust_beam()
	Settings.change.connect(_adjust_beam)  # shadows, or no shadows


func _make_halos() -> void:
	var lights: Array[Array] = []
	for side in 2:
		if _broken[side] == 0.0:
			var place := _place * Vector3(1.0 - 2.0 * side, 1.0, 1.0) + Vector3(0, 0, 0.02)
			lights.append([place, Vector3(0, 0, 1), Color(1.0, 0.95, 0.84, 0.0) * 1.7, 0.55, 5.0])
	_halos.mesh = LampGlow.halos(lights) if not lights.is_empty() else null


## broken: 1 for a headlight that no longer shines: left, right.
func break_lamps(broken: Vector2) -> void:
	if broken != _broken:
		_broken = broken
		_make_halos()
		_adjust_beam()


## automatic: the place is dark enough for them to come on by themselves; darkness: from 0 in daylight to 1.
func review(automatic: bool, darkness: float) -> void:
	_automatic = automatic
	if absf(darkness - _share) > 0.02:
		_share = darkness
		_adjust_beam()
	if not (automatic or wanted):
		full_beam = false
	lit = automatic or wanted


## Headlight key: by day it switches them on or off; when they are already on automatically, it switches to full beam.
func toggle() -> void:
	if _automatic:
		full_beam = not full_beam
	else:
		wanted = not wanted
	_adjust_beam()


func _adjust_beam() -> void:
	var beam := FULL if full_beam else DIPPED
	for i in 2:
		var lamp := _lamps[i]
		lamp.visible = lit and _broken[i] == 0.0
		lamp.light_energy = beam.x * (0.6 * LampGlow.PLAIN_STRENGTH if _rival else 1.0) * lerpf(BY_DAY, 1.0, _share)
		lamp.spot_range = 60.0 if _rival else beam.y
		if not _rival:
			lamp.light_projector = LampGlow.beam(full_beam)
			# a beam with a picture needs its shadows (see LampGlow.make_plain): with the low setting, nothing casts any
			lamp.shadow_caster_mask = 0xFFFFF if int(Settings.value("shadows")) > 0 else 0
	_halos.set_instance_shader_parameter("lit", 0.0 if not lit else 1.6 if full_beam else 1.0)
