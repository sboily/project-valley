shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
// A bolt of lightning: a thin bright channel in a wider glow (storm.gd). NORMAL: direction of the piece; UV: side, then
// brightness.
#include "res://shaders/air.gdshaderinc"
uniform float light = 0.0;
varying float bright;
varying float beside;

const float WIDTH = 7.0;  // of the glow (m)
const float THINNEST = 0.0035;  // it never looks thinner than this, as a share of the height of the picture

void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 to = p - CAMERA_POSITION_WORLD;
	float far = length(to);
	float wide = max(WIDTH, far * THINNEST * 2.0 / abs(PROJECTION_MATRIX[1][1])) * mix(0.35, 1.0, UV.y);
	vec3 across = normalize(cross(NORMAL, to));
	VERTEX += across * UV.x * wide;
	beside = UV.x;
	bright = UV.y * (1.0 - air_between(CAMERA_POSITION_WORLD, p).a);
}

void fragment() {
	float x = abs(beside);
	float channel = smoothstep(0.34, 0.12, x) * 16.0 + pow(max(1.0 - x, 0.0), 2.5) * 1.4;
	ALBEDO = vec3(0.80, 0.86, 1.0) * channel * bright * light;
}
