shader_type spatial;
render_mode cull_disabled;
// Traffic lights: one disc per lamp, a 32 s cycle, the same for a whole junction. The clock is that of traffic.gd:
// cars stop at the right time.
// Vertex colour: lamp (0 red, 0.5 amber, 1 green); group (0 main road, 1 side street); offset of the cycle.
#include "res://shaders/lighting.gdshaderinc"
uniform float clock = 0.0;

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	if (r > 1.0) {
		discard;
	}
	float t = fract(clock / 32.0 + COLOR.b) * 32.0;
	if (COLOR.g > 0.5) {
		t = mod(t + 12.0, 32.0);  // the side street goes while the main road is on red
	}
	float green = COLOR.g > 0.5 ? step(1.5, t) * step(t, 8.0) : step(t, 17.0);
	float orange = COLOR.g > 0.5 ? step(8.0, t) * step(t, 11.0) : step(17.0, t) * step(t, 20.0);
	float lamp = floor(COLOR.r * 2.0 + 0.5);
	float lit = lamp < 0.5 ? 1.0 - max(green, orange) : lamp < 1.5 ? orange : green;
	vec3 c = lamp < 0.5 ? vec3(1.0, 0.05, 0.03) : lamp < 1.5 ? vec3(1.0, 0.45, 0.02) : vec3(0.05, 1.0, 0.45);
	float grain = 0.8 + 0.2 * step(0.35, fract(UV.x * 9.0)) * step(0.35, fract(UV.y * 9.0));
	ALBEDO = c * 0.05;
	EMISSION = FRONT_FACING ? c * lit * 5.0 * grain * smoothstep(1.0, 0.85, r) : vec3(0.0);
	ROUGHNESS = 0.3;
	LIGHT_BY_SUN((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, 0.5);
}
