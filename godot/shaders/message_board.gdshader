shader_type spatial;
// Electronic board beside the road: one round amber lamp per pixel of the message, black between them.
#include "res://shaders/lighting.gdshaderinc"
global uniform float night;
uniform sampler2D message : filter_nearest, repeat_disable, hint_default_black;
uniform vec2 lamps = vec2(93.0, 37.0);
const vec3 AMBER = vec3(1.0, 0.29, 0.008);
const float SIZE = 0.40;  // radius of a lamp, compared with the space between two of them

void fragment() {
	vec2 cell = UV * lamps;
	float pixel = max(length(dFdx(cell)), length(dFdy(cell)));  // cells in a pixel of the screen
	float edge = max(pixel * 0.7, 0.06);
	float disc = 1.0 - smoothstep(SIZE - edge, SIZE + edge, length(fract(cell) - 0.5));
	disc = mix(disc, 3.1416 * SIZE * SIZE, smoothstep(0.35, 0.9, pixel));  // too far away to tell the lamps apart
	// from further still, neighbouring lamps blend
	vec2 d = vec2(clamp(pixel - 0.6, 0.0, 1.2)) * 0.5 / lamps;
	float lit = 0.25 * (texture(message, UV + d).r + texture(message, UV - d).r
			+ texture(message, UV + vec2(d.x, -d.y)).r + texture(message, UV + vec2(-d.x, d.y)).r);
	ALBEDO = vec3(0.012);
	ROUGHNESS = 0.55;
	EMISSION = AMBER * lit * disc * mix(6.0, 2.2, night);
	LIGHT_BY_SUN((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, 0.3);
}
