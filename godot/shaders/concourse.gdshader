shader_type spatial;
// Glazed entrance. The doors, columns and rafters outside the panes are separate geometry.
#include "res://shaders/lighting.gdshaderinc"
varying vec3 along;
varying vec3 outward;
varying vec2 pane;

void vertex() {
	along = normalize(MODEL_MATRIX[0].xyz);
	outward = normalize(MODEL_MATRIX[2].xyz);
	pane = VERTEX.xy * vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
}

void fragment() {
	vec3 here = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 eye = normalize(CAMERA_POSITION_WORLD - here);
	vec2 slope = vec2(dot(eye, along), eye.y) / max(0.18, dot(eye, outward));
	vec2 hall = pane - slope * 4.1;
	float bay = abs(fract(hall.x / 1.54) - 0.5);
	float stone = smoothstep(0.39, 0.44, bay);
	float window = step(0.0, hall.y + 1.85) * step(hall.y, 0.86);
	vec3 wall = mix(vec3(0.27, 0.21, 0.16), vec3(0.11, 0.16, 0.18), window * (1.0 - stone));
	float floor_light = clamp((-1.4 - hall.y) * 0.85, 0.0, 1.0);
	wall = mix(wall, vec3(0.34, 0.31, 0.27), floor_light);
	float strip = 1.0 - smoothstep(0.05, 0.11, abs(hall.y - 1.32));
	vec3 light = strip * (1.0 - stone) * vec3(1.0, 0.78, 0.51);
	vec2 near = pane - slope * 1.5;
	float post = 1.0 - smoothstep(0.03, 0.052, abs(near.x));
	ALBEDO = vec3(0.075, 0.123, 0.141);
	METALLIC = 0.72;
	ROUGHNESS = 0.115;
	EMISSION = (wall * 0.39 + light * 0.83) * (1.0 - post * 0.82) * smoothstep(0.1, 0.64, dot(eye, outward));
	LIGHT_BY_SUN(here, SPECULAR);
}
