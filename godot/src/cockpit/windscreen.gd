class_name Windscreen
extends Node3D
## The rain on the windscreen, seen from the driver's seat, and the wipers, which start by themselves when the glass is
## wet enough and go as fast as needed. The water itself is drawn by shaders/windscreen.gdshader.

const MARKS := 64  ## places along the sweep where the last passage of the blades is noted
const RUSH := 20.0  ## at this speed the glass meets twice as many drops as when parked (m/s)
const ENOUGH := 1.0  ## water on the glass that starts a sweep: what a downpour gives to a parked car in one second
const SOME := 0.04  ## this little is wiped as well, but only after a while
const WHILE := 9.0  ## (s)
const SLOW := 1.45  ## duration of a sweep, there and back (s)
const FAST := 0.85
const DRYING := 70.0  ## time for the drops to dry on a parked car (s)
const RUNNING := 0.09  ## speed of the drops that run down the glass (m/s)
const FURTHEST := 400.0  ## further, the shader would no longer place the drops precisely enough (m)
const LIFT := 15.0  ## at this speed the wind of the drive holds them still; faster, it pushes them up (m/s)
const UNDER_COVER := 0.05  ## share of the rain that still reaches the glass under a canopy
const STEEP := 0.05  ## the wipers of the models lie so close to the foot of the glass (m)

var turn := 0.0  ## of the wipers: 0 at rest, 1 at the end of the sweep
var _car: Car
var _shape: WindscreenShape
var _water := ShaderMaterial.new()
var _glass := MeshInstance3D.new()
var _wipers: Array[ShaderMaterial] = []
var _fallen := 100.0  ## see the shader
var _wiped := PackedFloat32Array()
var _wet := 0.0
var _flow := 0.0
var _phase := 0.0  ## of the sweep: 0 at rest, 0.5 at its end, 1 back at rest
var _swept_at := 100.0  ## the water received when the last sweep began
var _idle := 0.0  ## since the end of the last sweep (s)
var _pace := 0.0


func _init(car: Car, layer: int) -> void:
	_car = car
	_shape = WindscreenShape.new(car.spec.key)
	_wiped.resize(MARKS)
	_wiped.fill(_fallen)
	_water.shader = preload("res://shaders/windscreen.gdshader")
	_water.render_priority = 10  # over the rain and the halos of the lamps
	var turning := PackedVector4Array()
	var blades := Vector4.ZERO
	for i in _shape.wipers.size():
		var wiper: Array = _shape.wipers[i]
		var rest := deg_to_rad(wiper[1])
		turning.append(Vector4(wiper[0].x, wiper[0].y, rest, deg_to_rad(wiper[2]) - rest))
		blades[i * 2] = wiper[3].x
		blades[i * 2 + 1] = wiper[3].y
		_add_wiper(wiper, layer)
	turning.resize(2)
	_water.set_shader_parameter("wipers", turning)
	_water.set_shader_parameter("blades", blades)
	_glass.mesh = _shape.mesh()
	_show(_glass, _water, layer)


func _add_wiper(wiper: Array, layer: int) -> void:
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/wiper.gdshader")
	_shape.describe_to(material)
	material.set_shader_parameter("pivot", wiper[0])
	material.set_shader_parameter("angle", deg_to_rad(wiper[1]))
	_wipers.append(material)
	var part := MeshInstance3D.new()
	part.mesh = WindscreenShape.wiper_mesh(wiper[3])
	part.custom_aabb = _shape.mesh().get_aabb().grow(0.1)
	_show(part, material, layer)


func _show(part: MeshInstance3D, material: Material, layer: int) -> void:
	part.material_override = material
	part.layers = layer
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)


## The driver has just sat down: the glass is already wet if it rains.
func settle() -> void:
	var rain := _falling()
	_wet = 1.0 if rain > 0.0 else 0.0
	_fallen += 40.0 * minf(rain * 10.0, 1.0)
	_swept_at = _fallen - (ENOUGH if rain > 0.0 else 0.0)


## Rain that reaches the glass (0 to 1): none in a tunnel, hardly any under a canopy.
func _falling() -> float:
	if _car.weather == null or _car.player == null:
		return 0.0
	return _car.weather.now.rain * (1.0 - _car.player.tunnel) * (UNDER_COVER if _car.weather.is_covered(_car.player) else 1.0)


func _process(delta: float) -> void:
	var rain := _falling()
	var speed := _car.linear_velocity.length()
	var received := rain * (1.0 + speed / RUSH)
	_fallen += received * delta
	_wet = move_toward(_wet, 1.0 if rain > 0.005 else 0.0, delta / (1.5 if rain > 0.005 else DRYING / (1.0 + speed / RUSH)))
	var push := clampf(speed * speed / (LIFT * LIFT) - 1.0, -1.0, 4.0)
	_flow = wrapf(_flow + push * RUNNING * delta, -FURTHEST, FURTHEST)
	_wipe(received, delta)
	_glass.visible = _wet > 0.0
	if _glass.visible:
		_water.set_shader_parameter("fallen", _fallen)
		_water.set_shader_parameter("wiped", _wiped)
		_water.set_shader_parameter("wet", _wet)
		_water.set_shader_parameter("film", smoothstep(0.3, 2.0, received) * _wet)
		_water.set_shader_parameter("snow", _car.season.frozen(_car.player.world_position().y) if _car.season and _car.player else 0.0)
		_water.set_shader_parameter("flow", _flow)
		_water.set_shader_parameter("rising", signf(push))


func _wipe(received: float, delta: float) -> void:
	if _phase == 0.0:
		_idle += delta
		var water := _fallen - _swept_at
		if water < SOME or water < ENOUGH and _idle < WHILE:
			return
		_swept_at = _fallen
		_idle = 0.0
		_pace = smoothstep(0.6, 2.2, received)
		_car.wiped.emit(_pace)
	var before := _phase
	_phase = minf(_phase + delta / lerpf(SLOW, FAST, _pace), 1.0)
	if before < 0.5 and _phase >= 0.5:
		_car.wiped.emit(_pace)
	var was := turn
	turn = 0.5 - 0.5 * cos(_phase * TAU)
	if _phase == 1.0:
		_phase = 0.0
	for i in range(floori(minf(was, turn) * (MARKS - 1)), ceili(maxf(was, turn) * (MARKS - 1)) + 1):
		_wiped[i] = _fallen
	for i in _wipers.size():
		var wiper: Array = _shape.wipers[i]
		_wipers[i].set_shader_parameter("angle", deg_to_rad(lerpf(wiper[1], wiper[2], turn)))


## The wipers modelled at rest leave their place to those that move.
static func without_wipers(mesh: Mesh, car: String) -> ArrayMesh:
	var shape := WindscreenShape.new(car)
	var made := ArrayMesh.new()
	for i in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(i)
		var places: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var kept := PackedInt32Array()
		var corners: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for k in range(0, corners.size(), 3):
			if not _is_wiper(places[corners[k]], shape):
				kept.append_array(corners.slice(k, k + 3))
		if kept.is_empty():
			continue
		arrays[Mesh.ARRAY_INDEX] = kept
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		made.surface_set_material(made.get_surface_count() - 1, mesh.surface_get_material(i))
	return made


static func _is_wiper(p: Vector3, shape: WindscreenShape) -> bool:
	var u := p.x / shape.pillar[0].x
	if absf(u) > 0.95:
		return false
	var foot := shape.point(u, 0.0)
	return p.y > foot.y - STEEP and p.y < foot.y + STEEP and absf(p.z - foot.z - 0.03) < STEEP
