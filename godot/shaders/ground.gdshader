shader_type spatial;
// Close up: photographed materials (grass, forest, rock, scree, earth, gravel, cobbles, asphalt of the distant
// streets, river pebbles) chosen from the aerial photo, the slope and the OpenStreetMap plan; from afar: the aerial
// photo.
// The relief that the mesh cannot carry (gullies, terraces, boulders) comes from a picture made from IGN's laser
// survey.
#define FINE_NORMAL
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/season.gdshaderinc"
#include "res://shaders/wet.gdshaderinc"
#include "res://shaders/terrain.gdshaderinc"
uniform sampler2D photo : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D control_map : filter_linear, repeat_disable;  // street, water, path (signed distances), building density
uniform sampler2D relief : filter_linear_mipmap_anisotropic, repeat_disable;  // normal (east, south), hollow or bump
uniform float brightness = 0.6;
uniform sampler2D grass_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D pre_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D meadow_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D forest_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D forest_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grit_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grit_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D scree_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D scree_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D earth_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D earth_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paving_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paving_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_n : filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 pos;
varying vec3 nor;

void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	nor = MODEL_NORMAL_MATRIX * NORMAL;
}

// Material laid flat, sampled at two scales to break the repetition. The photo gives the detail (divided by its
// average), "target_color" the real colour wanted at that place.
void blend_flat(sampler2D ta, sampler2D tn, float e, float m, vec3 aim_point, float colors, inout vec4 a, inout vec3 d, inout float r, float w) {
	if (w < 0.004) {
		return;
	}
	vec2 u = pos.xz * e;
	vec2 u2 = vec2(-pos.z, pos.x) * e * 0.5 + 0.37;
	vec4 ca = mix(texture(ta, u), texture(ta, u2), m);
	vec3 detail = ca.rgb / max(textureLod(ta, u, 11.0).rgb, vec3(0.004));
	float grey = dot(detail, vec3(0.35, 0.5, 0.15));
	ca.rgb = aim_point * mix(vec3(grey), detail, colors);
	vec3 cn = mix(texture(tn, u).xyz, texture(tn, u2).yxz, m);
	// the highest material wins: natural transitions
	float k = clamp(w + (ca.a - a.a) * 0.6 * w * (1.0 - w) * 4.0, 0.0, 1.0);
	a = mix(a, ca, k);
	d = mix(d, vec3(cn.x * 2.0 - 1.0, 0.0, 1.0 - cn.y * 2.0), k);
	r = mix(r, cn.z, k);
}

// Texture projected on the three sides of the terrain (east, up, north), for the cliffs.
vec4 triplanar(sampler2D t, float e, vec3 p, float shift) {
	return texture(t, pos.zy * vec2(1, -1) * e + shift) * p.x + texture(t, pos.xz * e + shift) * p.y + texture(t, pos.xy * vec2(1, -1) * e - shift) * p.z;
}

vec3 rock_relief(float e, vec3 p, float shift) {
	vec3 nx = texture(rock_n, pos.zy * vec2(1, -1) * e + shift).xyz;
	vec3 ny = texture(rock_n, pos.xz * e + shift).xyz;
	vec3 nz = texture(rock_n, pos.xy * vec2(1, -1) * e - shift).xyz;
	return vec3(0.0, nx.y * 2.0 - 1.0, nx.x * 2.0 - 1.0) * p.x + vec3(ny.x * 2.0 - 1.0, 0.0, 1.0 - ny.y * 2.0) * p.y + vec3(nz.xy * 2.0 - 1.0, 0.0) * p.z;
}

void fragment() {
	vec3 n = normalize(nor);
	vec3 mesh = n;  // orientation of the mesh: this is what tells how to project the textures without stretching them
	float dist = length(VERTEX);
	vec3 ph = correct(texture(photo, UV).rgb, brightness);
	vec3 blur = correct(textureLod(photo, UV, blur_level(photo)).rgb, brightness);
	vec4 c = texture(control_map, UV);
	float edge = COLOR.r * 16.0;
	float town = c.a;
	float near = 1.0 - smoothstep(350.0, 1200.0, dist);
	float wide_scale = noise(pos.xz / 16.0, 32.0);
	float mean = noise(pos.xz / 2.0, 256.0);

	float alpine = mountain(pos.y);
	float sec = dryness(pos.y);

	// measured relief: replaces the normal of the mesh, except right next to roads and streets, where the ground was
	// reshaped
	vec3 rf = texture(relief, UV).rgb;
	float w_relief = smoothstep(1.5, 9.0, edge) * smoothstep(0.42, 0.22, c.r);
	vec2 nr = (rf.rg * 2.0 - 1.0) * 1.12;
	n = normalize(mix(n, vec3(nr.x, sqrt(max(1.0 - dot(nr, nr), 0.02)), nr.y), w_relief));
	float hollow = mix(0.5, rf.b, w_relief);

	float green = greenness(blur, wide_scale);
	float dark = smoothstep(0.055, 0.025, blur.g);
	bool is_cold = autumn + snow_cover.x > 0.0;
	vec2 cv = is_cold ? cover(pos) : vec2(0.0);
	vec3 summer = blur;
	float nu = smoothstep(0.19, 0.11, blur.g);
	if (is_cold) {
		vec3 f0 = blur;
		ph = turn_russet(ph, f0, pos, cv, wide_scale * 0.6 + mean * 0.4);
		blur = turn_russet(blur, f0, pos, cv, wide_scale);
	}
	float bank = smoothstep(8.0, 3.0, edge) * (1.0 - smoothstep(0.05, 0.3, town));
	green = max(green, bank * smoothstep(0.35, 0.6, wide_scale * 0.5 + mean * 0.3 + 0.3));
	float slope = max(1.0 - n.y, 1.0 - mesh.y);
	green = max(green, smoothstep(0.012, 0.05, slope) * smoothstep(1.0, 2.5, edge) * (0.55 + 0.45 * mean) * max(1.0 - alpine, (1.0 - sec) * nu));  // bare, light stone stays grey
	float flattened = 1.0 - smoothstep(0.22, 0.48, slope);  // on a rock face, any picture taken from the sky stretches into streaks
	dark *= green;
	float w_rock = smoothstep(0.22, 0.40, slope + (mean - 0.5) * 0.12 + (1.0 - green) * 0.07 * alpine + (hollow - 0.5) * 0.10);
	float shoulder = smoothstep(1.15, 0.45, edge + (mean - 0.5) * 0.8);
	float sharp_edge = clamp(dist * 0.0009, 0.006, 0.06);
	float w_street = smoothstep(0.5 - sharp_edge, 0.5 + sharp_edge, c.r);
	float w_path = smoothstep(0.42, 0.56, c.b + (mean - 0.5) * 0.06);
	float w_bed = smoothstep(0.30, 0.46, c.g + (mean - 0.5) * 0.12);  // pebbles of the river bed and banks
	float wet = smoothstep(0.44, 0.52, c.g);
	float spread = smoothstep(0.40, 0.24, 1.0 - mesh.y);  // no road or path painted across a cliff, where the road runs along a ledge or in a tunnel
	w_street *= spread;
	w_path *= spread;

	// snow: first in the hollows and between the tufts, then everywhere; it does not hold on rock faces, and less in
	// the streets
	float cold = 0.0;
	float remaining = 0.0;  // grass and stones that still stick out
	if (snow_cover.x > 0.0) {
		float m = snow_coat(pos.y) + (0.35 * wide_scale + 0.30 * mean + 0.35 * noise(pos.xz / 64.0, 8.0) - 0.5) * 0.6 - n.z * 0.18;
		m -= 0.10 * smoothstep(0.3, 0.9, cv.x + cv.y) + 0.25 * dark * (1.0 - smoothstep(0.05, 0.3, cv.x + cv.y));  // the branches hold some of it back
		float holds = smoothstep(0.40, 0.72, n.y + (mean - 0.5) * 0.28 + 0.10 * m + (0.5 - hollow) * 0.22);
		float street = mix(1.0, road_snow(pos) * (0.75 + 0.5 * mean), w_street);
		remaining = smoothstep(0.75, 0.15, m);
		cold = smoothstep(0.0, 0.30, m) * holds * smoothstep(0.0, 0.5, street) * (1.0 - wet);
	}
	float inside_run = inside_ski_run(pos);
	float run = smoothstep(-0.5, 0.5, inside_run);  // ski runs, from their own snow
	if (run > 0.0) {
		cold = max(cold, run);
		remaining *= 1.0 - run;
		hollow = mix(hollow, 0.6, run * 0.8);
		n = normalize(mix(n, mesh, run * 0.5));
	}

	vec3 color = ph;
	vec3 dn = vec3(0.0);
	float rug = 0.95;
	float fine_relief = 0.5;  // height of the material, from 0 in the hollows to 1
	if ((near > 0.0 || w_street > 0.0) && (cold < 0.995 || remaining > 0.0)) {
		vec4 a = vec4(0.0);
		vec3 d = vec3(0.0);
		float r = 1.0;
		float m = 0.25 + 0.5 * wide_scale;
		// real tint of the ground, taken from the aerial photo
		vec3 actual = blur;
		vec3 tint = lawn(actual, wide_scale, mean, sec, bank);
		blend_flat(grass_a, grass_n, 0.5, m, tint, 0.45, a, d, r, 1.0);
		blend_flat(pre_a, meadow_n, 0.5, m, tint * 0.85, 0.35, a, d, r, smoothstep(0.4, 0.75, mean * 0.5 + wide_scale * 0.6) * 0.8);
		blend_flat(forest_a, forest_n, 0.5, m, mix(actual, mix(vec3(0.060, 0.046, 0.025), vec3(0.115, 0.060, 0.018), autumn * smoothstep(0.05, 0.4, cv.x + cv.y)), 0.6), 0.8, a, d, r, dark * 0.85);
		vec3 stone = clamp(mix(actual, vec3(0.125, 0.117, 0.10), 0.4 + 0.5 * shoulder), vec3(0.05), vec3(0.21));
		blend_flat(grit_a, grit_n, 0.5, m, stone, 0.6, a, d, r, max(1.0 - green, shoulder));
		// high pastures: stony earth in the hollows and in patches, scree on the grey slopes
		float plates = smoothstep(0.56, 0.72, mean * 0.5 + wide_scale * 0.35 + (0.5 - hollow) * 0.5 + slope * 0.5);
		blend_flat(earth_a, earth_n, 0.5, m, clamp(mix(actual, vec3(0.115, 0.092, 0.062), 0.55), vec3(0.04), vec3(0.2)), 0.8, a, d, r, plates * mix(0.18, 0.85, alpine * mix(0.35, 1.0, sec)) * smoothstep(2.0, 6.0, edge));
		blend_flat(scree_a, scree_n, 0.25, m, stone, 0.6, a, d, r, (1.0 - green) * (1.0 - shoulder) * smoothstep(0.03, 0.11, slope + (mean - 0.5) * 0.06) * mix(0.35, 1.0, alpine));
		blend_flat(paving_a, paving_n, 0.5, 0.0, clamp(mix(actual, vec3(0.16, 0.15, 0.14), 0.5), vec3(0.05), vec3(0.22)), 0.6, a, d, r, (1.0 - green) * smoothstep(0.3, 0.6, town) * smoothstep(0.02, 0.006, slope) * (1.0 - shoulder));
		blend_flat(grit_a, grit_n, 0.5, m, vec3(0.19, 0.165, 0.13), 0.6, a, d, r, w_path * 0.85);
		blend_flat(grit_a, grit_n, 0.25, m, mix(vec3(0.17, 0.165, 0.15), vec3(0.055, 0.058, 0.05), wet), 0.7, a, d, r, w_bed);
		if (w_rock > 0.004) {
			vec3 p = pow(abs(mesh), vec3(4.0));
			p /= p.x + p.y + p.z;
			// three sizes of rock, chosen by distance and noise: no checkerboard far away, no blur close up
			float far = clamp(smoothstep(25.0, 220.0, dist) + (mean - 0.5) * 0.5 * smoothstep(10.0, 60.0, dist), 0.0, 1.0);
			vec4 ra = mix(triplanar(rock_a, 0.125, p, 0.0), triplanar(rock_a, 0.03125, p.xyz, 0.37), far);
			vec4 mass = triplanar(rock_a, 0.0078125, p, 0.61);
			ra.rgb *= mix(1.0, clamp(dot(mass.rgb, vec3(0.33)) / dot(textureLod(rock_a, vec2(0.0), 11.0).rgb, vec3(0.33)), 0.55, 1.6), 0.45);
			vec3 rd = mix(rock_relief(0.125, p, 0.0), rock_relief(0.03125, p, 0.37), far);
			float grey = dot(blur, vec3(0.3, 0.6, 0.1));
			ra.rgb = mix(vec3(dot(ra.rgb, vec3(0.33))), ra.rgb, 0.45) * mix(1.7, clamp(grey / 0.09, 0.6, 2.0), 0.6);
			ra.rgb = mix(ra.rgb, ra.rgb * clamp(ph / max(blur, vec3(0.01)), 0.6, 1.6), mix(0.15, 0.6, flattened));  // cracks and ledges of the aerial photo
			float k = clamp(w_rock + (ra.a - a.a) * 2.0 * w_rock * (1.0 - w_rock), 0.0, 1.0);
			a.rgb = mix(a.rgb, ra.rgb, k);
			d = mix(d, rd * 1.3, k);
			r = mix(r, 0.88, k);
		}
		// tracks, tufts and shadows of the aerial photo, then hollows darker than bumps
		float route = clamp(dot(ph, vec3(0.3, 0.6, 0.1)) / max(dot(blur, vec3(0.3, 0.6, 0.1)), 0.004), 0.5, 1.8);
		a.rgb *= mix(1.0, route, 0.6 * flattened * smoothstep(2.0, 7.0, edge) * (1.0 - w_street));
		// tufts, stones and patches from half a metre to three metres: without them, a meadow seen from a hundred
		// metres is smooth
		float tuft = dot(texture(scree_a, pos.xz * 0.0625 + 0.13).rgb, vec3(0.33)) / dot(textureLod(scree_a, vec2(0.0), 11.0).rgb, vec3(0.33));
		tuft *= dot(texture(earth_a, pos.zx * vec2(1.0, -1.0) * 0.03125 + 0.4).rgb, vec3(0.33)) / dot(textureLod(earth_a, vec2(0.0), 11.0).rgb, vec3(0.33));
		a.rgb *= mix(1.0, clamp(tuft, 0.45, 1.75), mix(0.3, 0.7, alpine) * flattened * smoothstep(3.0, 9.0, edge) * smoothstep(5.0, 25.0, dist));
		// bumps in the turf: the normal of the grass, enlarged eight times
		vec3 clump = texture(grass_n, pos.xz * 0.0625 + 0.21).xyz;
		d.xz += (vec2(clump.x, 1.0 - clump.y) * 2.0 - 1.0) * vec2(1.0, 1.0) * mix(0.25, 0.8, alpine) * smoothstep(1.5, 5.0, edge) * (1.0 - w_rock);
		a.rgb *= 0.85 + 0.3 * wide_scale;
		// dead leaves, at the foot of the trees and in the hollows; under the larches, a carpet of golden needles
		if (is_cold && cv.x + cv.y > 0.01) {
			float share = autumn + 0.55 * snow_cover.x;  // in winter some are left, browned and packed down
			float heap = smoothstep(0.30, 0.85, cv.x * 1.15 + (mean - 0.5) * 0.55 + (wide_scale - 0.5) * 0.25 + (0.5 - hollow) * 0.3 + shoulder * 0.12 * step(0.05, cv.x)) * flattened * (1.0 - w_bed);
			vec2 bump;
			vec4 fm = dead_leaves(pos, heap, dist, bump);
			fm.rgb *= mix(vec3(0.62, 0.70, 0.95), vec3(1.0), autumn);
			a.rgb = mix(a.rgb, vec3(0.25, 0.145, 0.032) * (0.6 + 0.8 * mean) * mix(0.55, 1.0, autumn), share * smoothstep(0.25, 0.9, cv.y + (mean - 0.5) * 0.7) * 0.55 * flattened);
			a.rgb = mix(a.rgb, fm.rgb, fm.a * share);
			d.xz += bump * share;
		}
		fine_relief = a.a;
		vec4 b = a;
		blend_flat(asphalt_a, asphalt_n, 0.25, m, vec3(0.062, 0.062, 0.064) * (0.8 + 0.45 * mean), 0.8, b, d, r, w_street);
		if (autumn > 0.0 && w_street > 0.01 && cv.x > 0.02) {  // in the streets, the wind pushes them against the edges
			vec2 bump;
			vec4 fm = dead_leaves(pos, smoothstep(0.15, 0.8, cv.x) * (0.05 + 0.5 * smoothstep(0.75, 0.5, c.r)) * (0.4 + 1.2 * mean), dist, bump);
			b.rgb = mix(b.rgb, fm.rgb, fm.a * autumn * w_street);
		}
		color = mix(color, b.rgb, max(near, w_street * smoothstep(420.0, 200.0, dist)));
		dn = d * max(near, 0.0);
		rug = mix(rug, r, near);
	}
	// far away, the grain of rock and scree, which the photo, taken from the sky, stretches or smooths on the slopes
	float wall_side = (1.0 - near) * smoothstep(0.10, 0.34, slope) * (1.0 - 0.7 * green);
	if (wall_side > 0.01) {
		vec3 p = pow(abs(mesh), vec3(4.0));
		p /= p.x + p.y + p.z;
		vec4 g = triplanar(rock_a, 0.03125, p, 0.37) * 0.5 + triplanar(rock_a, 0.0078125, p, 0.61) * 0.5;
		color *= mix(1.0, clamp(dot(g.rgb, vec3(0.33)) / dot(textureLod(rock_a, vec2(0.0), 11.0).rgb, vec3(0.33)), 0.45, 1.7), wall_side * 0.8);
	}
	color *= mix(0.62, 1.30, smoothstep(0.12, 0.88, hollow));
	if (cold > 0.0) {
		vec2 bump;
		float gloss;
		vec3 white = fresh_snow(pos.xz, dist, bump, gloss) * mix(0.84, 1.03, smoothstep(0.15, 0.7, hollow));
		white = mix(white, white * vec3(0.80, 0.775, 0.745), smoothstep(1.6, 0.2, edge + (mean - 0.5)) * 0.55);  // dirty right next to the road
		float w = smoothstep(0.0, 0.30, cold * 1.30 - remaining * fine_relief * 0.75 * near);
		vec3 far = whiten(ph, summer, cv, cold, wide_scale);
		white = mix(white, far, 1.0 - near);
		if (run > 0.0) {
			white = mix(white, groomed_snow(pos, inside_run), run);
			bump *= 1.0 - 0.8 * run;
		}
		color = mix(color, white, mix(cold, w, near));
		dn = mix(dn, vec3(bump.x, 0.0, bump.y), w);
		rug = mix(rug, gloss, w);
	}
	if (pos.y > 2300.0 && cold < 0.99) {
		vec3 raw_value = mix(textureLod(photo, UV, blur_level(photo)).rgb, texture(photo, UV).rgb, 0.6);
		float w_snow = snow(raw_value, pos.y) * (1.0 - cold);
		color = mix(color, ice(raw_value) * mix(0.85, 1.08, smoothstep(0.2, 0.8, hollow)) * (0.94 + 0.12 * mean), w_snow);
		rug = mix(rug, 0.6, w_snow);
		dn *= 1.0 - 0.9 * w_snow;
		float w_powder = powder(pos.y, n, wide_scale * 0.4 + mean * 0.25 + 0.35 * noise(pos.xz / 64.0, 8.0)) * 0.85;
		color = mix(color, vec3(0.74, 0.77, 0.81) * mix(0.85, 1.08, smoothstep(0.2, 0.8, hollow)), w_powder);
		rug = mix(rug, 0.7, w_powder);
	}
	color *= 1.0 - 0.32 * COLOR.b;  // valley sides: share of hidden sky, computed from the terrain
	float water = water_at(pos);
	color *= mix(1.0, 0.70, water);
	rug *= mix(1.0, 0.62, water);
	AO = mix(mix(0.5, 1.0, smoothstep(0.05, 0.5, hollow)), 1.0, cold * 0.6);
	SPECULAR = 0.35;
	ALBEDO = color;
	ROUGHNESS = 0.9;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	REFINE(normalize((VIEW_MATRIX * vec4(normalize(n + dn), 0.0)).xyz), rug);
	LIGHT_BY_SUN(pos, SPECULAR);
}
