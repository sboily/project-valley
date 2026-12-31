shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;
// Road markings. UV = (offset from the axis of the line, distance along the line) in metres.
// Vertex colour: half width / 0.5; length of the dash / 20; period / 20 (0 = solid line).
#define REFLECTOR
varying float reflector;
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/snow.gdshaderinc"
#include "res://shaders/wet.gdshaderinc"
uniform vec3 colour = vec3(0.60, 0.59, 0.55);
varying vec3 pos;

void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// brought closer to the eye along the line of sight: same place on screen, but never mixed up with the asphalt
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	v.xyz *= 1.0 - 0.002 - 0.035 / max(length(v.xyz), 0.2);
	POSITION = PROJECTION_MATRIX * v;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(0.0, 1.0, fract(p));
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	float half_size = COLOR.r * 0.5;
	// Vertex colours are stored in bytes. Recover the metre values before computing
	// the phase, otherwise a dashed line drifts every time the tile resets the UV origin.
	float stroke = round(COLOR.g * 200.0) * 0.1;
	float period = round(COLOR.b * 120.0) / 6.0;
	float fx = max(fwidth(UV.x), 0.0005);
	float a = clamp((half_size - abs(UV.x)) / fx + 0.5, 0.0, 1.0) * min(1.0, 2.0 * half_size / fx);
	if (period > 0.1) {
		float fy = max(fwidth(UV.y), 0.0005);
		float d = abs(fract(UV.y / period + 0.5) - 0.5) * period;  // distance to the middle of the dash
		float crisp = clamp((stroke * 0.5 - d) / fy + 0.5, 0.0, 1.0);
		a *= mix(crisp, stroke / period, smoothstep(0.3, 0.9, fy / period));
	}
	vec2 p = mod(pos.xz, 512.0);
	float use = noise(p * 2.3) * 0.5 + noise(p * 9.0) * 0.3 + noise(p * 31.0) * 0.2;
	ALPHA = a * mix(0.95, 0.35, smoothstep(0.5, 0.78, use));
	if (snow_cover.x > 0.0) {  // under the snow of the road, see road.gdshader
		float r = road_snow(pos);
		float g = 0.45 * noise_n(pos.xz * 2.0, 1024.0) + 0.55 * noise_n(pos.xz * 0.25, 128.0);
		ALPHA *= 1.0 - smoothstep(0.0, 0.17, r * 1.22 - 0.25 + (g - 0.5) * 0.4) * smoothstep(0.0, 0.05, r);
	}
	ALBEDO = colour * (0.85 + 0.2 * use);
	ROUGHNESS = 0.62;
	SPECULAR = 0.4;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	reflector = 0.45;
	SOAK(pos, 0.85, 0.5)
	LIGHT_BY_SUN(pos, SPECULAR);
}
