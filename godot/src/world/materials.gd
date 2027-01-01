class_name Materials
## Materials shared by all the tiles, found from the name given in Blender.

const PHOTOS := "res://assets/textures/materials/"
const SURFACES := "res://assets/textures/surfaces/"
const BRIGHTNESS := 0.6  ## darkens the aerial photos, already lit by the sun

## Plain materials: colour, metal, roughness.
const PLAIN: Dictionary[String, Array] = {
	"steel": [Color(0.56, 0.57, 0.58), 0.85, 0.42],
	"light_pole": [Color(0.09, 0.10, 0.11), 0.3, 0.5],
	"lamp_warm": [Color(1, 0.72, 0.42), 0.0, 0.5],
	"lamp_neutral": [Color(1, 0.90, 0.74), 0.0, 0.5],
	"lamp_white": [Color(0.93, 0.97, 1), 0.0, 0.5],
	"orange": [Color(0.80, 0.24, 0.03), 0.0, 0.45],
	"fan": [Color(0.50, 0.52, 0.54), 0.6, 0.45],
	"delineator": [Color(0.78, 0.78, 0.76), 0.0, 0.6],
	"red": [Color(0.55, 0.02, 0.03), 0.0, 0.5],
	"dark": [Color(0.02, 0.02, 0.02), 0.0, 0.5],
	"pool_water": [Color(0.05, 0.09, 0.09), 0.2, 0.05],
}
## Materials with a shader of their own: shader, then the pictures it reads (parameter -> file).
const SPECIAL: Dictionary[String, Array] = {
	"paint": ["road_paint", {}],
	"signs": ["sign", {board = PHOTOS + "signs.png"}],
	"lights": ["traffic_light", {}],
	"water": ["water", {waves = SURFACES + "waves.png"}],
	"snowdrift": ["snowdrift", {}],
	"v_lacquer": ["lacquer", {}],
	"v_fence": ["wire_fence", {}],
	"v_glass": ["window_panes", {}],
	"shop_signs": ["plain", {image = PHOTOS + "shop_signs_c.png", lamp_image = PHOTOS + "shop_signs_c.png"}],
}
## Grounds that mix several surfaces: shader, then the surfaces (parameter -> file), each with its colours and normals.
const MIXED: Dictionary[String, Array] = {
	"roadway": ["road", {new = "asphalt", worn = "worn_asphalt"}],
	"parking": ["parking", {new = "asphalt", worn = "worn_asphalt", gravel = "gravel", pebbles = "scree"}],
	"track": ["track", {gravel = "gravel", pebbles = "scree", earth = "dirt", grass = "grass"}],
	"ground": ["ground", {grass = "grass", meadow = "meadow", forest = "forest", rock = "rock", scree = "scree", earth = "dirt", grit = "gravel", paving = "cobble", asphalt = "asphalt"}],
}
## Le Monêtier: neutral photos (average lightness 0.55) tinted by the vertex colours, UVs in metres; here the real size
## of the photo.
const VILLAGE: Dictionary[String, float] = {"v_plaster": 3.0, "v_wood": 2.0, "v_stone": 2.5, "v_metal": 3.0, "v_ribbed": 4.0, "v_shingle": 3.2, "v_slate": 3.0}
## The same under a roof, where neither rain nor snow gets.
const INDOORS: Dictionary[String, String] = {"in_plaster": "v_plaster", "in_wood": "v_wood", "in_stone": "v_stone"}
## Tunnel linings: photo, then settings of tunnel.gdshader.
const TUNNELS: Dictionary[String, Array] = {
	"tun_rock": ["tun_rock", {period = 16.0, fine_period = 3.2, relief = 1.5, water = 1.0, tint = Vector3(0.62, 0.60, 0.58), dirt = 0.8}],
	"tun_stone": ["tun_stone", {period = 2.56, turned = true, relief = 1.3, water = 0.5, tint = Vector3(1.25, 1.18, 1.05), dirt = 0.8}],
	"tun_sprayed": ["tun_sprayed", {period = 2.56, fine_period = 6.4, relief = 1.2, water = 0.9, tint = Vector3(0.56, 0.585, 0.65)}],
	"tun_vault": ["tun_vault", {period = 8.0, rings = 8.0, water = 0.55, tint = Vector3(0.95, 0.96, 0.97)}],
	"tun_formed": ["tun_vault", {period = 2.56, turned = true, water = 0.6, tint = Vector3(0.95, 0.96, 0.95), dirt = 0.7}],
	"tun_tiles": ["tun_tiles", {period = 2.56, turned = true, rings = 8.0, relief = 0.8, shininess = 0.55, water = 0.25, tint = Vector3(0.80, 0.82, 0.84), dirt = 0.75, seams = true}],
	"tun_pavement": ["concrete", {period = 4.0, relief = 0.7, tint = Vector3(0.66, 0.71, 0.88), dirt = 0.35}],
	"tun_worn": ["tun_sprayed", {period = 2.56, fine_period = 6.4, water = 0.6, tint = Vector3(0.50, 0.505, 0.51), dirt = 0.4}],
	"tun_kerb": ["kerb", {period = 2.0, rings = 1.0, tint = Vector3(0.52, 0.54, 0.52), dirt = 0.3}],
}
## Walls, roofs and roadsides: a photo repeated as it is, and what its colours are multiplied by.
const PHOTOGRAPHED: Dictionary[String, Vector3] = {
	"concrete": Vector3(0.95, 0.95, 1.1), "stone": Vector3(0.95, 0.93, 0.9), "kerb": Vector3.ONE, "pavement": Vector3(0.85, 0.85, 0.85),
	"setts": Vector3(1.55, 1.6, 1.65), "lawn": Vector3(0.40, 0.60, 0.42),
	"facade_house": Vector3.ONE, "facade_chalet": Vector3.ONE, "facade_old": Vector3.ONE, "facade_modern": Vector3.ONE, "roof_tile": Vector3.ONE, "roof_slate": Vector3.ONE,
}
const LINING := "tun_lining"  ## tunnel masonry seen from outside

static var _cache: Dictionary[String, Material] = {}
static var _distant: Dictionary[String, ShaderMaterial] = {}  ## one per area of the distant terrain


## To be called once at start-up: tiles are then dressed in background tasks, which only read these lists.
static func prepare() -> void:
	for table: Dictionary in [PLAIN, SPECIAL, MIXED, VILLAGE, TUNNELS, PHOTOGRAPHED]:
		for material_name: String in table:
			named(material_name)
	named(LINING)
	LampGlow.prepare()
	Props.pole()


static func named(material_name: String) -> Material:
	if not _cache.has(material_name):
		_cache[material_name] = _create(material_name)
	return _cache[material_name]


## The signs of a side road, which has its own sheet: those of the route, and more. folder: see branches.gd.
static func signs_of(folder: String) -> Material:
	var material_name := folder + "signs"
	if not _cache.has(material_name):
		var signs: ShaderMaterial = named("signs").duplicate()
		signs.set_shader_parameter("board", load(folder + "textures/materials/signs.png"))
		_cache[material_name] = signs
	return _cache[material_name]


static func _create(material_name: String) -> Material:
	if PLAIN.has(material_name):
		return _plain(material_name)
	if SPECIAL.has(material_name):
		return _special(material_name)
	if MIXED.has(material_name):
		return _mixed(material_name)
	if TUNNELS.has(material_name):
		var tunnel := _photographed("tunnel", TUNNELS[material_name][0])
		_set_all(tunnel, TUNNELS[material_name][1])
		return tunnel
	if VILLAGE.has(material_name):
		var wall := _photographed("plaster" if material_name in ["v_plaster", "v_stone"] else "photo", material_name)
		_set_all(wall, {tint = Vector3.ONE / 0.55, texture_scale = 1.0 / VILLAGE[material_name], relief = 0.45 if material_name == "v_plaster" else 1.0})
		return wall
	if INDOORS.has(material_name):
		var inside := _photographed("photo_indoors", INDOORS[material_name])
		_set_all(inside, {tint = Vector3.ONE / 0.55, texture_scale = 1.0 / VILLAGE[INDOORS[material_name]], relief = 0.6})
		return inside
	if material_name == LINING:
		return _photographed("masonry", "tun_sprayed")
	if PHOTOGRAPHED.has(material_name):
		var photo := _photographed("facade" if material_name.begins_with("facade_") else "photo", material_name)
		_set_all(photo, {tint = PHOTOGRAPHED[material_name], texture_scale = 2.0 if material_name == "pavement" else 1.0})
		return photo
	return null


static func _shaded(shader: String) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/%s.gdshader" % shader)
	return material


static func _set_all(material: ShaderMaterial, settings: Dictionary) -> void:
	for setting: String in settings:
		material.set_shader_parameter(setting, settings[setting])


static func _plain(material_name: String) -> ShaderMaterial:
	var look := PLAIN[material_name]
	var standard := StandardMaterial3D.new()
	standard.albedo_color = look[0]
	standard.metallic = look[1]
	standard.roughness = look[2]
	if material_name.begins_with("lamp_"):
		standard.emission_enabled = true
		standard.emission = look[0]
		standard.emission_energy_multiplier = 7.0
	var material := relight(standard)
	if material_name in ["steel", "light_pole"]:
		material.set_shader_parameter("outside", 1.0)
	if material_name in ["delineator", "red"]:
		material.set_shader_parameter("reflector", 0.5)
	return material


static func _special(material_name: String) -> ShaderMaterial:
	var material := _shaded(SPECIAL[material_name][0])
	var pictures: Dictionary = SPECIAL[material_name][1]
	for parameter: String in pictures:
		material.set_shader_parameter(parameter, load(pictures[parameter]))
	if material_name == "shop_signs":  # lit at night, see night_lights.gd
		_set_all(material, {roughness = 0.55, lamp = Color.WHITE, lamp_strength = 0.0})
	return material


static func _mixed(material_name: String) -> ShaderMaterial:
	var material := _shaded(MIXED[material_name][0])
	var surfaces: Dictionary = MIXED[material_name][1]
	for parameter: String in surfaces:
		material.set_shader_parameter(parameter + "_a", load(SURFACES + surfaces[parameter] + "_a.png"))
		material.set_shader_parameter(parameter + "_n", load(SURFACES + surfaces[parameter] + "_n.png"))
	return material


static func _photographed(shader: String, photo: String) -> ShaderMaterial:
	var material := _shaded(shader)
	if not ResourceLoader.exists(PHOTOS + photo + "_c.jpg"):  # the scenery is older than the game: nothing in it is made of this
		return material
	material.set_shader_parameter("color", load(PHOTOS + photo + "_c.jpg"))
	material.set_shader_parameter("normal_tex", load(PHOTOS + photo + "_n.jpg"))
	material.set_shader_parameter("roughness", load(PHOTOS + photo + "_r.jpg"))
	return material


## Flat roof: the aerial photo itself.
static func flat_roof(photo: Texture2D) -> ShaderMaterial:
	var material := _shaded("plain")
	_set_all(material, {image = photo, tint = Color(BRIGHTNESS, BRIGHTNESS, BRIGHTNESS * 0.82), roughness = 0.95, outside = 1.0})
	return material


static func ground(photo: Texture2D, control_map: Texture2D, relief: Texture2D) -> ShaderMaterial:
	var material: ShaderMaterial = named("ground").duplicate()
	_set_all(material, {photo = photo, control_map = control_map, relief = relief, brightness = BRIGHTNESS})
	return material


## Mountains far away: the original photo, plus the fine terrain of the same area.
static func distant(photo: Texture2D) -> ShaderMaterial:
	var area := photo.resource_path.get_file().get_basename()
	if not _distant.has(area):
		_distant[area] = _shaded("distant")
		var relief: Texture2D = load("res://assets/textures/far_relief/%s.png" % area)
		_set_all(_distant[area], {photo = photo, relief = relief, rock_a = load(SURFACES + "rock_a.png"), brightness = BRIGHTNESS})
	return _distant[area]


## A standard Godot material, rebuilt with the shared lighting (lighting.gdshaderinc).
static func relight(standard: BaseMaterial3D) -> ShaderMaterial:
	const CHANNELS: Array[Vector4] = [Vector4(1, 0, 0, 0), Vector4(0, 1, 0, 0), Vector4(0, 0, 1, 0), Vector4(0, 0, 0, 1), Vector4(0.33, 0.34, 0.33, 0)]
	var material := _shaded("plain_double_sided" if standard.cull_mode == BaseMaterial3D.CULL_DISABLED else "plain")
	material.resource_name = standard.resource_name
	_set_all(material, {
		tint = standard.albedo_color,
		roof_tile = standard.uv1_scale,
		metal = standard.metallic,
		metal_channel = CHANNELS[standard.metallic_texture_channel],
		roughness = standard.roughness,
		roughness_channel = CHANNELS[standard.roughness_texture_channel],
		shininess = standard.metallic_specular,
		relief = standard.normal_scale if standard.normal_enabled else 0.0,
		occlusion_uv2 = 1.0 if standard.ao_on_uv2 else 0.0,
		lamp = standard.emission if standard.emission_enabled else Color.BLACK,
		lamp_strength = standard.emission_energy_multiplier,
		varnish = standard.clearcoat if standard.clearcoat_enabled else 0.0,
		terracotta = 1.0 if standard.emission_texture and standard.resource_name != "Dashboard" else 0.0,
	})
	var pictures := {
		image = standard.albedo_texture,
		metal_image = standard.metallic_texture,
		roughness_image = standard.roughness_texture,
		normal_tex = standard.normal_texture if standard.normal_enabled else null,
		occlusion = standard.ao_texture if standard.ao_enabled else null,
		lamp_image = standard.emission_texture if standard.emission_enabled else null,
	}
	for parameter: String in pictures:
		if pictures[parameter]:
			material.set_shader_parameter(parameter, pictures[parameter])
	return material
