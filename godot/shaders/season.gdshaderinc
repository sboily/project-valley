// Autumn: forests and meadows turning russet, dead leaves on the ground. To be included after lighting.gdshaderinc
// (same frame as the altitude map).
// All periods divide 512 m: the recentring of the world stays invisible. In winter, under the snow or below it,
// everything has withered.
#include "res://shaders/snow.gdshaderinc"
global uniform float autumn;  // 1 in autumn, otherwise 0
global uniform sampler2D foliages : filter_linear, repeat_disable;  // share of the ground covered by broadleaved trees, by larches

float randomness(vec2 p) {
	return fract(sin(dot(p, vec2(269.5, 183.3))) * 43758.5453);
}

vec2 cover(vec3 p) {
	return textureLod(foliages, (p.xz + shadow_frame.xy) * shadow_frame.zw, 0.0).rg;
}

// Colour of a leaf: from gold to red, with a route of green.
vec3 leaf_color(float t) {
	vec3 c = mix(vec3(0.30, 0.27, 0.045), vec3(0.50, 0.30, 0.030), smoothstep(0.0, 0.25, t));
	c = mix(c, vec3(0.52, 0.19, 0.020), smoothstep(0.30, 0.55, t));
	c = mix(c, vec3(0.30, 0.105, 0.025), smoothstep(0.62, 0.80, t));
	return mix(c, vec3(0.36, 0.045, 0.018), smoothstep(0.88, 0.97, t));
}

vec3 larch_color(float t) {
	return mix(vec3(0.46, 0.295, 0.035), vec3(0.46, 0.225, 0.026), t);
}

// Summer aerial photo: woods of broadleaved trees and larches blaze up, meadows turn pale, more and more russet with
// altitude.
// blur: the same photo, blurred; cv: tree cover; t: noise from 0 to 1.
vec3 turn_russet(vec3 c, vec3 blur, vec3 p, vec2 cv, float t) {
	float l = dot(blur, vec3(0.3, 0.6, 0.1));
	float greenery = smoothstep(0.02, 0.12, (2.0 * blur.g - blur.r - blur.b) / (blur.r + blur.g + blur.b + 0.001));
	float share = smoothstep(0.05, 0.34, cv.x + cv.y);
	float wood = smoothstep(0.085, 0.045, l) * max(greenery, smoothstep(0.3, 0.5, cv.x + cv.y));
	float pasture = smoothstep(700.0, 1900.0, p.y);
	float detail = clamp(dot(c, vec3(0.3, 0.6, 0.1)) / 0.045, 0.25, 2.2);
	if (snow_cover.x > 0.0) {  // winter: pale meadows, bare woods
		vec3 dull = mix(vec3(0.098, 0.092, 0.040), vec3(0.122, 0.098, 0.056), pasture) * clamp(dot(c, vec3(0.3, 0.6, 0.1)) / 0.07, 0.35, 1.7);
		c = mix(c, dull, greenery * (1.0 - wood) * mix(0.55, 0.95, pasture));
		return mix(c, mix(vec3(0.082, 0.066, 0.050), vec3(0.128, 0.096, 0.060), cv.y / (cv.x + cv.y + 0.001)) * (0.55 + 0.6 * detail * 0.6) * (0.85 + 0.3 * t), wood * share * 0.95);
	}
	vec3 pre = mix(vec3(0.088, 0.082, 0.026), mix(vec3(0.142, 0.107, 0.050), vec3(0.120, 0.075, 0.034), smoothstep(0.55, 0.8, t)), pasture);
	c = mix(c, pre * clamp(dot(c, vec3(0.3, 0.6, 0.1)) / 0.07, 0.35, 1.7), greenery * (1.0 - wood) * mix(0.35, 0.9, pasture) * autumn);
	// heath above the last woods: bilberries turn dark red
	float moor = smoothstep(1650.0, 1950.0, p.y) * smoothstep(0.085, 0.045, l) * greenery * (1.0 - share) * autumn;
	c = mix(c, mix(vec3(0.085, 0.060, 0.022), vec3(0.120, 0.042, 0.018), smoothstep(0.35, 0.7, t)) * detail, moor * 0.75);
	vec3 leaf = mix(leaf_color(0.15 + 0.6 * t), larch_color(t * 0.8), cv.y / (cv.x + cv.y + 0.001)) * 0.38;
	return mix(c, leaf * detail, wood * share * 0.92 * autumn);
}

// One layer of leaves: at most one per 12.5 cm cell, turned and shifted at random.
void wave_layer(vec2 p, float seed_value, float density, inout vec3 c, inout float a, inout vec2 bump) {
	vec2 q = p * 8.0;
	vec2 i = mod(floor(q), 4096.0) + seed_value;
	float h = randomness(i);
	if (h > density) {
		return;
	}
	float h2 = randomness(i + 17.3);
	float theta = h2 * 6.2832;
	vec2 f = fract(q) - 0.5 - (vec2(randomness(i + 5.1), randomness(i + 9.7)) - 0.5) * 0.3;
	f = mat2(vec2(cos(theta), sin(theta)), vec2(-sin(theta), cos(theta))) * f;
	float size = 0.24 + 0.14 * randomness(i + 2.9);
	vec2 u = f / size;
	float shape = 0.62 * (1.0 - u.x * u.x) * (1.0 + 0.16 * sin(u.x * 14.0)) - abs(u.y);  // pointed oval, slightly toothed edge
	float k = smoothstep(0.0, 0.06 + fwidth(u.y), shape) * step(abs(u.x), 1.0);
	float rib = 1.0 - 0.35 * smoothstep(0.10, 0.0, abs(u.y));
	vec3 tint = leaf_color(fract(h2 * 7.13)) * mix(vec3(0.75), vec3(0.42, 0.34, 0.34), step(0.62, randomness(i + 3.3)));  // several have already turned brown
	c = mix(c, tint * rib * (0.75 + 0.5 * abs(u.y + 0.3)), k);
	a = max(a, k);
	bump = mix(bump, vec2(cos(theta), sin(theta)) * u.y * 0.8, k);
}

// Dead leaves seen from distance d: each one drawn close up, a speckled carpet from afar. Returns the colour and the
// covered share.
vec4 dead_leaves(vec3 p, float density, float d, out vec2 bump) {
	bump = vec2(0.0);
	density = clamp(density, 0.0, 1.0);
	vec3 average = vec3(0.235, 0.115, 0.028);
	float covers = 1.0 - pow(1.0 - density * 0.36, 4.0);
	float near = 1.0 - smoothstep(14.0, 30.0, d);
	if (near <= 0.0 || density < 0.004) {
		return vec4(average, covers);
	}
	density *= smoothstep(0.50, 0.78, abs(normalize(cross(dFdx(p), dFdy(p))).y));  // nothing holds on a rock face
	vec3 c = average;
	float a = 0.0;
	for (int k = 0; k < 4; k++) {
		vec2 q = k == 0 ? p.xz : k == 1 ? vec2(p.z, -p.x) + 0.031 : k == 2 ? -p.xz + 0.067 : vec2(-p.z, p.x) + 0.094;
		wave_layer(q, float(k) * 31.7, density, c, a, bump);
	}
	bump *= near;
	return vec4(mix(average, c, near), mix(covers, a, near));
}
