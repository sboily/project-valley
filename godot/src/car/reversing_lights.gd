class_name ReversingLights
extends Node3D
## The two white lamps at the back of a car, lit while it is in reverse gear, and what they throw on the road at night.

const THICKNESS := 0.012  ## of the glass (m)
const SUNK := 0.004  ## how deep its edge goes into the bodywork (m)
const POINTS := 28  ## around a lens
const TINT := Color(1.0, 0.97, 0.90)
const LIT := 9.0  ## strength of the lamps
const BY_DAY := 0.6  ## share of the halo that shows in daylight
const REACH := 13.0  ## (m)

var lit := false
var _lenses := MeshInstance3D.new()
var _halos := MeshInstance3D.new()
var _beam := SpotLight3D.new()


## sheet: of the car, see garage.gd; layer: render layer of its bodywork, which the beam leaves out.
func _init(sheet: Dictionary, layer: int) -> void:
	var lamp: Array = sheet.reversing
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lights: Array[Array] = []
	for side: float in [1.0, -1.0]:
		var place: Vector3 = lamp[0] * Vector3(side, 1, 1)
		var slope: Vector2 = lamp[2] * Vector2(side, 1)
		var facing := Basis.from_euler(Vector3(-deg_to_rad(slope.y), PI - deg_to_rad(slope.x), 0.0))
		_add_lens(surface, Transform3D(facing, place - facing.z * SUNK), lamp[1])
		lights.append([place + facing.z * 0.03, facing.z, Color(TINT, 0.0) * 1.5, 0.36, 2.0])
	_lenses.mesh = surface.commit()
	_lenses.material_override = _glass()
	_lenses.layers = layer
	_halos.mesh = LampGlow.halos(lights)
	_halos.material_override = LampGlow.halo()
	_halos.extra_cull_margin = 2.0
	for part: MeshInstance3D in [_lenses, _halos]:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(part)
	_lenses.visibility_range_end = 150.0
	_beam.transform = Transform3D(Basis.looking_at(Vector3(0, -0.45, -1)), Vector3(0, lamp[0].y, lamp[0].z - 0.15))
	_beam.spot_range = REACH
	_beam.spot_angle = 78.0
	_beam.spot_angle_attenuation = 1.6
	_beam.spot_attenuation = 1.2
	_beam.light_color = TINT
	_beam.light_energy = 6.0
	_beam.light_specular = 0.3
	_beam.light_cull_mask = 0xFFFFF & ~(layer | Car.INSIDE_LAYERS[0] | Car.INSIDE_LAYERS[1])
	add_child(_beam)
	_show(false)


## A shallow dome over a rounded rectangle, or over a disc if it is as high as it is wide. Its axis is z.
static func _add_lens(surface: SurfaceTool, place: Transform3D, half_size: Vector2) -> void:
	const RINGS: Array[Vector3] = [Vector3(1.0, 0.0, 2.0), Vector3(0.88, 0.75, 0.6), Vector3(0.0, 1.0, 0.0)]  # share of the size, share of the thickness, slope
	var power := 1.0 if half_size.x == half_size.y else 0.5
	for i in POINTS:
		for ring in RINGS.size() - 1:
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1)]:
				var angle := TAU * (i + corner.y) / POINTS
				var way := Vector2(cos(angle), sin(angle))
				var edge := way.sign() * Vector2(pow(absf(way.x), power), pow(absf(way.y), power)) * half_size
				var shape := RINGS[ring + corner.x]
				surface.set_normal((place.basis * Vector3(way.x * shape.z, way.y * shape.z, 1.0)).normalized())
				surface.add_vertex(place * Vector3(edge.x * shape.x, edge.y * shape.x, (THICKNESS + SUNK) * shape.y))


static func _glass() -> ShaderMaterial:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.62, 0.63, 0.65)
	material.roughness = 0.16
	material.emission_enabled = true
	material.emission = TINT
	return Materials.relight(material)


## on: the car is in reverse; dark: enough for headlights.
func update(on: bool, dark: bool) -> void:
	if on != lit or _beam.visible != (on and dark):
		lit = on
		_show(dark)


func _show(dark: bool) -> void:
	(_lenses.material_override as ShaderMaterial).set_shader_parameter("lamp_strength", LIT if lit else 0.02)
	_halos.visible = lit
	_halos.set_instance_shader_parameter("lit", 1.0 if dark else BY_DAY)
	_beam.visible = lit and dark
