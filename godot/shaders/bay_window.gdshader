shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// A large clear pane: one sees through it, and the sky in it when looking at an angle.
uniform vec2 opacity = vec2(0.10, 0.92);  // seen from the front, at an angle
#include "res://shaders/lighting.gdshaderinc"

void fragment() {
	vec3 towards = FRONT_FACING ? NORMAL : -NORMAL;
	float turned = 1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	NORMAL = towards;
	ALBEDO = vec3(0.012, 0.016, 0.017);
	ALPHA = mix(opacity.x, opacity.y, turned * turned * turned);
	ROUGHNESS = 0.03;
	SPECULAR = 0.8;
	LIGHT_BY_SUN((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, 0.6);
}
