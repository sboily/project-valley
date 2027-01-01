shader_type spatial;
// The lane of a farm or a chalet: gravel packed by the wheels in two ruts, grass growing between them and over the edges,
// stones pushed aside, and banks where earth then grass show, down to the meadow.
// UV = distance from the middle (m, negative to the left), share of the bank (0 on the lane, 1 at its foot). Vertex colour:
// tint of the gravel; alpha: 1 where the bank is high, 0 where it can melt into the meadow.
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/season.gdshaderinc"
#include "res://shaders/wet.gdshaderinc"
#include "res://shaders/rain_floor.gdshaderinc"
uniform sampler2D gravel_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D pebbles_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D pebbles_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D earth_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D earth_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_n : filter_linear_mipmap_anisotropic, repeat_enable;

const float RUT = 0.78;  // from the middle of the lane to the middle of a rut (m)
const vec3 LAWN = vec3(0.105, 0.128, 0.040);
const vec3 WITHERED = vec3(0.135, 0.108, 0.050);

varying vec3 pos;
varying vec3 nor;

void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	nor = MODEL_NORMAL_MATRIX * NORMAL;
}

float noise(vec2 p, float period) {
	vec2 i = floor(p);
	vec2 f = smoothstep(0.0, 1.0, fract(p));
	vec4 c = vec4(randomness(mod(i, period)), randomness(mod(i + vec2(1, 0), period)), randomness(mod(i + vec2(0, 1), period)), randomness(mod(i + vec2(1, 1), period)));
	return mix(mix(c.x, c.y, f.x), mix(c.z, c.w, f.x), f.y);
}

// What a photo adds to its average colour.
vec3 detail_of(sampler2D photo, vec2 uv) {
	return texture(photo, uv).rgb / max(textureLod(photo, uv, 11.0).rgb, vec3(0.004));
}

void fragment() {
	float wide_scale = noise(pos.xz / 8.0, 64.0);
	float mean = noise(pos.xz / 2.0, 256.0);
	float small = noise(pos.xz * 1.5, 768.0);
	float fine = noise(pos.xz * 6.0, 3072.0);
	float from_middle = abs(UV.x + (mean - 0.5) * 0.22 + (small - 0.5) * 0.10);
	float rut = smoothstep(0.42, 0.12, abs(from_middle - RUT)) * (0.72 + 0.28 * wide_scale);
	float middle = smoothstep(0.44, 0.14, from_middle);
	float edge = smoothstep(1.12, 1.58, from_middle);
	float bank = clamp(UV.y + (small - 0.5) * 0.45 * smoothstep(0.0, 0.25, UV.y), 0.0, 1.0);
	if (bank > 0.45 + 0.4 * fine && COLOR.a < 0.5) {
		discard;
	}

	// gravel: packed in the ruts, loose in the middle, stones along the edges
	vec2 ug = pos.xz * 0.95;
	vec3 grit = mix(detail_of(gravel_a, ug), detail_of(gravel_a, pos.zx * 0.61 + 0.37), 0.25 + 0.5 * wide_scale);
	float stones = max(edge * 0.95, 0.35 * middle + 0.45 * (1.0 - rut) * smoothstep(0.5, 0.75, mean));
	stones *= smoothstep(0.34, 0.60, small * 0.5 + fine * 0.5) * (1.0 - 0.9 * rut);
	vec3 detail = mix(grit, detail_of(pebbles_a, pos.zx * 1.35 + 0.2), stones);
	detail = mix(vec3(dot(detail, vec3(0.35, 0.5, 0.15))), detail, 0.55);
	detail = mix(detail, vec3(1.0) + (detail - 1.0) * 0.5 + (fine - 0.5) * 0.12, rut);
	vec3 c = COLOR.rgb * detail * mix(0.90, 1.16, rut) * (0.82 + 0.34 * wide_scale);
	vec3 rn = mix(texture(gravel_n, ug).xyz, texture(pebbles_n, pos.zx * 1.35 + 0.2).xyz, stones);

	// earth: in the worn places of the ruts, and on the banks
	float bare = clamp(rut * smoothstep(0.52, 0.72, mean * 0.55 + wide_scale * 0.45) * 0.6 + smoothstep(0.02, 0.20, bank), 0.0, 1.0);
	vec2 ue = pos.xz * 0.42;
	c = mix(c, vec3(0.115, 0.086, 0.052) * mix(vec3(1.0), detail_of(earth_a, ue), 0.8) * (0.85 + 0.3 * small), bare);
	rn = mix(rn, texture(earth_n, ue).xyz, bare);

	// grass: between the ruts, over the edges, then all over the bank
	vec2 uh = pos.xz * 0.55;
	vec4 blades = texture(grass_a, uh);
	float wanted = middle * (0.30 + 0.75 * wide_scale + 0.35 * (mean - 0.5));
	wanted = max(wanted, edge * (0.22 + 0.55 * mean + 0.2 * (small - 0.5)));
	wanted = max(wanted, smoothstep(0.06, 0.42, bank) * 1.15);
	float lawn = smoothstep(0.42, 0.60, wanted + (blades.a - 0.5) * 0.35 + (fine - 0.5) * 0.30) * (1.0 - 0.95 * rut);
	float cold = clamp(autumn * 0.6 + step(0.001, snow_cover.x), 0.0, 1.0);
	vec3 herb = mix(LAWN, WITHERED, clamp(cold + 0.55 * smoothstep(0.55, 0.85, wide_scale * 0.5 + small * 0.5), 0.0, 1.0));
	c = mix(c, herb * mix(vec3(1.0), detail_of(grass_a, uh), 0.85) * (0.78 + 0.45 * mean), lawn);
	rn = mix(rn, texture(grass_n, uh).xyz, lawn);

	vec3 slope = vec3(rn.x * 2.0 - 1.0, 0.0, 1.0 - rn.y * 2.0) * mix(1.0, 0.45, rut * (1.0 - lawn));
	float rug = mix(0.95, 0.86, rut);
	if (snow_cover.x > 0.0) {  // driven on: grey in the ruts, where the gravel shows first
		float m = snow_coat(pos.y);
		float q = smoothstep(0.05, 0.5, m) * 1.12 - 0.58 * rut + 0.20 * (edge + middle) * smoothstep(0.0, 0.3, m) - 0.40 + (0.4 * small + 0.35 * mean + 0.25 * fine - 0.5) * mix(0.8, 0.45, rut);
		float b = smoothstep(0.0, 0.2, q);
		vec2 hollow;
		float gloss;
		vec3 white = fresh_snow(pos.xz, length(VERTEX), hollow, gloss) * mix(vec3(1.0), vec3(0.60, 0.59, 0.57), rut * (0.65 + 0.35 * fine));
		c = mix(c * mix(1.0, 0.68, smoothstep(-0.1, 0.3, m)), white, b);
		rug = mix(rug, gloss, b);
		slope = mix(slope, vec3(hollow.x, 0.0, hollow.y), b);
	}
	float water = water_on_road(pos);
	if (water > 0.0) {  // the puddles are in the ruts
		water *= 1.0 - 0.85 * sheltered(pos);
		flood(pos, water, 0.40 * mean + 0.25 * wide_scale + 0.25 * small + 0.16 - 0.30 * rut + 0.25 * max(lawn, edge), length(VERTEX), c, rug, slope);
	}
	ALBEDO = c;
	ROUGHNESS = rug;
	SPECULAR = 0.3;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(normalize(nor) + slope), 0.0)).xyz);
	LIGHT_BY_SUN(pos, SPECULAR);
}
