shader_type spatial;
render_mode cull_disabled, shadows_disabled, depth_draw_never;
// The propeller of the microlight, on a square: three blades, or the disc that they seem to be at full speed.
#include "res://shaders/lighting.gdshaderinc"
uniform float turned = 0.0;  // rad
uniform float blur = 1.0;  // 0: one sees the blades; 1: a disc
const float BLADES = 3.0;
const float TIPS = 0.12;  // yellow end of the blades (share of the radius)

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float wide = 0.10 * sqrt(clamp(1.15 - r, 0.0, 1.0));
	float angle = mod(atan(p.y, p.x) + turned, TAU / BLADES) - PI / BLADES;
	float aside = abs(sin(angle)) * r;
	float blade = (1.0 - smoothstep(wide * 0.8, wide, aside));
	float disc = 0.16 * smoothstep(1.0, 0.94, r) * smoothstep(0.05, 0.3, r) + 0.10 * blade;
	ALBEDO = mix(vec3(0.05), vec3(0.85, 0.5, 0.03), step(1.0 - TIPS, r));
	ALPHA = mix(blade, disc, blur) * step(r, 1.0);
	ROUGHNESS = 0.6;
	LIGHT_BY_SUN((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, SPECULAR);
}
