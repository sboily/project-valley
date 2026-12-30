shader_type spatial;
// Two depths behind the shopfront. The mullions and awnings outside cast real shadows on the panes.
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/window.gdshaderinc"
varying vec3 along;
varying vec3 surface;
varying vec2 pane;

void vertex() {
	along = normalize(MODEL_MATRIX[0].xyz);
	surface = normalize(MODEL_MATRIX[2].xyz);
	pane = VERTEX.xy * vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
}

void fragment() {
	vec3 here = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 eye = normalize(CAMERA_POSITION_WORLD - here);
	vec2 shift = vec2(dot(eye, along), eye.y) / max(0.28, dot(eye, surface));
	vec2 wall = pane - shift * 1.2;
	float light = max(0.0, 1.0 - 1.9 * length(vec2(fract(wall.x * 0.71) - 0.5, (wall.y - 0.4) * 0.54)));
	vec2 near = pane - shift * 0.37;
	float shelf = 1.0 - smoothstep(0.0, 0.024, abs(fract(near.y * 1.74) - 0.04));
	float row = floor(near.x * 6.0);
	float item = fract(sin(row * 34.0) * 910.0);
	float edge = abs(fract(near.x * 6.0) - 0.5);
	float goods = step(edge, 0.39) * step(fract(near.y * 1.74), 0.2 + 0.37 * item) * step(near.y, 0.16);
	vec3 warm = mix(vec3(0.54, 0.25, 0.095), vec3(0.74, 0.55, 0.23), COLOR.g);
	vec3 inside = warm * (0.025 + light * light * 0.57 + goods * (0.04 + 0.14 * item) + shelf * 0.16);
	ALBEDO = vec3(0.045, 0.065, 0.085);
	METALLIC = 0.65;
	ROUGHNESS = 0.16;
	EMISSION = inside * (0.41 + interior(COLOR.r, COLOR.g, 1.0)) * smoothstep(0.01, 0.6, dot(eye, surface));
	LIGHT_BY_SUN(here, SPECULAR);
}
