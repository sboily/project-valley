shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Waterfall: a sheet of white water in motion over the rock that it wets. In winter, high up, it freezes.
// UV: across from the middle (m), distance fallen (m). UV2: across (-1 to 1), down (0 to 1).
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/snow.gdshaderinc"
uniform float strength = 1.0;  // 1: a full sheet; much less: a few threads of water
uniform float seed_value = 0.0;

varying vec3 pos;
varying vec3 outwards;

void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	outwards = NORMAL;
}

// Threads of water: they start together, stretch as they speed up, and the air tears them apart lower down.
float threads(float across, float since, float fineness) {
	return noise_n(vec2(across * fineness + seed_value, since * 1.6), 256.0);
}

void fragment() {
	float across = UV.x;
	float fallen = UV.y;
	float dist = length(VERTEX);
	// time since the lip, for water that falls freely and that the air then holds back at 19 m/s
	float falling = sqrt(2.0 * min(fallen, 18.0) / 9.81) + max(fallen - 18.0, 0.0) / 19.0;
	float since = falling - mod(TIME, 1600.0);
	float frost = smoothstep(0.12, 0.55, snow_coat(pos.y) + (noise_n(UV * vec2(0.5, 0.09) + seed_value, 256.0) - 0.5) * 0.35);

	float broad = threads(across, since, 0.45);
	float thin = threads(across, since * 1.9 + 31.0, 1.7);
	float finest = mix(0.5, threads(across, since * 3.7 + 77.0, 6.0), smoothstep(900.0, 120.0, dist));
	float raw = broad * 0.50 + thin * 0.34 + finest * 0.16;
	float edge = 1.0 - smoothstep(0.35, 1.0, abs(UV2.x) + (broad - 0.5) * 0.5);
	float force = strength * mix(1.25, 0.85, UV2.y);  // it opens and thins out on the way down
	float level = 0.84 - 0.72 * force * edge;
	float white = smoothstep(level - 0.14, level + 0.18, raw) * smoothstep(0.0, 0.2, edge);

	// ice: columns side by side, which do not move
	float columns = noise_n(vec2(across * 0.9 + seed_value * 3.0, fallen * 0.035), 256.0) * 0.6 + noise_n(vec2(across * 3.1, fallen * 0.10 + 9.0), 256.0) * 0.4;
	float ice = smoothstep(0.0, 0.35, edge) * smoothstep(0.52 - 0.45 * strength, 0.72 - 0.45 * strength, columns);

	float wet = 0.42 * smoothstep(1.0, 0.55, abs(UV2.x)) * (1.0 - frost);
	float shown = mix(white, ice, frost);
	vec3 water = mix(vec3(0.50, 0.53, 0.54), vec3(0.90, 0.91, 0.90), smoothstep(0.30, 0.62, raw));
	vec3 frozen_water = mix(vec3(0.30, 0.42, 0.50), WHITE, smoothstep(0.35, 0.75, columns));
	ALBEDO = mix(vec3(0.020, 0.021, 0.022), mix(water, frozen_water, frost), shown / max(shown + wet * (1.0 - shown), 0.001));
	ALPHA = (shown * 0.94 + wet * (1.0 - shown)) * smoothstep(0.0, 0.02, UV2.y) * smoothstep(1.0, 0.985, UV2.y);
	ROUGHNESS = mix(0.8, 0.28, frost);
	SPECULAR = mix(0.2, 0.5, frost);
	// spray sends the light on in all directions, whatever the slope of the sheet
	vec3 n = normalize(outwards + vec3(0.0, mix(0.9, 0.2, frost), 0.0) + vec3((columns - 0.5) * 1.6 * frost, 0.0, 0.0));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	LIGHT_BY_SUN(pos, SPECULAR);
}
