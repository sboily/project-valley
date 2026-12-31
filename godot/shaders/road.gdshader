shader_type spatial;
// Road surface: two photographed asphalts blended by patches and wheel tracks. The markings lie on top
// (road_paint.gdshader).
// UV.x = offset from the centre line (m). Vertex colour: half width / 10, number of lanes / 4, distance to the tunnel
// exit / 64 m; black in the streets.
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/season.gdshaderinc"
#include "res://shaders/wet.gdshaderinc"
#include "res://shaders/rain_floor.gdshaderinc"
uniform sampler2D new_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D new_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D worn_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D worn_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool repairs = false;

global uniform vec2 tunnel_background;  // see tunnel.gdshader
#define MY_TUNNEL ((CAMERA_VISIBLE_LAYERS & 0x80000u) != 0u && (CAMERA_VISIBLE_LAYERS & 0x40000u) == 0u ? tunnel_background.y : tunnel_background.x)  // each player has their own layer, see camera.gd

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

// Resurfacing and narrow bitumen joints follow the road through bends. UV.y restarts at multiples
// of 512 m on tile boundaries. Fade sub-pixel seams before they would shimmer at driving speed.
void mend(vec2 road, float side, float broad, float mottled, inout vec3 pigment, inout float rug) {
	float across = max(fwidth(road.x), 0.004);
	float along = max(fwidth(road.y), 0.01);
	float grit = noise(pos.xz * 4.0, 2048.0) - 0.5;
	float dust = smoothstep(0.0, 0.35, 0.31 - side + grit * 0.16 + 0.19 * (mottled - 0.5));
	pigment = mix(pigment, pigment * vec3(1.34, 1.21, 1.03), dust);
	float cell = mod(floor(road.y / 16.0), 32.0);
	float w = hash(vec2(cell, 17.0));
	float local = mod(road.y, 16.0) - 8.0;
	float offset = (hash(vec2(cell, 61.0)) - 0.5) * 3.2;
	float dx = abs(road.x - offset + grit * 0.13 + (mottled - 0.5) * 0.28) - (0.25 + 0.73 * w);
	float dy = abs(local + (road.x - offset) * (w - 0.5) + grit * 0.18) - (0.45 + 4.8 * w);
	// Rounded corners disintegrate first, the binder survives longer down the sides.
	float radius = 0.18 + 0.24 * mottled;
	vec2 corner = max(vec2(dx, dy) + radius, vec2(0.0));
	float seam = min(max(dx, dy) + radius, 0.0) + length(corner) - radius;
	float edge = seam / mix(across, along, smoothstep(-0.15, 0.15, dy - dx));
	float coverage = (1.0 - smoothstep(-0.75, 0.75, edge)) * smoothstep(0.47, 0.68, broad);
	float joint = 1.0 - smoothstep(0.01, 0.05 + across, abs(seam));
	joint *= min(1.0, 0.035 / across) * min(1.0, 0.12 / along) * smoothstep(0.47, 0.68, broad);
	pigment *= 1.0 - coverage * (0.16 + w * 0.15) - joint * 0.22;
	rug = mix(rug, 0.77, coverage * 0.6);
}

void fragment() {
	vec3 n = normalize(nor);
	float wide_scale = noise(pos.xz / 16.0, 32.0);
	float mean = noise(pos.xz / 4.0, 128.0);
	float trip = step(0.05, COLOR.r);
	float edge = 1.0;
	float roadside = 3.0;  // distance to the edge of the road (m)
	float traces = 0.0;
	if (trip > 0.5) {
		float half_size = COLOR.r * 10.0;
		float roads = max(1.0, round(COLOR.g * 4.0));
		float l = (2.0 * half_size - 0.9) / roads;
		float d = (fract((UV.x + half_size - 0.45) / l) - 0.5) * l;
		float axle = (abs(d) - 0.76) / 0.3;
		traces = exp(-axle * axle);
		roadside = half_size - abs(UV.x);
		edge = smoothstep(0.0, 0.38, roadside);
	}
	float k = 0.62 * smoothstep(0.55, 0.72, wide_scale * 0.7 + mean * 0.3 + (1.0 - trip) * 0.05);
	vec2 u = pos.xz * 0.25;
	// the worn asphalt is turned and stretched from place to place: its cracks do not visibly repeat
	float ou = step(0.5, noise(pos.xz / 32.0 + 7.3, 16.0));
	vec2 uu = mix(mat2(vec2(0.137, 0.105), vec2(-0.105, 0.137)) * pos.xz, mat2(vec2(0.061, -0.171), vec2(0.171, 0.061)) * pos.xz, ou);
	vec4 a = mix(texture(new_a, u), texture(worn_a, uu), k);
	vec3 t = mix(texture(new_n, u).xyz, texture(worn_n, uu).xyz, k);
	vec3 c = a.rgb * mix(1.15, 0.95, k) * (0.86 + 0.28 * mean) * mix(1.0, 0.82, traces);
	c *= mix(0.62 + 0.25 * mean, 1.0, edge);  // grimy edges
	vec2 bump = vec2(0.0);
	if (autumn > 0.0 && COLOR.b < 0.01) {
		// dead leaves: gathered against the edges, rare where the wheels pass
		vec2 cv = cover(pos);
		float f = smoothstep(0.06, 0.55, cv.x + 0.25 * cv.y);
		float sheet = f * (0.75 * exp(-max(roadside, 0.0) / 0.45) + 0.07 * (1.0 - traces)) * smoothstep(0.15, 0.75, mean * 0.7 + wide_scale * 0.5 + 0.1);
		vec4 fm = dead_leaves(pos, sheet, length(VERTEX), bump);
		c = mix(c, vec3(0.21, 0.12, 0.030), smoothstep(0.2, 0.8, cv.y) * exp(-max(roadside, 0.0) / 0.30) * 0.55 * (0.5 + mean));  // larch needles
		c = mix(c, fm.rgb, fm.a);
		t.z = mix(t.z, 0.85, fm.a);
	}
	float rug = clamp(t.z * mix(1.0, 0.84, traces), 0.35, 1.0);
	if (repairs && trip > 0.5 && COLOR.b < 0.01) {
		mend(UV, roadside, wide_scale, mean, c, rug);
	}
	vec3 grain = vec3(t.x * 2.0 - 1.0, 0.0, 1.0 - t.y * 2.0);
	if (snow_cover.x > 0.0) {
		float r = road_snow(pos);
		float sec = max(smoothstep(0.15, 0.75, textureLod(shelters, (pos.xz + shadow_frame.xy) * shadow_frame.zw, 0.0).r), smoothstep(0.0, 0.3, COLOR.b));
		r *= 1.0 - sec;
		// snow melted by salt: the road is damp, darker, dry in patches
		float damp = smoothstep(-0.1, 0.35, snow_coat(pos.y)) * (1.0 - sec) * smoothstep(0.62, 0.38, wide_scale * 0.6 + mean * 0.4 - 0.25 * r);
		c *= mix(1.0, 0.62, damp);
		rug = mix(rug, 0.42, damp * 0.8);
		// snow: first on the edges and between the wheels, then over the whole width, packed by the traffic
		float fine = noise_n(pos.xz * 2.0, 1024.0);
		float d = length(VERTEX);
		float files = trip > 0.5 ? traces * (0.80 + 0.20 * noise_n(vec2(UV.x * 5.0, UV.y * 0.5), 256.0)) : smoothstep(0.35, 0.65, noise_n(pos.xz * 0.5, 256.0)) * 0.7;
		float q = r * 1.22 + 0.42 * exp(-max(roadside, 0.0) / 0.5) * smoothstep(0.0, 0.08, r) - files * mix(0.95, 0.25, smoothstep(0.55, 1.0, r)) - 0.31 + (0.50 * fine + 0.30 * mean + 0.20 * wide_scale - 0.5) * 0.38;
		float w = smoothstep(-0.03, 0.20, q);
		if (w > 0.0) {
			vec2 hollow;
			float gloss;
			vec3 white = fresh_snow(pos.xz, d, hollow, gloss);
			float packed = files * smoothstep(0.1, 0.5, r);  // the wheels smooth it and turn it grey
			white *= mix(vec3(1.0), vec3(0.62, 0.635, 0.66) * (0.85 + 0.3 * fine), packed) * mix(vec3(0.80, 0.785, 0.76), vec3(1.0), smoothstep(0.1, 0.75, r));
			c = mix(c, vec3(0.20, 0.195, 0.19) * (0.7 + 0.6 * fine), smoothstep(0.0, 0.35, w) * 0.8);  // at the edge, melted snow mixed with salt and mud
			c = mix(c, white, smoothstep(0.25, 1.0, w) * mix(0.90, 0.97, r));
			rug = mix(rug, mix(gloss, 0.45, packed), w);
			grain = mix(grain, vec3(hollow.x, 0.0, hollow.y) * mix(1.0, 0.35, packed), w);
		}
	}
	float water = water_on_road(pos) * (1.0 - smoothstep(0.0, 0.3, COLOR.b));
	if (water > 0.0) {
		water *= 1.0 - 0.85 * sheltered(pos);
		float hollow = 0.40 * mean + 0.28 * wide_scale + 0.24 * noise(pos.xz, 512.0) + 0.09 * traces + 0.16 * exp(-max(roadside, 0.0) / 0.5);
		flood(pos, water, hollow, length(VERTEX), c, rug, grain);
	}
	ALBEDO = c;
	ROUGHNESS = rug;
	SPECULAR = 0.4;
	AO = mix(mix(1.0, 0.07, smoothstep(0.0, 0.42, COLOR.b)), 1.0, MY_TUNNEL);
	AO_LIGHT_AFFECT = 0.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n + grain + vec3(bump.x, 0.0, bump.y)), 0.0)).xyz);
	LIGHT_BY_SUN(pos, SPECULAR);
}
