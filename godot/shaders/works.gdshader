shader_type spatial;
// Ribbed sheet, clerestory glazing and the concrete plinth of the industrial halls.
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/snow.gdshaderinc"
#include "res://shaders/wet.gdshaderinc"
uniform sampler2D patina : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 local;
varying vec3 face;

void vertex() {
	local = VERTEX;
	face = NORMAL;
}

void fragment() {
	vec3 here = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float along = dot(local.xz, normalize(vec2(face.z + 0.00001, -face.x)));
	float high = local.y - 266.0;
	vec2 sheet = vec2(along, high);
	bool roof = abs(face.y) > 0.4;
	if (roof) sheet = local.xz;
	vec3 grain = texture(patina, sheet * 0.084).rgb;
	vec2 d = max(fwidth(sheet), vec2(0.001));
	float rib = cos(sheet.x * 26.0) * (1.0 - smoothstep(0.045, 0.18, d.x));
	float bay = floor(sheet.x / 5.0);
	float stain = fract(sin(bay * 9.17) * 780.0);
	vec3 steel = mix(vec3(0.28, 0.32, 0.33), vec3(0.52, 0.51, 0.45), stain * 0.37 + 0.23);
	vec3 skin = (roof ? vec3(0.32, 0.34, 0.34) : steel) * (0.62 + grain * 0.9 + 0.12 * rib + stain * 0.09);
	float glass = 0.0;
	if (!roof) {
		float course = mod(high, 5.0);
		// Dark joints between sheets, with oxidation running down from the fixings.
		float joint = abs(fract(along / 2.5 + 0.5) - 0.5) * 2.5;
		float seam = 1.0 - smoothstep(0.026 - d.x, 0.026 + d.x, joint);
		float streak = (1.0 - smoothstep(0.0, 0.34 + 0.32 * grain.r, joint)) * smoothstep(0.9, 5.0, course);
		skin *= 1.0 - 0.38 * seam;
		skin = mix(skin, vec3(0.18, 0.092, 0.049) * (0.55 + grain), streak * (0.1 + 0.66 * stain));
		float pane = min(min(course - 2.85, 4.52 - course), min(high - 4.0, 15.0 - high));
		glass = smoothstep(-d.y, d.y, pane);
		float upright = abs(fract(along / 1.25 + 0.5) - 0.5) * 1.25;
		float frame = 1.0 - smoothstep(0.045 - d.x, 0.045 + d.x, upright);
		frame = max(frame, 1.0 - smoothstep(0.048 - d.y, 0.048 + d.y, abs(course - 3.93)));
		vec3 blue = mix(vec3(0.039, 0.072, 0.087), vec3(0.20, 0.27, 0.28), stain);
		blue *= 0.56 + 0.55 * fract(sin(floor(along / 1.25 + 0.5) + 71.0 * floor(high / 5.0)) * 437.3) + 0.34 * smoothstep(2.85, 4.52, course);
		skin = mix(skin, mix(blue, vec3(0.055), frame), glass);
		if (high < 2.75) skin = vec3(0.082, 0.153, 0.161) * (0.62 + grain) * (1.0 - 0.3 * seam);
		if (high < 1.2) skin = vec3(0.25, 0.22, 0.19) * (0.45 + grain);
	}
	ALBEDO = skin;
	ROUGHNESS = mix(0.69, 0.25, glass);
	vec3 n = NORMAL;
	SOAK(here, 0.87, 0.54)
	COVER_WITH_SNOW(here, n)
	LIGHT_BY_SUN(here, SPECULAR);
}
