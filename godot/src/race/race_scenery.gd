class_name RaceScenery
extends RefCounted
## What a race adds to the road: the gantries of the start, the checkpoints and the finish, the lights, the chequered
## lines and the grid slots, painted on the road. The gantries go up at once; the paint and the ballast blocks wait for
## the ground to be loaded.

const HIGH := 6.55  ## height of the beam (m)
const RED := Color(1.0, 0.03, 0.02)
const GREEN := Color(0.05, 1.0, 0.25)
const BLUE := Color("1b4f9c")  ## banner of a checkpoint

var _world: World
var _parts: Array[Node3D] = []
var _to_paint: Array[Callable] = []  ## each one returns false as long as the ground is missing
var _lamps: Array[MeshInstance3D] = []
var _switched_off: Material
var _red_material: Material
var _green_material: Material
var _alu: Material
var _black: Material
var _white: Material


func _init(world: World) -> void:
	_world = world
	_alu = _surface(Color(0.62, 0.63, 0.65), 0.38, 0.85)
	_black = _surface(Color(0.014, 0.014, 0.016), 0.55)
	_white = _surface(Color(0.78, 0.78, 0.76), 0.6)
	_switched_off = _surface(Color(0.05, 0.02, 0.02), 0.25)
	_red_material = _surface(Color(0.2, 0.01, 0.01), 0.3, 0.0, RED, 3.2)
	_green_material = _surface(Color(0.01, 0.15, 0.03), 0.3, 0.0, GREEN, 2.4)


## Sets everything up for this race. start_point and finish: in points of the centre line; slots: [point of the centre
## line, offset] of each car.
func set_up(start_point: float, finish: float, direction: float, title: String, slots: Array) -> void:
	put_away()
	_gantry(start_point, direction, tr("START"), tr(title), Look.GREEN.srgb_to_linear(), true)
	_gantry(finish, direction, tr("FINISH"), tr(title), Color(0.014, 0.014, 0.016), false)
	_to_paint.append(_paint_checkers.bind(start_point))
	_to_paint.append(_paint_checkers.bind(finish))
	for p: Array in slots:
		_to_paint.append(_paint_slot.bind(p[0], p[1], direction))


## A checkpoint: a gantry and a line across the road. small: what is written under its number.
func add_checkpoint(u: float, direction: float, text: String, small: String) -> void:
	_gantry(u, direction, text, small, BLUE.srgb_to_linear(), false)
	_to_paint.append(_paint_checkers.bind(u))


func put_away() -> void:
	for p in _parts:
		p.queue_free()
	_parts.clear()
	_lamps.clear()
	_to_paint.clear()


## To be called during a physics step: paints whatever has just got its ground.
func paint_all() -> void:
	_to_paint = _to_paint.filter(func(f: Callable) -> bool: return not f.call())


## The lights of the gantry: how many reds are on, or all green.
func switch_on(reds: int, green := false) -> void:
	for i in _lamps.size():
		_lamps[i].material_override = _green_material if green else _red_material if i < reds else _switched_off


static func _surface(c: Color, rough := 0.6, metal := 0.0, lamp := Color.BLACK, force := 0.0) -> Material:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	if force > 0.0:
		m.emission_enabled = true
		m.emission = lamp
		m.emission_energy_multiplier = force
	return Materials.relight(m)


# -------------------------------------------------------------------- gantry

## Two towers and an aluminium truss beam, a banner, and the lights at the start. The +Z side faces those who arrive.
func _gantry(u: float, direction: float, text: String, title: String, background: Color, lights: bool) -> void:
	var g := Node3D.new()
	var half_width := _world.road_path.half_width(u) + 1.6
	var d := _world.road_path.forward(u) * Vector3(direction, 0, direction)
	g.transform = Transform3D(Basis.looking_at(d.normalized(), Vector3.UP), _world.road_path.point_at(u, 0.0))
	for side in [-1.0, 1.0]:
		_part(g, _lattice(HIGH + 3.2, 0.34), _alu, Vector3(side * half_width, -3.0, 0))
		_box(g, Vector3(0.44, 0.05, 0.44), _alu, Vector3(side * half_width, HIGH + 0.22, 0))
	var beam_bar := _part(g, _lattice(half_width * 2.0 - 0.34, 0.34), _alu, Vector3(-half_width + 0.17, HIGH, 0))
	beam_bar.rotation.z = -PI / 2.0
	var wide := half_width * 2.0 - 0.7
	var y := HIGH - 0.86
	_box(g, Vector3(wide, 1.2, 0.03), _surface(background, 0.75), Vector3(0, y, 0))
	for x in [-0.42, 0.42]:  # straps that hold the banner
		for side in [-1.0, 1.0]:
			_box(g, Vector3(0.05, 0.12, 0.05), _black, Vector3(side * wide * absf(x), HIGH - 0.21, 0))
	var c := 0.3
	for side in [-1.0, 1.0]:  # chequers at each end
		for i in 3:
			for k in 4:
				_box(g, Vector3(c, c, 0.036), _white if (i + k) % 2 == 0 else _black, Vector3(side * (wide / 2.0 - (i + 0.5) * c), y - 0.6 + (k + 0.5) * c, 0))
	for face in [1.0, -1.0]:
		_write(g, text, 0.62, Vector3(0, y + 0.16, face * 0.022), face, wide - 2.4)
		_write(g, title, 0.26, Vector3(0, y - 0.38, face * 0.022), face, wide - 2.4)
	if lights:
		_set_lights(g)
	_world.scenery.add_child(g)
	_parts.append(g)
	_to_paint.append(_weigh_down.bind(u, half_width))


func _set_lights(g: Node3D) -> void:
	var y := HIGH - 1.98
	_box(g, Vector3(2.5, 0.86, 0.22), _black, Vector3(0, y, 0.0))
	for side in [-1.0, 1.0]:
		_box(g, Vector3(0.05, 0.4, 0.05), _alu, Vector3(side * 0.95, y + 0.5, 0.0))
	for i in 3:
		var x := (i - 1) * 0.78
		var glass := CylinderMesh.new()
		glass.top_radius = 0.28
		glass.bottom_radius = 0.28
		glass.height = 0.03
		glass.radial_segments = 28
		var l := _part(g, glass, _switched_off, Vector3(x, y, 0.12))
		l.rotation.x = PI / 2.0
		l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_lamps.append(l)
		var st := SurfaceTool.new()  # the visor: half a tube above the glass
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for k in 14:
			var a := [PI * (k / 14.0 * 1.2 - 0.1), PI * ((k + 1) / 14.0 * 1.2 - 0.1)]
			for face in [1.0, -1.0]:
				var q: Array[Vector3] = []
				for b: Array in [[a[0], 0.0], [a[1], 0.0], [a[1], 0.3], [a[0], 0.3]]:
					q.append(Vector3(cos(b[0]), sin(b[0]), 0) * (0.31 + 0.012 * face) + Vector3(0, 0, b[1]))
				for n in ([0, 1, 2, 0, 2, 3] if face > 0.0 else [0, 2, 1, 0, 3, 2]):
					st.set_normal(Vector3(q[n].x, q[n].y, 0).normalized() * face)
					st.add_vertex(q[n])
		_part(g, st.commit(), _black, Vector3(x, y, 0.11))


## Truss beam with four chords, upright: from the bottom (0) to its length.
func _lattice(length: float, side: float) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bar := func(a: Vector3, b: Vector3, r: float, faces: int) -> void:
		var c := CylinderMesh.new()
		c.top_radius = r
		c.bottom_radius = r
		c.height = a.distance_to(b)
		c.radial_segments = faces
		c.rings = 0
		c.cap_top = false
		c.cap_bottom = false
		st.append_from(c, 0, Transform3D(Basis(Quaternion(Vector3.UP, (b - a).normalized())), (a + b) / 2.0))
	var k := side / 2.0
	var corners: Array[Vector3] = [Vector3(-k, 0, -k), Vector3(k, 0, -k), Vector3(k, 0, k), Vector3(-k, 0, k)]
	var n := roundi(length / (side * 1.15))
	for i in 4:
		bar.call(corners[i], corners[i] + Vector3.UP * length, 0.026, 8)
		for j in n:
			var y0 := Vector3.UP * (length * j / n)
			var y1 := Vector3.UP * (length * (j + 1) / n)
			var crossed := (i + j) % 2 == 0
			bar.call(corners[i] + (y0 if crossed else y1), corners[(i + 1) % 4] + (y1 if crossed else y0), 0.011, 5)
	return st.commit()


func _part(g: Node3D, mesh: Mesh, m: Material, p: Vector3) -> MeshInstance3D:
	var x := MeshInstance3D.new()
	x.mesh = mesh
	x.material_override = m
	x.position = p
	g.add_child(x)
	return x


func _box(g: Node3D, size: Vector3, m: Material, p: Vector3) -> void:
	var b := BoxMesh.new()
	b.size = size
	_part(g, b, m, p)


## Letters on the banner, "high" metres tall, narrowed if the text is too long.
func _write(g: Node3D, text: String, high: float, p: Vector3, face: float, wide: float) -> void:
	var t := Label3D.new()
	t.text = text
	t.font = Look.bold(800)
	t.font_size = 144
	t.outline_size = 0
	var l := Look.bold(800).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 144).x
	t.pixel_size = minf(high / 104.0, wide / l)
	t.modulate = Color(0.93, 0.93, 0.91) * lerpf(1.0, 0.35, _world.day_cycle.night)
	t.modulate.a = 1.0
	t.double_sided = false
	t.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	t.position = p
	t.rotation.y = 0.0 if face > 0.0 else PI
	g.add_child(t)


# ----------------------------------------------------------- on the ground

## The ground at that place of the road (absolute position), or an infinite point if it is not loaded.
func _on_ground(u: float, n: float, high := 2.0, low := 2.0) -> Vector3:
	var q := _world.road_path.point_at(u, n) - _world.offset
	var ray := PhysicsRayQueryParameters3D.create(q + Vector3.UP * high, q + Vector3.DOWN * low, Car.GROUND_LAYER)
	var ground := _world.get_world_3d().direct_space_state.intersect_ray(ray)
	return Vector3.INF if ground.is_empty() else (ground.position as Vector3) + _world.offset


## A concrete block at the foot of each tower.
func _weigh_down(u: float, half_width: float) -> bool:
	if not _on_ground(u, 0.0).is_finite():
		return false
	var d := _world.road_path.forward(u) * Vector3(1, 0, 1)
	var g := Node3D.new()
	g.transform = Transform3D(Basis.looking_at(d.normalized(), Vector3.UP), _world.road_path.point_at(u, 0.0))
	for side in [-1.0, 1.0]:
		var p := _on_ground(u, side * half_width, 3.0, 3.0)
		if p.is_finite():
			_box(g, Vector3(1.0, 0.7, 1.0), _surface(Color(0.42, 0.41, 0.39), 0.95), g.transform.affine_inverse() * p + Vector3.UP * 0.18)
	_world.scenery.add_child(g)
	_parts.append(g)
	return true


## Paints rectangles on the road. Each one: [offset of the left side, of the right side, start, end (m along the
## road)]; false if the ground is missing.
func _bands(u: float, rects: Array, m: Material) -> bool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var origin := _world.road_path.point_at(u, 0.0)
	for r: Array in rects:
		var q: Array[Vector3] = []
		for c: Array in [[r[0], r[2]], [r[0], r[3]], [r[1], r[3]], [r[1], r[2]]]:
			var p := _on_ground(u + c[1] / _world.road_path.spacing, c[0])
			if not p.is_finite():
				return false
			q.append(p - origin + Vector3.UP * 0.016)
		for k in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(q[k])
	var x := MeshInstance3D.new()
	x.mesh = st.commit()
	x.material_override = m
	x.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	x.position = origin
	_world.scenery.add_child(x)
	_parts.append(x)
	return true


static func _paint(c: Color) -> Material:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.8
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return Materials.relight(m)


## The start or finish line: two rows of 50 cm squares.
func _paint_checkers(u: float) -> bool:
	const TILE_SIZE := 0.5
	var n := floori(_world.road_path.half_width(u) * 2.0 / TILE_SIZE)
	var light_ones := []
	var dark_ones := []
	for i in n:
		for k in 2:
			(light_ones if (i + k) % 2 == 0 else dark_ones).append([(i - n / 2.0) * TILE_SIZE, (i + 1 - n / 2.0) * TILE_SIZE, (k - 1) * TILE_SIZE, k * TILE_SIZE])
	return _bands(u, light_ones, _paint(Color(0.72, 0.72, 0.70))) and _bands(u, dark_ones, _paint(Color(0.02, 0.02, 0.022)))


## A grid slot: a line in front of the car and two short returns on the sides.
func _paint_slot(u: float, n: float, direction: float) -> bool:
	const WIDE := 1.25
	const AHEAD := 2.75
	const STROKE := 0.11
	var a := direction * AHEAD
	var b := direction * (AHEAD - STROKE)
	var c := direction * (AHEAD - 0.9)
	return _bands(u, [[n - WIDE, n + WIDE, b, a], [n - WIDE, n - WIDE + STROKE, c, b], [n + WIDE - STROKE, n + WIDE, c, b]], _paint(Color(0.72, 0.72, 0.70)))
