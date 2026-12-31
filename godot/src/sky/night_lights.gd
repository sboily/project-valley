class_name NightLights
extends Node3D
## Street lighting and windows: what lights up when daylight fades. The street lamps come from street_lamps.bin
## ("workshop street-lamps"): a real light at the foot of the nearest ones, a light point for all the others.

const NUMBER := 26  ## real lights, moved from one street lamp to another
const BOOST := 14  ## extra ones, when two players may be in two different streets
const REACH := 230.0  ## how far a street lamp really lights the ground (m)
const TINTS: Array[Color] = [Color(1.0, 0.70, 0.40), Color(1.0, 0.60, 0.28), Color(0.86, 0.94, 1.0)]  ## road, old towns, canopies of the filling stations
## Time -> share of lit windows in homes, then of shop windows.
const EVENING: Array[Vector3] = [
	Vector3(0, 0.10, 0.04), Vector3(1.5, 0.035, 0.03), Vector3(5, 0.03, 0.03), Vector3(6.5, 0.22, 0.10), Vector3(8, 0.20, 0.8),
	Vector3(17, 0.30, 0.95), Vector3(20, 0.48, 0.9), Vector3(22, 0.46, 0.35), Vector3(23, 0.28, 0.08), Vector3(24, 0.10, 0.04),
]

var _world: World
var _slots := PackedVector3Array()  ## in the world
var _kinds := PackedInt32Array()
var _lamps: Array[SpotLight3D] = []
var _served: Array[int] = []  ## street lamp served by each light, -1: none
var _timer := 0.0
var _lamps_on := -1.0


func install(world: World) -> void:
	_world = world
	process_mode = Node.PROCESS_MODE_ALWAYS
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var t := FileAccess.get_file_as_bytes("res://assets/street_lamps.bin").to_float32_array()
	Rondeau.add_lamps(world, t)
	Grenoble.Forecourts.add_lamps(world, t)
	preload("res://src/world/briancon/briancon.gd").add_lamps(world, t)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = LampGlow.halos([[Vector3.ZERO, Vector3.UP, Color.WHITE, 1.1, 0.0]])
	mm.instance_count = t.size() / 4
	for i in mm.instance_count:
		_slots.append(Vector3(t[i * 4], t[i * 4 + 1] - 0.12, t[i * 4 + 2]))
		_kinds.append(int(t[i * 4 + 3]))
		mm.set_instance_transform(i, Transform3D(Basis(), _slots[i]))
		mm.set_instance_color(i, Color(TINTS[_kinds[i]] * 1.6, 0.0))
	var m := MultiMeshInstance3D.new()
	m.multimesh = mm
	m.material_override = LampGlow.halo().duplicate()
	m.material_override.set_shader_parameter("street", true)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.custom_aabb = AABB(Vector3(-5e4, -1e3, -5e4), Vector3(1e5, 5e3, 1e5))
	add_child(m)
	for i in NUMBER + BOOST:
		var l := SpotLight3D.new()
		l.spot_range = 15.0
		l.spot_angle = 72.0
		l.spot_angle_attenuation = 0.9
		l.light_specular = 0.5
		l.rotation.x = -PI / 2.0
		l.distance_fade_enabled = true
		l.distance_fade_begin = REACH - 70.0
		l.distance_fade_length = 60.0
		l.visible = false
		add_child(l)
		_lamps.append(l)
		_served.append(-1)
	position = -world.offset
	world.recentred.connect(func(_d: Vector3) -> void: position = -_world.offset)


func _process(delta: float) -> void:
	var j := _world.day_cycle
	if absf(j.lamps_on - _lamps_on) > 0.004 or (j.lamps_on == 0.0) != (_lamps_on == 0.0):
		_lamps_on = j.lamps_on
		visible = _lamps_on > 0.0
		_timer = 0.0
		Materials.named("shop_signs").set_shader_parameter("lamp_strength", 0.5 * _lamps_on)
		for i in _lamps.size():
			_lamps[i].light_energy = 9.0 * _lamps_on
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = 0.25
	var v := Vector2.ZERO
	for i in EVENING.size() - 1:
		if j.hour >= EVENING[i].x and j.hour <= EVENING[i + 1].x:
			var x := lerpf(0.0, 1.0, inverse_lerp(EVENING[i].x, EVENING[i + 1].x, j.hour))
			v = Vector2(EVENING[i].y, EVENING[i].z).lerp(Vector2(EVENING[i + 1].y, EVENING[i + 1].z), x)
	v *= smoothstep(4.0, -3.0, j.height)
	RenderingServer.global_shader_parameter_set("windows", Vector4(v.x, v.y, 0, 0))
	if visible:
		_hand_out(_world.looks())


## Gives the real lights to the nearest street lamps; one still in use does not move.
func _hand_out(looks: PackedVector3Array) -> void:
	var near: Array[Vector2] = []
	for i in _slots.size():
		var d := _slots[i].distance_to(looks[0])
		if looks.size() > 1:
			d = minf(d, _slots[i].distance_to(looks[1]))
		if d < REACH:
			near.append(Vector2(d, i))
	near.sort()
	var wanted_ones := {}
	for q in near.slice(0, NUMBER if looks.size() == 1 else _lamps.size()):
		wanted_ones[int(q.y)] = true
	var free_ones: Array[int] = []
	for k in _lamps.size():
		if wanted_ones.has(_served[k]):
			wanted_ones.erase(_served[k])
		else:
			_served[k] = -1
			free_ones.append(k)
	for i: int in wanted_ones:
		var k: int = free_ones.pop_back()
		_served[k] = i
		_lamps[k].position = _slots[i]
		_lamps[k].light_color = TINTS[_kinds[i]]
	for k in _lamps.size():
		_lamps[k].visible = _served[k] >= 0
