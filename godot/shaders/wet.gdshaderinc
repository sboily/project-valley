#ifndef WET
#define WET
// Rain on the ground and on things. To be included after lighting.gdshaderinc. The same formulas, for tyre grip, are in
// weather.gd. The rings on the puddles are those of Overcast, by Alan Fischer (MIT), see CREDITS.md.
#include "res://shaders/snow.gdshaderinc"
global uniform vec4 wetness;  // how wet the ground is in the open, how hard it rains, how full the puddles are (0 to 1)

// How wet this place is: dry in the tunnels, and under the snow.
float water_at(vec3 p) {
	if (wetness.x <= 0.0) {
		return 0.0;
	}
	return wetness.x * (1.0 - smoothstep(-0.1, 0.25, snow_coat(p.y))) * (1.0 - smoothstep(0.15, 0.75, textureLod(shelters, (p.xz + shadow_frame.xy) * shadow_frame.zw, 0.0).r));
}

// The same on the roads, which are cleared of snow up to a point.
float water_on_road(vec3 p) {
	if (wetness.x <= 0.0) {
		return 0.0;
	}
	return wetness.x * (1.0 - smoothstep(0.0, 0.5, road_snow(p))) * (1.0 - smoothstep(0.15, 0.75, textureLod(shelters, (p.xz + shadow_frame.xy) * shadow_frame.zw, 0.0).r));
}

// Slope that the rings of the falling drops give to still water (east, south).
vec2 rings(vec2 p) {
	const float LIFE = 0.7;  // of a ring (s)
	vec2 slope = vec2(0.0);
	for (int layer = 0; layer < 3; layer++) {
		float l = float(layer);
		vec2 q = p * 3.0 + l * vec2(0.37, 0.61);
		vec2 cell = mod(floor(q), 1536.0);
		float t = TIME / LIFE + random_n(cell + l * 17.31);
		float age = fract(t);
		vec2 k = cell + vec2(mod(floor(t), 997.0) * 0.731, l * 5.17);
		if (random_n(k) > wetness.y) {
			continue;  // no drop here this time
		}
		vec2 d = fract(q) - 0.35 - 0.3 * vec2(random_n(k + 3.1), random_n(k + 7.7));
		float r = length(d);
		float x = (r - age * 0.32) * 40.0;
		slope += d / max(r, 1e-3) * cos(x) * exp(-x * x * 0.3) * (1.0 - age) * (1.0 - age);
	}
	return slope;
}

// Rain on asphalt: a dark film, and puddles where the road is hollow, which fill little by little. Once the rain is over, the
// bumps dry first. water: see water_on_road; hollow: from 0 on the bumps to 1; d: distance to the eye; color, rough and slope
// (east, up, south): of the dry road, changed here.
void flood(vec3 p, float water, float hollow, float d, inout vec3 color, inout float rough, inout vec3 slope) {
	float full = mix(0.86, 0.48, wetness.z);
	float pool = smoothstep(full, full + 0.10, hollow) * smoothstep(0.0, 0.3, water);
	water = max(smoothstep(0.0, 0.35, water * 1.35 - (1.0 - smoothstep(0.25, 0.65, hollow))), pool);
	color *= mix(1.0, mix(0.50, 0.36, pool), water);
	rough = mix(rough, mix(0.30, 0.05, pool), water);
	slope *= 1.0 - mix(0.45 * water, 1.0, pool);
	float near = smoothstep(26.0, 8.0, d) * wetness.y * (1.0 - frozen(p.y));
	if (near > 0.0) {
		vec2 ring = rings(p.xz) * near * mix(0.05, 0.16, pool) * water;
		slope += vec3(ring.x, 0.0, ring.y);
	}
}

// In fragment(), once ALBEDO, ROUGHNESS and NORMAL are set, before snow and LIGHT_BY_SUN: a wet surface is darker and
// shinier, less so when it is upright. DARKER: what is left of its colour; SHINIER: of its roughness.
#define SOAK(P, DARKER, SHINIER) if (wetness.x > 0.0) { \
	float water_s = water_at(P) * mix(0.45, 1.0, smoothstep(0.1, 0.6, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y)); \
	ALBEDO *= mix(1.0, DARKER, water_s); \
	ROUGHNESS *= mix(1.0, SHINIER, water_s); \
	}
#endif
