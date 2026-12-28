shader_type spatial;
// Screen or dial under glass: the picture is drawn by gauges.gd or navigation.gd.
uniform sampler2D image : source_color, filter_linear_mipmap_anisotropic, hint_default_black;
uniform float paper = 0.0;  // 1: painted dial, lit by daylight and a small lamp; 0: glowing screen
uniform float sheen = 1.0;
global uniform float night;
#include "res://shaders/lighting.gdshaderinc"

void fragment() {
	vec3 c = texture(image, UV).rgb;
	float daylight = COLOR.r * COLOR.r;
	ALBEDO = mix(vec3(0.004), c * 0.8, paper);
	EMISSION = c * mix(sheen * mix(1.5, 0.42, night), 0.10 * night, paper) * mix(vec3(1.0), vec3(1.0, 0.72, 0.42), paper);
	ROUGHNESS = mix(0.09, 0.35, paper);
	SPECULAR = 0.12;
	AO = daylight * 0.5;
	LIGHT_BY_SUN((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, 0.4);
}
