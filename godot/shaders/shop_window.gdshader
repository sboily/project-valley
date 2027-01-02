shader_type spatial;
// Two depths behind the shopfront. The mullions and awnings outside cast real shadows on the panes.
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/window.gdshaderinc"
uniform bool displays = false;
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
	if (displays && COLOR.b > 0.05) {
		vec3 room = warm * (0.1 + 0.65 * light * light);
		vec2 p = near;
		if (COLOR.b < 0.19) {
			// Bread baskets behind the counter.
			vec2 loaf = fract(p * vec2(2.35, 3.15)) - vec2(0.5, 0.37);
			float crust = 1.0 - smoothstep(0.33, 0.41, length(loaf * vec2(0.94, 1.42)));
			float rack = step(fract(p.y * 3.15), 0.075);
			float score = smoothstep(0.32, 0.48, fract(3.0 * loaf.x - loaf.y));
			inside = room + step(p.y, 0.0) * (vec3(0.68, 0.32, 0.09) * crust * (0.62 + 0.38 * score) + vec3(0.23) * rack);
		} else if (COLOR.b < 0.4) {
			// Suspension lights and cafe tables.
			float dx = abs(fract(p.x * 0.82) - 0.5);
			float lamp = 1.0 - smoothstep(0.09, 0.12, length(vec2(dx, p.y - 0.43)));
			float table = step(dx, 0.39) * step(abs(p.y + 0.65), 0.045);
			inside = room + vec3(1.0, 0.57, 0.21) * (lamp * 2.8 + table * 0.46);
		} else if (COLOR.b < 0.57) {
			// Banks of skis, with bindings at waist height.
			float pair = (p.x + p.y * 0.23) * 2.9;
			float ski = abs(fract(pair) - 0.5);
			float blade = smoothstep(0.025, 0.05, ski) * (1.0 - smoothstep(0.31, 0.34, ski));
			vec3 tint = mix(vec3(0.05, 0.38, 0.54), vec3(0.92, 0.23, 0.06), mod(floor(pair), 2.0));
			inside = room + tint * blade * step(p.y, 0.62 - ski * ski) * (0.35 + 0.58 * step(0.12, abs(p.y + 0.22)));
		} else if (COLOR.b < 0.69) {
			// Rims hanging from a rail at the back of a cycle shop.
			vec2 wheel = vec2(fract(p.x / 0.79) * 0.79 - 0.395, p.y - 0.1);
			float rim = 1.0 - smoothstep(0.019, 0.028, abs(length(wheel) - 0.32));
			float hub = step(length(wheel), 0.049);
			inside = room + vec3(0.47, 0.51, 0.55) * (rim + hub + 0.48 * step(abs(p.y - 0.45), 0.029));
		} else if (COLOR.b < 0.80) {
			vec3 spine = mix(vec3(0.18, 0.51, 0.4), vec3(0.93, 0.8, 0.54), item);
			inside = room + spine * goods * 0.85 + vec3(0.28) * shelf;
		} else if (COLOR.b < 0.91) {
			// Jackets on a rail. Vary hems and colours across each display.
			float hanger = (p.x + COLOR.g) * 1.53;
			float dx = abs(fract(hanger) - 0.5);
			float style = fract(floor(hanger) * 0.618 + COLOR.r);
			float hem = -0.46 - 0.23 * style;
			float shoulders = step(p.y, 0.35 - dx * 0.44);
			float body = step(dx, 0.28) * step(hem, p.y);
			float sleeve = step(abs(dx + p.y * 0.16 - 0.32), 0.079) * step(-0.33, p.y);
			float rail = step(abs(p.y - 0.49), 0.016) + step(dx, 0.014) * step(abs(p.y - 0.39), 0.09);
			vec3 cloth = mix(vec3(0.05, 0.19, 0.33), vec3(0.85, 0.21, 0.07), style);
			inside = room + vec3(0.48) * rail + cloth * shoulders * max(body, sleeve) * (0.46 + 0.54 * step(0.024, dx));
		} else {
			inside = room + vec3(0.045, 0.064, 0.078) * step(wall.y, -0.5);
		}
	}
	ALBEDO = vec3(0.045, 0.065, 0.085);
	METALLIC = 0.65;
	ROUGHNESS = 0.16;
	EMISSION = inside * (0.41 + interior(COLOR.r, COLOR.g, 1.0)) * smoothstep(0.01, 0.6, dot(eye, surface));
	LIGHT_BY_SUN(here, SPECULAR);
}
