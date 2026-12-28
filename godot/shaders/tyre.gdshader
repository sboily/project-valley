shader_type spatial;
// Tyre: matt rubber, circular grooves and slanted sipes on the tread. UV = (turn of the wheel, sideways offset in m).
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/wet.gdshaderinc"
varying vec2 p;

void vertex() {
	p = UV;
}

void fragment() {
	float x = abs(p.y);
	float band = 1.0 - smoothstep(0.104, 0.114, x);
	float r = smoothstep(0.0055, 0.004, abs(x - 0.028)) + smoothstep(0.0055, 0.004, abs(x - 0.072));
	float l = abs(fract(p.x * 64.0 + x * 7.0 * sign(p.y)) - 0.5);
	float slat = smoothstep(0.07, 0.04, l) * smoothstep(0.03, 0.036, x);
	float hollow = clamp(r + slat, 0.0, 1.0) * band * clamp(1.0 - fwidth(p.x * 64.0) * 1.6, 0.0, 1.0);
	float circle = smoothstep(0.0016, 0.0006, abs(x - 0.1385)) * (1.0 - band);
	ALBEDO = mix(vec3(0.026, 0.026, 0.027), vec3(0.004), hollow) + circle * 0.02;
	ROUGHNESS = mix(0.72, 0.92, band);
	SPECULAR = 0.35 * (1.0 - hollow);
	vec3 here = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	SOAK(here, 0.7, 0.55)
	LIGHT_BY_SUN(here, SPECULAR);
}
