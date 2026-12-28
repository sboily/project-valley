shader_type spatial;
render_mode cull_disabled;
// Road signs: reflective face, grey metal back.
#define REFLECTOR
varying vec3 reflector;
#include "res://shaders/lighting.gdshaderinc"
global uniform float night;
uniform sampler2D board : source_color, filter_linear_mipmap_anisotropic, repeat_disable;

void fragment() {
	vec4 c = texture(board, UV);
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(board, 0));
	reflector = FRONT_FACING ? c.rgb * 0.55 : vec3(0.0);
	if (FRONT_FACING) {
		ALBEDO = c.rgb * 0.82;
		EMISSION = c.rgb * 0.05 * (1.0 - night);
		ROUGHNESS = 0.45;
	} else {
		ALBEDO = vec3(0.30, 0.31, 0.32);
		METALLIC = 0.6;
		ROUGHNESS = 0.55;
	}
	LIGHT_BY_SUN((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, 0.5);
}
