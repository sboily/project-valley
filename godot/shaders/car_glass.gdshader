shader_type spatial;
render_mode blend_mix, depth_draw_never;
// Windows of the cars: tinted, they show the sky more than the inside when seen at an angle.
uniform vec4 tint = vec4(0.012, 0.016, 0.017, 0.62);
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/mirrored.gdshaderinc"
#include "res://shaders/cabin.gdshaderinc"
#include "res://shaders/dents.gdshaderinc"
varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
	DENT(VERTEX, NORMAL);
}

void fragment() {
	CLEAR_SLOT(local_pos, true)
	float turned = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = tint.rgb;
	ALPHA = mix(tint.a, 0.97, turned * turned * turned);
	ROUGHNESS = 0.03;
	SPECULAR = SHINE(NORMAL, VIEW, 0.8);
	LIGHT_BY_SUN((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, 0.6);
}
