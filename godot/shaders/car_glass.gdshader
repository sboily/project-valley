shader_type spatial;
render_mode blend_mix, depth_draw_never;
// Windows of the cars.
uniform vec4 tint = vec4(0.03, 0.045, 0.045, 0.16);
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/cabin.gdshaderinc"
varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	CLEAR_SLOT(local_pos, true)
	ALBEDO = tint.rgb;
	ALPHA = tint.a;
	ROUGHNESS = 0.03;
	SPECULAR = 0.6;
	LIGHT_BY_SUN((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, 0.6);
}
