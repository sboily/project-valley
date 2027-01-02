class_name LampGlow
## What lamps look like: the halo seen from the front and the patch of light that headlights throw.

## Half-angle of the headlight cone (degrees).
const OPENING := 44.0

## The plain beam: how far it points down, half-angle of its cone (degrees), share of the strength of the real one.
const TILT := 7.0
const PLAIN_OPENING := 30.0
const PLAIN_STRENGTH := 0.35

static var _halo: ShaderMaterial
static var _beams: Dictionary[bool, Texture2D] = {}


## To be called once at start-up, before anything needs them.
static func prepare() -> void:
	halo()
	beam(false)
	beam(true)


## Lamps seen from the front (halo.gdshader), in a single mesh. Each lamp: place, direction (zero: visible from
## everywhere), colour, radius (m), directivity.
static func halos(lamps: Array[Array]) -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	for l in lamps:
		for c: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			s.set_normal(l[1])
			s.set_color(l[2])
			s.set_uv(c)
			s.set_uv2(Vector2(l[3], l[4]))
			s.add_vertex(l[0])
	return s.commit()


static func halo() -> ShaderMaterial:
	if _halo == null:
		_halo = ShaderMaterial.new()
		_halo.shader = preload("res://shaders/halo.gdshader")
	return _halo


## What a headlight throws, as on a wall. The picture covers the cone of the spotlight (OPENING degrees on either side).
static func beam(full: bool) -> Texture2D:
	const SIDE := 256
	if not _beams.has(full):
		var picture := Image.create_empty(SIDE, SIDE, false, Image.FORMAT_RGB8)
		var edge := tan(deg_to_rad(OPENING))
		for y in SIDE:
			for x in SIDE:
				var place := Vector2((float(x) + 0.5) / SIDE * 2.0 - 1.0, 1.0 - (float(y) + 0.5) / SIDE * 2.0)
				var light := _strength(rad_to_deg(atan(place.x * edge)), rad_to_deg(atan(place.y * edge)), full)
				light *= smoothstep(1.0, 0.86, place.length())
				picture.set_pixel(x, y, Color(light, light * 0.985, light * 0.95).linear_to_srgb())
		_beams[full] = ImageTexture.create_from_image(picture)
	return _beams[full]


## The beam of the cars whose headlights cast no shadow: a soft cone pointed at the road. It does without the picture above, which Godot
## only lays with the help of the shadows: on a lamp without any, that picture puts out the light on a Mac, and on other graphics cards
## it gives values that are not numbers, which blacken the whole screen.
static func make_plain(lamp: SpotLight3D) -> void:
	lamp.light_projector = null
	lamp.shadow_enabled = false
	lamp.rotation.x = deg_to_rad(-TILT)
	lamp.spot_angle = PLAIN_OPENING
	lamp.spot_angle_attenuation = 1.6


## Light sent in a direction, in degrees to the right and upwards. Dipped: a wide sheet cut off sharply at the horizon,
## raised on the right towards the verge. On full beam: a narrow beam far ahead as well.
static func _strength(right: float, up: float, full: bool) -> float:
	var above := up + 0.4 - clampf(right * 0.27, 0.0, 2.6)  # above the cut-off line
	var sheet := 0.85 * _bell(right, 13.0) + 0.48 * _bell(right, 34.0)
	var light := sheet * exp(minf(above, 0.0) / 5.5) * smoothstep(0.5, -0.5, above) + 0.012 * _bell(right, 25.0) * _bell(up, 14.0)
	if full:
		light = minf(light * 0.8 + _bell(right, 9.0) * _bell(up - 0.6, 4.2) + 0.18 * _bell(right, 24.0) * _bell(up, 9.0), 1.0)
	return light


static func _bell(x: float, width: float) -> float:
	return exp(-pow(x / width, 2.0))
