shader_type spatial;
// Car parks and lay-bys: worn asphalt, or gravel compacted by wheels; grit and dust spread over the edges.
// UV = share of gravel (negative: well-kept asphalt), distance to the outer edge (m). Vertex colour: tint of the
// gravel, taken from the aerial photo.
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/snow.gdshaderinc"
#include "res://shaders/wet.gdshaderinc"
#include "res://shaders/rain_floor.gdshaderinc"
uniform sampler2D new_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D new_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D worn_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D worn_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D pebbles_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D pebbles_n : filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 pos;
varying vec3 nor;

void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	nor = MODEL_NORMAL_MATRIX * NORMAL;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p, float period) {
	vec2 i = floor(p);
	vec2 f = smoothstep(0.0, 1.0, fract(p));
	vec4 c = vec4(hash(mod(i, period)), hash(mod(i + vec2(1, 0), period)), hash(mod(i + vec2(0, 1), period)), hash(mod(i + vec2(1, 1), period)));
	return mix(mix(c.x, c.y, f.x), mix(c.z, c.w, f.x), f.y);
}

void fragment() {
	float wide_scale = noise(pos.xz / 16.0, 32.0);
	float mean = noise(pos.xz / 4.0, 128.0);
	float small = noise(pos.xz, 512.0);
	float fine = noise(pos.xz * 4.0, 2048.0);
	float edge = UV.y + (mean - 0.5) * 1.6 + (small - 0.5) * 0.7;
	// asphalt: the same mix as in the streets, only older
	vec2 u = pos.xz * 0.25;
	float ou = step(0.5, noise(pos.xz / 32.0 + 7.3, 16.0));
	vec2 uu = mix(mat2(vec2(0.137, 0.105), vec2(-0.105, 0.137)) * pos.xz, mat2(vec2(0.061, -0.171), vec2(0.171, 0.061)) * pos.xz, ou);
	float k = 0.75 * smoothstep(0.42, 0.66, wide_scale * 0.6 + mean * 0.4) * (UV.x < -0.01 ? 0.45 : 1.0);
	vec4 a = mix(texture(new_a, u), texture(worn_a, uu), k);
	vec3 t = mix(texture(new_n, u).xyz, texture(worn_n, uu).xyz, k);
	vec3 asphalt = a.rgb * mix(1.2, 1.0, k) * (0.86 + 0.28 * mean);
	// oil stains under the cars
	asphalt *= 1.0 - 0.38 * smoothstep(0.70, 0.86, small * 0.55 + noise(pos.xz * 0.6 + 11.0, 307.0) * 0.45);
	// gravel: fine where cars drive, stones on the edges; ruts and patches of a similar grey or brown
	vec2 ug = pos.xz * 0.95;
	vec2 ug2 = mat2(vec2(0.52, 0.37), vec2(-0.37, 0.52)) * pos.xz + 0.37;
	float mg = 0.25 + 0.5 * wide_scale;
	vec4 ga = mix(texture(gravel_a, ug), texture(gravel_a, ug2), mg);
	vec4 ca = texture(pebbles_a, pos.zx * 1.23 + 0.2);
		float big = max(smoothstep(1.3, 0.2, edge) * 0.75, 0.38 * smoothstep(0.55, 0.75, mean)) * smoothstep(0.42, 0.62, small * 0.45 + fine * 0.55);
	vec3 gn = mix(texture(gravel_n, ug).xyz, texture(pebbles_n, pos.zx * 1.23 + 0.2).xyz, big);
	vec3 dg = ga.rgb / max(textureLod(gravel_a, ug, 11.0).rgb, vec3(0.004));
	vec3 dc = ca.rgb / max(textureLod(pebbles_a, ug, 11.0).rgb, vec3(0.004));
	vec3 detail = mix(dg, dc, big);
	detail = mix(vec3(dot(detail, vec3(0.35, 0.5, 0.15))), detail, 0.5);
	// wheel tracks: packed fines, almost smooth; loose grit elsewhere
	float packed = smoothstep(0.38, 0.62, noise(pos.xz * vec2(0.55, 0.55) + 5.1, 281.0) * 0.6 + mean * 0.4) * smoothstep(0.6, 2.2, edge);
	detail = mix(detail, vec3(1.0) + (detail - 1.0) * 0.45 + (fine - 0.5) * 0.10, 0.35 + 0.65 * packed);
	vec3 plate = mix(vec3(0.86, 0.87, 0.90), vec3(1.12, 1.07, 0.98), smoothstep(0.35, 0.7, mean * 0.6 + wide_scale * 0.4));
	vec3 gravel = COLOR.rgb * detail * plate * (0.80 + 0.35 * noise(pos.xz * vec2(0.35, 0.35) + 3.7, 179.0));
	// share of gravel: set by the car park, higher at the edge and in the potholes of the asphalt
	float height = (ga.a - a.a) * 0.35 + (fine - 0.5) * 0.18;
	float wanted = UV.x * 1.25 - 0.12 + 0.55 * (1.0 - UV.x) * smoothstep(1.6, 0.1, edge);
	float w = smoothstep(0.40, 0.60, wanted + (mean - 0.5) * 0.45 + (wide_scale - 0.5) * 0.35 + height * 0.6);
	float overlay = 0.30 * smoothstep(0.0, 0.5, UV.x) * (1.0 - w);  // light dust on the asphalt nearby
	vec3 c = mix(mix(asphalt, COLOR.rgb * 0.8, overlay), gravel, w);
	c *= mix(0.80, 1.0, smoothstep(0.0, 0.5, UV.y));
	vec3 rn = mix(t, gn, w);
	vec3 slope = vec3(rn.x * 2.0 - 1.0, 0.0, 1.0 - rn.y * 2.0) * mix(1.0, 0.95 - 0.6 * packed, w);
	float rug = clamp(mix(t.z, 0.95, max(w, overlay)), 0.4, 1.0);
	if (snow_cover.x > 0.0) {  // cleared of snow as long as the road is; elsewhere a packed layer, grey where cars park
		float m = snow_coat(pos.y);
		float r = road_snow(pos);
		float q = smoothstep(0.05, 0.5, m) * mix(0.42, 1.25, r) + 0.5 * smoothstep(2.2, 0.0, edge) * smoothstep(0.0, 0.3, m) - 0.38 + (0.4 * small + 0.35 * mean + 0.25 * fine - 0.5) * 0.9;
		float b = smoothstep(0.0, 0.2, q);
		vec2 hollow;
		float gloss;
		vec3 white = fresh_snow(pos.xz, length(VERTEX), hollow, gloss) * mix(vec3(0.80, 0.79, 0.77), vec3(1.0), clamp(r + 0.3 * mean, 0.0, 1.0));
		c = mix(c * mix(1.0, 0.68, smoothstep(-0.1, 0.3, m)), white, b);
		rug = mix(rug, gloss, b);
		slope = mix(slope, vec3(hollow.x, 0.0, hollow.y), b);
	}
	float water = water_on_road(pos);
	if (water > 0.0) {
		water *= 1.0 - 0.85 * sheltered(pos);
		flood(pos, water, 0.42 * mean + 0.30 * wide_scale + 0.28 * small - 0.03 * w, length(VERTEX), c, rug, slope);
	}
	ALBEDO = c;
	ROUGHNESS = rug;
	SPECULAR = mix(0.4, 0.3, w);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(normalize(nor) + slope), 0.0)).xyz);
	LIGHT_BY_SUN(pos, SPECULAR);
}
