class_name CockpitSurfaces
## Leather, fabric, metal and wood of the cockpits, found from the name that the workshop (cockpit/) gives them.

const FOLDER := "res://assets/cockpit/"

## Colour (reflected light, red, green, blue), roughness, metal, grain, repeats per metre, relief. Then, if any:
## varnish, velvet, lamp, weave, shininess.
const SURFACES: Dictionary[StringName, Array] = {
	leather = [Vector3(0.043, 0.043, 0.047), 0.52, 0.0, "leather", 18.0, 0.5],
	leather_smooth = [Vector3(0.036, 0.036, 0.039), 0.40, 0.0, "leather", 18.0, 0.28],
	leather_tan = [Vector3(0.34, 0.145, 0.055), 0.46, 0.0, "leather", 14.0, 0.5],
	leather_cream = [Vector3(0.52, 0.44, 0.33), 0.5, 0.0, "leather", 14.0, 0.5],
	leather_red = [Vector3(0.27, 0.016, 0.014), 0.46, 0.0, "leather", 14.0, 0.5],
	leather_grey = [Vector3(0.15, 0.15, 0.16), 0.5, 0.0, "leather", 14.0, 0.5],
	alcantara = [Vector3(0.06, 0.06, 0.067), 0.95, 0.0, "velvet", 16.0, 0.5, {velvet = 1.0, shininess = 0.2}],
	fabric_black = [Vector3(0.055, 0.055, 0.06), 0.96, 0.0, "fabric", 26.0, 0.22, {velvet = 0.3, shininess = 0.15}],
	fabric_light = [Vector3(0.42, 0.41, 0.38), 0.96, 0.0, "fabric", 26.0, 0.2, {velvet = 0.15, shininess = 0.15}],
	fabric_grey = [Vector3(0.13, 0.135, 0.145), 0.96, 0.0, "fabric", 24.0, 0.7, {velvet = 0.4, shininess = 0.2}],
	carpet = [Vector3(0.03, 0.03, 0.033), 1.0, 0.0, "velvet", 9.0, 0.9, {shininess = 0.1}],
	plastic = [Vector3(0.036, 0.036, 0.038), 0.55, 0.0, "plastic", 9.0, 0.35],
	plastic_2 = [Vector3(0.055, 0.055, 0.058), 0.42, 0.0, "plastic", 14.0, 0.15],
	gloss_black = [Vector3(0.006, 0.006, 0.007), 0.25, 0.0, "", 1.0, 0.0, {varnish = 1.0}],
	carbon = [Vector3(0.055, 0.056, 0.06), 0.34, 0.3, "carbon", 26.0, 0.35, {varnish = 1.0, weave = 1.0}],
	aluminium = [Vector3(0.40, 0.41, 0.43), 0.36, 1.0, "velvet", 20.0, 0.08],
	chrome = [Vector3(0.8, 0.8, 0.8), 0.1, 1.0, "", 1.0, 0.0],
	brass = [Vector3(0.62, 0.47, 0.24), 0.3, 1.0, "", 1.0, 0.0],
	wood = [Vector3(0.23, 0.095, 0.035), 0.4, 0.0, "fabric", 2.0, 0.05, {varnish = 0.8}],
	ivory = [Vector3(0.60, 0.53, 0.38), 0.28, 0.0, "", 1.0, 0.0, {varnish = 0.5}],
	ivory_black = [Vector3(0.02, 0.018, 0.016), 0.2, 0.0, "", 1.0, 0.0, {varnish = 0.5}],
	rubber = [Vector3(0.022, 0.022, 0.023), 0.8, 0.0, "plastic", 12.0, 0.3],
	joint_black = [Vector3(0.006, 0.006, 0.006), 0.9, 0.0, "", 1.0, 0.0, {shininess = 0.1}],
	grille = [Vector3(0.02, 0.02, 0.021), 0.6, 0.2, "fabric", 14.0, 1.4],
	seam_grey = [Vector3(0.35, 0.36, 0.38), 0.7, 0.0, "", 1.0, 0.0],
	seam_light = [Vector3(0.60, 0.52, 0.40), 0.7, 0.0, "", 1.0, 0.0],
	red = [Vector3(0.55, 0.015, 0.012), 0.4, 0.0, "", 1.0, 0.0, {lamp = Vector3(0.25, 0.004, 0.004)}],
	bright = [Vector3(0.7, 0.7, 0.7), 0.5, 0.0, "", 1.0, 0.0, {lamp = Vector3(0.75, 0.80, 0.85)}],
	white = [Vector3(0.75, 0.75, 0.75), 0.5, 0.0, "", 1.0, 0.0, {lamp = Vector3(0.4, 0.4, 0.4)}],
	lamp_glass = [Vector3(0.62, 0.62, 0.60), 0.3, 0.0, "", 1.0, 0.0],
}


## accent: colour of the stitching, and of any surface that is not in the table.
static func material(surface: String, paint: Color, accent: Color) -> ShaderMaterial:
	var result := ShaderMaterial.new()
	if surface == "paint":
		result.shader = preload("res://shaders/car_body.gdshader")
		result.set_shader_parameter("tint", paint)
		return result
	result.shader = preload("res://shaders/cockpit.gdshader")
	if surface == "sheet_metal":  # metal painted in the colour of the car
		result.set_shader_parameter("tint", _reflected(paint))
		result.set_shader_parameter("roughness", 0.38)
		result.set_shader_parameter("varnish", 0.7)
		return result
	var look: Array = SURFACES.get(surface, [_reflected(accent), 0.6, 0.0, "", 1.0, 0.0])
	result.set_shader_parameter("tint", look[0])
	result.set_shader_parameter("roughness", look[1])
	result.set_shader_parameter("metal", look[2])
	if look[3] != "":
		result.set_shader_parameter("grain", load(FOLDER + look[3] + ".png"))
	result.set_shader_parameter("texture_scale", look[4])
	result.set_shader_parameter("relief", look[5])
	if look.size() > 6:
		for setting: String in look[6]:
			result.set_shader_parameter(setting, look[6][setting])
	return result


static func _reflected(color: Color) -> Vector3:
	var linear := color.srgb_to_linear()
	return Vector3(linear.r, linear.g, linear.b)
