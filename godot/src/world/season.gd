class_name Season
extends Node3D
## The chosen season: colours of the landscape (shaders/season.gdshaderinc), leaves falling from the trees or stirred
## up by the car, snow and snowdrifts of winter (shaders/snow.gdshaderinc). The maps come from "workshop seasons".

const AUTUMN := 1  ## indices in Settings.SEASONS
const WINTER := 2
const RISE := Vector2(24000.0, 31000.0)  ## east of La Grave and of the Lautaret (m): the snow line on the road comes down from one to the other
const LOW_LIMIT := 1300.0  ## when the snow of the landscape begins above this altitude, that of the road does so as much higher (m)
const GRIP := 0.46  ## what is left of the grip on a white road

var _world: World
var _map: Image  ## red: share of the ground covered by broadleaved trees; green: by larches
var _clouds := {}  ## player -> [falling leaves, leaves and snow stirred up by their car]
var _shelters: Image  ## tunnels and galleries, where the road stays dry
var _autumn := false
var winter := false
var _limit := 700.0  ## altitude where the snow begins (m)
var _measured := INF  ## where it really begins today; INF: as the player has chosen (m)
var _fresh := 0.0  ## how much lower the snow that has just fallen has brought it (m)
var _falling := 2700.0  ## altitude above which it snows instead of raining (m)
var _wait := 0.0


func install(world: World) -> void:
	_world = world
	process_mode = Node.PROCESS_MODE_PAUSABLE
	var b := FileAccess.get_file_as_bytes("res://assets/seasons/foliage.bin")
	_map = Image.create_from_data(b.decode_s32(0), b.decode_s32(4), false, Image.FORMAT_RG8, b.slice(8))
	RenderingServer.global_shader_parameter_set("foliages", ImageTexture.create_from_image(_map))
	var shelters: Texture2D = load("res://assets/seasons/shelters.png")
	RenderingServer.global_shader_parameter_set("shelters", shelters)
	_shelters = shelters.get_image()
	assist(world.players[0])
	world.recentred.connect(func(_d: Vector3) -> void:
		for l: Array in _clouds.values():
			for g: GPUParticles3D in l:
				g.restart())
	Settings.change.connect(_apply)
	_apply()


## The leaves falling around a player, those stirred up by their car, and its powder snow.
func assist(j: Player) -> void:
	var fall := _leaves(650, 9.0)
	var p: ParticleProcessMaterial = fall.process_material
	p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(20, 3, 20)
	p.gravity = Vector3(0.25, -0.55, 0.15)
	p.initial_velocity_min = 0.1
	p.initial_velocity_max = 0.7
	p.spread = 180.0
	p.turbulence_enabled = true
	p.turbulence_noise_strength = 0.7
	p.turbulence_noise_scale = 3.0
	p.turbulence_influence_min = 0.04
	p.turbulence_influence_max = 0.12
	fall.visibility_aabb = AABB(Vector3(-40, -16, -40), Vector3(80, 26, 80))
	var wake := _leaves(170, 1.8)
	p = wake.process_material
	p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.95, 0.08, 0.5)
	p.gravity = Vector3(0, -2.2, 0)
	p.direction = Vector3(0, 1, -0.6)
	p.spread = 50.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 3.4
	p.damping_min = 0.6
	p.damping_max = 1.6
	wake.visibility_aabb = AABB(Vector3(-60, -5, -60), Vector3(120, 20, 120))
	j.car.season = self
	_clouds[j] = [fall, wake, _powder(260, 1.5)]


func forget(j: Player) -> void:
	for g: GPUParticles3D in _clouds[j]:
		g.queue_free()
	_clouds.erase(j)


func _leaves(number: int, duration: float) -> GPUParticles3D:
	var g := GPUParticles3D.new()
	g.amount = number
	g.lifetime = duration
	g.local_coords = false
	g.emitting = false
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var p := ParticleProcessMaterial.new()
	p.scale_min = 0.75
	p.scale_max = 1.35
	g.process_material = p
	var q := QuadMesh.new()
	q.size = Vector2(0.125, 0.095)
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/falling_leaf.gdshader")
	q.material = m
	g.draw_pass_1 = q
	add_child(g)
	return g


## Cloud of powder snow behind a car; a pale, almost transparent tint, which grows as it settles.
func _powder(number: int, duration: float) -> GPUParticles3D:
	var g := GPUParticles3D.new()
	g.amount = number
	g.lifetime = duration
	g.local_coords = false
	g.emitting = false
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	g.visibility_aabb = AABB(Vector3(-60, -5, -60), Vector3(120, 20, 120))
	var p := ParticleProcessMaterial.new()
	p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.95, 0.06, 0.4)
	p.direction = Vector3(0, 1, -0.4)
	p.spread = 55.0
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 2.6
	p.gravity = Vector3(0, -1.3, 0)
	p.damping_min = 0.8
	p.damping_max = 1.8
	p.scale_min = 0.6
	p.scale_max = 1.6
	p.angle_max = 360.0
	g.process_material = p
	var q := QuadMesh.new()
	q.size = Vector2(1.1, 1.1)
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/powder_snow.gdshader")
	q.material = m
	g.draw_pass_1 = q
	add_child(g)
	return g


func _apply() -> void:
	_autumn = int(Settings.value("season")) == AUTUMN
	var before := winter
	winter = int(Settings.value("season")) == WINTER
	_limit = _measured if is_finite(_measured) else float(Settings.SNOWS[Settings.value("snow")][1])
	RenderingServer.global_shader_parameter_set("autumn", 1.0 if _autumn else 0.0)
	_cover()
	Plants.drop_leaves(winter)
	for l: Array in _clouds.values():
		l[0].visible = _autumn
		l[1].visible = _autumn
		l[2].visible = winter
	if winter != before:
		_world.scenery.cover_with_snow()
	_world.day_cycle.update_state(true)


## The real weather brings its own snow line, see live_weather.gd; INF gives back the one that was chosen.
func measure(limit: float) -> void:
	if limit != _measured:
		_measured = limit
		_apply()


## Altitude of the first patches of snow (m).
func snow_line() -> float:
	return _limit


## Fresh snow on the ground (see weather.gd) and altitude above which it snows instead of raining (m).
func lay(fresh: float, falling: float) -> void:
	_falling = falling
	RenderingServer.global_shader_parameter_set("snowfall", Vector4(falling, fresh, 0.0, 0.0))
	if fresh != _fresh:
		_fresh = fresh
		_cover()


func _cover() -> void:
	var x0 := _world.day_cycle.frame().position.x
	RenderingServer.global_shader_parameter_set("snow_cover", Vector4(1.0 if winter else 0.0, _limit - _fresh, RISE.x - x0, RISE.y - x0))


## Thickness of the snow cover at this altitude: 0 at the snow line, 1 when everything is covered. Same formula as in
## snow.gdshaderinc.
func snow_coat(altitude: float) -> float:
	return clampf((altitude - _limit + _fresh) / 600.0, -1.0, 1.6) if winter else 0.0


## Snow on the roads at this place in the game, from 0 to 1. Same formula as in snow.gdshaderinc.
func road_snow(p: Vector3) -> float:
	if not winter:
		return 0.0
	var low := lerpf(1490.0, 1110.0, smoothstep(RISE.x, RISE.y, p.x + _world.offset.x)) + maxf(_limit - LOW_LIMIT, 0.0) - _fresh
	var r := clampf((p.y - low) / 460.0, 0.0, 1.0) * smoothstep(0.0, 0.5, snow_coat(p.y))
	if r <= 0.0:
		return 0.0
	return r * (1.0 - shelter(p))


## Share of a place that a tunnel or a gallery covers (0 to 1).
func shelter(p: Vector3) -> float:
	var x := _slot(p, _shelters)
	return smoothstep(0.15, 0.75, _shelters.get_pixelv(x).r) if x.x >= 0 else 0.0


## Share of what falls from the sky as snow rather than rain at this altitude. Same formula as in snow.gdshaderinc.
func frozen(altitude: float) -> float:
	return smoothstep(-210.0, 0.0, altitude - _falling)


## Snow under a wheel: x, what makes it slide; y, what slows it down. loose: 0 on a road, 1 in a meadow.
func under_wheel(p: Vector3, loose: float) -> Vector2:
	if not winter:
		return Vector2.ZERO
	var r := road_snow(p)
	var meadow := smoothstep(0.0, 0.6, snow_coat(p.y))
	return Vector2(lerpf(r * smoothstep(0.0, 0.7, r), meadow * 0.8, loose), lerpf(r * 0.12, meadow, loose))


## Share of white ground around the car.
func white_ground() -> float:
	return smoothstep(0.0, 0.9, snow_coat(_world.world_position().y)) if winter else 0.0


## Cell of the map that contains a point of the game; (-1, -1) outside.
func _slot(p: Vector3, map: Image) -> Vector2i:
	var c := _world.day_cycle.frame()
	var x := Vector2i(((Vector2(p.x, p.z) + Vector2(_world.offset.x, _world.offset.z) - c.position) / c.size) * Vector2(map.get_size()))
	return x if Rect2i(Vector2i.ZERO, map.get_size()).has_point(x) else Vector2i(-1, -1)


## Tree cover around a point of the game: x, broadleaved; y, larches (0 to 1).
func cover(p: Vector3) -> Vector2:
	var x := _slot(p, _map)
	if x.x < 0:
		return Vector2.ZERO
	var k := _map.get_pixelv(x)
	return Vector2(k.r, k.g)


func _process(delta: float) -> void:
	_wait -= delta
	var review := _wait <= 0.0
	if review:
		_wait = 0.2
	for j in _world.players:
		_raise_powder(j)
		_drop_leaves(j, review)


func _drop_leaves(j: Player, review: bool) -> void:
	var fall: GPUParticles3D = _clouds[j][0]
	var wake: GPUParticles3D = _clouds[j][1]
	if not _autumn:
		fall.emitting = false
		wake.emitting = false
		return
	var cam := j.camera
	var v := j.car
	var ahead := -cam.global_basis.z * Vector3(1, 0, 1)
	fall.global_position = cam.global_position + ahead.normalized() * 13.0 + v.linear_velocity * 0.8 + Vector3.UP * 5.0
	wake.global_transform = _behind(v, 0.2, 0.12)
	if not review:
		return
	var outside := 1.0 - clampf(j.tunnel * 20.0, 0.0, 1.0)
	var here := cover(cam.global_position)
	var f := clampf(here.x * 1.6 + here.y * 0.5, 0.0, 1.0) * outside
	fall.emitting = f > 0.03
	fall.amount_ratio = maxf(f, 0.03)
	var under := cover(v.global_position)
	var fast := smoothstep(5.0, 22.0, v.linear_velocity.length())
	f = clampf(under.x * 1.8 + under.y * 0.4, 0.0, 1.0) * fast * outside * (1.0 if v.ground_contact().length() > 0.1 else 0.0)
	wake.emitting = f > 0.04
	wake.amount_ratio = maxf(f, 0.04)


## A place close behind a car, turned like it. distance: from the bumper; height: above the road (m).
static func _behind(car: Car, distance: float, height: float) -> Transform3D:
	var place := car.global_position + car.global_basis.z * (car.middle - car.half_size.y - distance) + Vector3.UP * height
	return Transform3D(car.global_basis.orthonormalized(), place)


## The snow stirred up by the car, all the more so as it goes fast and the road is white.
func _raise_powder(j: Player) -> void:
	var v := j.car
	var powder_snow: GPUParticles3D = _clouds[j][2]
	var f := 0.0
	if winter:
		var pace := v.linear_velocity.length()
		f = v.running_gear.snow.x * clampf(smoothstep(4.0, 24.0, pace) + 0.8 * v.running_gear.slides * smoothstep(1.0, 6.0, pace), 0.0, 1.0)
		powder_snow.global_transform = _behind(v, 0.1, 0.18)
	powder_snow.emitting = f > 0.03
	powder_snow.amount_ratio = maxf(f, 0.03)
