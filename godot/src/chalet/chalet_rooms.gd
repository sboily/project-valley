class_name ChaletRooms
extends Node3D
## What can be seen behind the glass of the chalet: the living room open up to the roof, its fire, the kitchen and the gallery
## above. Same axes as chalet_house.gd.

const WALL := 0.28  ## thickness of the walls (m)
const BACK := -7.7  ## wall between the living room and the bedrooms (m)
const GALLERY := 2.62  ## height of its floor (m)
const HEARTH := Vector3(-3.3, 0.55, -7.05)  ## middle of the fire
const FIREPLACE := Vector2(1.15, 0.95)  ## half its width, and how far it stands out (m)
const PINE := Color(0.50, 0.30, 0.15)
const FLOOR := Color(0.25, 0.13, 0.06)
const WHITE := Color(0.78, 0.69, 0.55)
const STONE := Color(0.40, 0.36, 0.31)
const LINEN := Color(0.47, 0.42, 0.34)
const RED := Color(0.26, 0.03, 0.025)
const TABLE := Color(0.20, 0.10, 0.045)
const LAMPS: Array[Vector3] = [Vector3(3.1, 1.95, -4.55), Vector3(3.1, 1.95, -3.35), Vector3(3.1, 1.95, -2.15)]  ## over the table

static var _paint: ShaderMaterial
static var _indoor_paint: ShaderMaterial
static var _bulb: ShaderMaterial  ## brighter at night

var _ceiling := OmniLight3D.new()
var _fire := OmniLight3D.new()
var _spill := OmniLight3D.new()  ## what goes out through the glass, on the terrace
var _lit := 0.0
var _time := 0.0


## Of what is painted outside.
static func paint() -> ShaderMaterial:
	if _paint == null:
		_paint = ShaderMaterial.new()
		_paint.shader = preload("res://shaders/lift.gdshader")
	return _paint


static func bulb() -> ShaderMaterial:
	if _bulb == null:
		var white := StandardMaterial3D.new()
		white.albedo_color = Color(0.95, 0.90, 0.80)
		white.roughness = 0.6
		white.emission_enabled = true
		white.emission = Color(1.0, 0.72, 0.40)
		_bulb = Materials.relight(white)
	return _bulb


func build() -> void:
	if _indoor_paint == null:
		_indoor_paint = ShaderMaterial.new()
		_indoor_paint.shader = preload("res://shaders/furniture.gdshader")
	var shapes := TexturedShapes.new()
	_add_shell(shapes)
	_add_gallery(shapes)
	_add_fireplace(shapes)
	_show(shapes.mesh())
	_show(_furniture().mesh(_indoor_paint))
	_show(_bulbs().mesh(bulb()))
	_show(_flames()).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_light(_ceiling, Vector3(0.6, 3.5, -3.6), Color(1.0, 0.76, 0.50), 11.0)
	_light(_fire, HEARTH + Vector3(0, 0.25, 0.75), Color(1.0, 0.45, 0.16), 7.0)
	_light(_spill, Vector3(0.0, 2.3, 1.7), Color(1.0, 0.72, 0.44), 7.5)
	light_up(0.0)


func _show(mesh: Mesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.visibility_range_end = ChaletSite.SMALL * 1.5
	add_child(node)
	return node


func _light(lamp: OmniLight3D, place: Vector3, colour: Color, reach: float) -> void:
	lamp.position = place
	lamp.light_color = colour
	lamp.omni_range = reach
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = ChaletSite.SMALL * 0.8
	lamp.distance_fade_length = 40.0
	add_child(lamp)


## share: 1 at night.
func light_up(share: float) -> void:
	_lit = share
	_ceiling.light_energy = lerpf(0.5, 2.4, share)
	_spill.light_energy = 0.9 * share
	_spill.visible = share > 0.01
	bulb().set_shader_parameter("lamp_strength", lerpf(0.5, 3.2, share))


func _process(delta: float) -> void:
	_time += delta
	_fire.light_energy = lerpf(0.9, 1.9, _lit) * (0.82 + 0.12 * sin(_time * 9.1) * sin(_time * 5.3 + 1.0) + 0.06 * sin(_time * 23.0))


# ------------------------------------------------------------------ the rooms

func _add_shell(shapes: TexturedShapes) -> void:
	var x := ChaletHouse.HALF - WALL
	var deep := -ChaletHouse.DEPTH + WALL
	var front := -0.25
	shapes.lay("in_wood", [Vector3(-x, 0.01, front), Vector3(x, 0.01, front), Vector3(x, 0.01, BACK), Vector3(-x, 0.01, BACK)], FLOOR, Vector3.BACK)
	for side: float in [1.0, -1.0]:
		var wall := x * side
		var top := ChaletHouse.EAVES + WALL * ChaletHouse.PITCH - 0.12
		var near := deep if side > 0.0 else front
		var far := front + deep - near
		shapes.face("in_plaster", [Vector3(wall, 0, near), Vector3(wall, 0, far), Vector3(wall, top, far), Vector3(wall, top, near)], WHITE)  # seen from inside
		# boards under the roof
		var ridge := ChaletHouse.RIDGE - 0.12
		var slope: Array[Vector3] = [Vector3(wall, top, front), Vector3(0, ridge, front), Vector3(0, ridge, deep), Vector3(wall, top, deep)]
		if side < 0.0:
			slope.reverse()
		shapes.lay("in_wood", slope, PINE, Vector3.BACK)
		for z: float in [-2.0, -4.4, -6.8]:
			shapes.beam("in_wood", Vector3(wall, top - 0.16, z), Vector3(0, ridge - 0.16, z), Vector2(0.16, 0.24), TABLE)
	for z: float in [-2.0, -4.4, -6.8]:
		shapes.beam("in_wood", Vector3(-2.9, 5.0, z), Vector3(2.9, 5.0, z), Vector2(0.14, 0.2), TABLE)
	shapes.front("in_plaster", Vector2(-x, 0), Vector2(x, GALLERY - 0.2), BACK, WHITE)
	# at the back of the gallery
	shapes.face("in_wood", [
		Vector3(-x, GALLERY, deep), Vector3(x, GALLERY, deep), Vector3(x, ChaletHouse.EAVES, deep), Vector3(0, ChaletHouse.RIDGE - 0.1, deep),
		Vector3(-x, ChaletHouse.EAVES, deep),
	], PINE)


func _add_gallery(shapes: TexturedShapes) -> void:
	var x := ChaletHouse.HALF - WALL
	var edge := BACK + 1.1
	var wall := -ChaletHouse.DEPTH
	var under := GALLERY - 0.18
	shapes.lay("in_wood", [Vector3(-x, GALLERY, edge), Vector3(x, GALLERY, edge), Vector3(x, GALLERY, wall), Vector3(-x, GALLERY, wall)], FLOOR, Vector3.RIGHT)
	shapes.lay("in_wood", [Vector3(-x, under, wall), Vector3(x, under, wall), Vector3(x, under, edge), Vector3(-x, under, edge)], PINE, Vector3.RIGHT)
	shapes.beam("in_wood", Vector3(-x, GALLERY - 0.1, edge), Vector3(x, GALLERY - 0.1, edge), Vector2(0.14, 0.3), TABLE)
	for run: Vector2 in [Vector2(-x, HEARTH.x - FIREPLACE.x), Vector2(HEARTH.x + FIREPLACE.x, x)]:
		shapes.beam("in_wood", Vector3(run.x, GALLERY + 1.0, edge), Vector3(run.y, GALLERY + 1.0, edge), Vector2(0.09, 0.08), TABLE)
		var count := ceili((run.y - run.x) / 0.16)
		for k in count + 1:
			var post := lerpf(run.x, run.y, float(k) / count)
			shapes.beam("in_wood", Vector3(post, GALLERY, edge), Vector3(post, GALLERY + 1.0, edge), Vector2(0.035, 0.05), TABLE)
	# a steep stair along the right-hand wall
	for k in 11:
		var step := Vector3(4.75, GALLERY * (k + 1) / 12.0, edge + 2.65 - k * 0.24)
		shapes.beam("in_wood", step + Vector3(-0.42, 0, 0), step + Vector3(0.42, 0, 0), Vector2(0.26, 0.05), TABLE * 1.3)
	for side: float in [-0.45, 0.45]:
		shapes.beam("in_wood", Vector3(4.75 + side, 0.05, edge + 2.9), Vector3(4.75 + side, GALLERY, edge), Vector2(0.05, 0.24), TABLE)


## Of stone, up to the roof.
func _add_fireplace(shapes: TexturedShapes) -> void:
	var x := HEARTH.x
	var front := BACK + FIREPLACE.y
	var half := FIREPLACE.x
	var top := ChaletHouse.roof_height(x) - 0.1
	for side: float in [1.0, -1.0]:
		var post := x + side * (half - 0.16)
		shapes.box("in_stone", Vector3(post - 0.32, 0, BACK), Vector3(post + 0.32, 1.35, front), STONE)
	shapes.box("in_stone", Vector3(x - half - 0.16, 1.35, BACK), Vector3(x + half + 0.16, 1.75, front), STONE)
	shapes.box("in_wood", Vector3(x - half - 0.3, 1.75, BACK), Vector3(x + half + 0.3, 1.88, front + 0.16), TABLE)
	shapes.box("in_stone", Vector3(x - half + 0.15, 1.88, BACK - 0.2), Vector3(x + half - 0.15, top, front - 0.25), STONE)
	shapes.box("in_stone", Vector3(x - half - 0.2, 0, BACK), Vector3(x + half + 0.2, 0.28, front + 0.35), STONE * 0.8)
	shapes.front("in_stone", Vector2(x - half, 0.28), Vector2(x + half, 1.35), BACK + 0.05, Color(0.035, 0.03, 0.027))


# ------------------------------------------------------------------ furniture

func _furniture() -> PaintedShapes:
	var shapes := PaintedShapes.new()
	_add_sofa(shapes)
	_add_dining(shapes)
	_add_kitchen(shapes)
	_add_small_things(shapes)
	return shapes


## Around a rug, in front of the fire.
func _add_sofa(shapes: PaintedShapes) -> void:
	shapes.use(Color(0.30, 0.25, 0.19), 0.0, 0.95).box(Vector3(-2.9, 0.025, -4.3), Vector3(3.6, 0.03, 2.8))
	shapes.use(RED, 0.0, 0.95).box(Vector3(-2.9, 0.03, -4.3), Vector3(3.3, 0.03, 2.5))
	shapes.use(LINEN, 0.0, 0.9)
	shapes.box(Vector3(-4.72, 0.24, -4.1), Vector3(0.92, 0.36, 2.9))  # the sofa, along the left-hand wall
	shapes.box(Vector3(-5.1, 0.6, -4.1), Vector3(0.24, 0.5, 2.9))
	for z: float in [-5.5, -2.7]:
		shapes.box(Vector3(-4.72, 0.42, z), Vector3(0.95, 0.42, 0.2))
	for k in 3:
		shapes.use(LINEN * 1.12, 0.0, 0.9).box(Vector3(-4.62, 0.49, -5.0 + k * 0.9), Vector3(0.74, 0.16, 0.86))
	for k in 4:
		var cushion: Color = [RED, Color(0.30, 0.25, 0.19), Color(0.06, 0.10, 0.09), RED][k]
		shapes.use(cushion, 0.0, 0.9).box(Vector3(-4.86, 0.72, -5.15 + k * 0.7), Vector3(0.16, 0.38, 0.42), Basis(Vector3.BACK, 0.25))
	# an armchair that looks at the mountain
	var turned := Basis(Vector3.UP, 0.5)
	for part: Array in [
		[Vector3(0, 0.27, 0), Vector3(0.8, 0.34, 0.8)], [Vector3(0, 0.7, -0.36), Vector3(0.8, 0.66, 0.16)],
		[Vector3(-0.42, 0.42, 0), Vector3(0.14, 0.5, 0.8)], [Vector3(0.42, 0.42, 0), Vector3(0.14, 0.5, 0.8)],
	]:
		shapes.use(Color(0.11, 0.055, 0.03), 0.0, 0.6).box(Vector3(-0.75, 0, -5.2) + turned * (part[0] as Vector3), part[1], turned)
	# the low table: a slab of wood, a book, two mugs
	shapes.use(TABLE, 0.0, 0.45).box(Vector3(-2.9, 0.36, -4.2), Vector3(0.75, 0.08, 1.35))
	for x: float in [-3.15, -2.65]:
		for z: float in [-4.7, -3.7]:
			shapes.box(Vector3(x, 0.17, z), Vector3(0.07, 0.32, 0.07))
	shapes.use(Color(0.02, 0.06, 0.14), 0.0, 0.5).box(Vector3(-2.95, 0.415, -4.45), Vector3(0.2, 0.03, 0.28), Basis(Vector3.UP, 0.3))
	for z: float in [-4.0, -3.82]:
		shapes.use(Color(0.6, 0.57, 0.5), 0.0, 0.3).tube(Vector3(-2.8, 0.4, z), Vector3(-2.8, 0.5, z), 0.045, 0.045, 10)


func _add_dining(shapes: PaintedShapes) -> void:
	shapes.use(TABLE * 1.2, 0.0, 0.4).box(Vector3(3.1, 0.75, -3.35), Vector3(1.0, 0.07, 2.9))
	for x: float in [2.72, 3.48]:
		for z: float in [-4.6, -2.1]:
			shapes.box(Vector3(x, 0.36, z), Vector3(0.1, 0.72, 0.1))
	for side: float in [1.0, -1.0]:
		for k in 3:
			var seat := Vector3(3.1 + side * 0.78, 0.45, -4.3 + k * 0.95)
			shapes.use(PINE * 0.8, 0.0, 0.5).box(seat, Vector3(0.42, 0.05, 0.44))
			shapes.box(seat + Vector3(side * 0.2, 0.3, 0), Vector3(0.04, 0.55, 0.42))
			for x: float in [-0.17, 0.17]:
				for z: float in [-0.18, 0.18]:
					shapes.box(seat + Vector3(x, -0.23, z), Vector3(0.04, 0.44, 0.04))
	shapes.use(Color(0.58, 0.55, 0.48), 0.0, 0.35).tube(Vector3(3.1, 0.79, -3.35), Vector3(3.1, 0.88, -3.35), 0.12, 0.2, 14)
	for k in 5:
		var place := Vector3(3.1 + 0.08 * cos(k * 1.3), 0.92, -3.35 + 0.08 * sin(k * 1.3))
		shapes.use([Color(0.42, 0.03, 0.02), Color(0.35, 0.22, 0.02)][k % 2], 0.0, 0.4).egg(place, Vector3.ONE * 0.09)
	for lamp in LAMPS:
		shapes.use(PaintedShapes.DARK, 0.3, 0.5).tube(lamp + Vector3(0, 0.16, 0), Vector3(lamp.x, 4.9, lamp.z), 0.008, 0.008, 4)
		shapes.tube(lamp + Vector3(0, 0.0, 0), lamp + Vector3(0, 0.2, 0), 0.19, 0.05, 14)


## Under the gallery, along the back wall.
func _add_kitchen(shapes: PaintedShapes) -> void:
	shapes.use(Color(0.07, 0.10, 0.09), 0.0, 0.5).box(Vector3(1.35, 0.44, BACK + 0.32), Vector3(4.4, 0.88, 0.62))
	shapes.use(PINE, 0.0, 0.4).box(Vector3(1.35, 0.91, BACK + 0.33), Vector3(4.5, 0.05, 0.68))
	shapes.use(Color(0.07, 0.10, 0.09), 0.0, 0.5).box(Vector3(1.35, 1.95, BACK + 0.18), Vector3(4.4, 0.62, 0.34))
	for k in 7:
		shapes.use(Color(0.45, 0.33, 0.14), 0.7, 0.35).box(Vector3(-0.6 + k * 0.65, 0.72, BACK + 0.645), Vector3(0.14, 0.02, 0.02))
		shapes.box(Vector3(-0.6 + k * 0.65, 1.72, BACK + 0.36), Vector3(0.14, 0.02, 0.02))
	shapes.use(PaintedShapes.STEEL, 0.8, 0.3).box(Vector3(0.9, 0.945, BACK + 0.34), Vector3(0.6, 0.015, 0.42))
	shapes.rod([Vector3(0.9, 0.95, BACK + 0.12), Vector3(0.9, 1.25, BACK + 0.12), Vector3(0.9, 1.25, BACK + 0.3)], 0.014)
	for k in 4:  # jars
		var foot := Vector3(2.1 + k * 0.17, 0.935, BACK + 0.16)
		shapes.use([RED, LINEN, Color(0.35, 0.22, 0.02), LINEN][k], 0.0, 0.3).tube(foot, foot + Vector3.UP * (0.185 - 0.02 * k), 0.06, 0.06, 10)


## Logs beside the fire, a picture, old skis on the wall, a plant in front of the glass.
func _add_small_things(shapes: PaintedShapes) -> void:
	for row in 4:
		for k in 4:
			var log_end := Vector3(-1.85 + k * 0.15 + (row % 2) * 0.07, 0.36 + row * 0.135, BACK + 0.12)
			shapes.use(Color(0.30, 0.17, 0.08) if k % 2 else Color(0.20, 0.11, 0.05), 0.0, 0.8).tube(log_end, log_end + Vector3(0, 0, 0.42), 0.07, 0.07, 8)
	shapes.use(PaintedShapes.DARK, 0.3, 0.5).box(Vector3(-1.6, 0.28, BACK + 0.33), Vector3(0.75, 0.03, 0.45))
	for side: float in [-1.0, 1.0]:
		var turned := Basis(Vector3.BACK, side * 0.30)
		shapes.use(Color(0.42, 0.20, 0.05), 0.0, 0.35).box(Vector3(HEARTH.x, 3.2, BACK + FIREPLACE.y - 0.22), Vector3(0.085, 2.0, 0.02), turned)
	shapes.use(TABLE, 0.0, 0.5).box(Vector3(-5.26, 2.0, -4.1), Vector3(0.04, 0.95, 1.5))
	shapes.use(Color(0.22, 0.30, 0.38), 0.0, 0.6).box(Vector3(-5.23, 2.0, -4.1), Vector3(0.02, 0.82, 1.37))
	var peaks := [Vector3(-5.21, 1.62, -3.5), Vector3(-5.21, 1.62, -4.7), Vector3(-5.21, 2.3, -4.2), Vector3(-5.21, 2.05, -3.9)]
	shapes.use(Color(0.55, 0.57, 0.6), 0.0, 0.6).polygon(peaks)
	shapes.use(Color(0.24, 0.12, 0.06), 0.0, 0.8).tube(Vector3(-4.7, 0.02, -0.95), Vector3(-4.7, 0.42, -0.95), 0.17, 0.23, 12)
	for k in 11:
		var out := Vector3(cos(k * 2.4), 0, sin(k * 2.4))
		var tip := Vector3(-4.7, 1.0 + 0.07 * (k % 5), -0.95) + out * (0.28 + 0.03 * (k % 3))
		shapes.use(Color(0.03, 0.085, 0.025), 0.0, 0.6).tube(Vector3(-4.7, 0.42, -0.95) + out * 0.05, tip, 0.02, 0.055, 4)


func _bulbs() -> PaintedShapes:
	var shapes := PaintedShapes.new()
	for lamp in LAMPS:
		shapes.use(Color.WHITE).egg(lamp + Vector3(0, 0.03, 0), Vector3.ONE * 0.11)
	shapes.egg(Vector3(-5.1, 1.25, -2.3), Vector3(0.26, 0.3, 0.26), 12, 6)
	return shapes


## Three sheets of flames, one behind the other, over the logs.
func _flames() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 3:
		var half := 0.42 - 0.07 * k
		var low := HEARTH + Vector3(0.06 * (k - 1), -0.25, 0.12 * (1 - k))
		var high := 0.72 - 0.1 * k
		for corner: Vector2 in [Vector2(0, 1), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector2(0, 0), Vector2(1, 0)]:
			surface.set_uv(corner)
			surface.set_uv2(Vector2(0.37 * k, 0))
			surface.set_normal(Vector3.BACK)
			surface.add_vertex(low + Vector3((corner.x * 2.0 - 1.0) * half, (1.0 - corner.y) * high, 0))
	var mesh := surface.commit()
	var look := ShaderMaterial.new()
	look.shader = preload("res://shaders/fire.gdshader")
	mesh.surface_set_material(0, look)
	return mesh
