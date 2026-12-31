shader_type spatial;
render_mode blend_mix, depth_draw_never;
// Windows of the cars: tinted, they show the sky more than the inside when seen at an angle.
uniform vec4 tint = vec4(0.012, 0.016, 0.017, 0.62);
uniform float lamp_covers = 10.0;  // further than this from the middle of the car (m), it is the clear glass of a lamp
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
	vec2 opaque = abs(local_pos.z) > lamp_covers ? vec2(0.05, 0.3) : vec2(tint.a, 0.97);  // seen from the front, at an angle
	ALPHA = mix(opaque.x, opaque.y, turned * turned * turned);
	ROUGHNESS = 0.03;
	SPECULAR = SHINE(NORMAL, VIEW, 0.8);
	LIGHT_BY_SUN((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, 0.6);
}
