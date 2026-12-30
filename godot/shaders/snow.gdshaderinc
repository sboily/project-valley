#ifndef SNOW
#define SNOW
// Winter: where snow settles, and how much. To be included after lighting.gdshaderinc. The same formulas, for tyre
// grip, are in season.gd.
// All periods divide 512 m: the recentring of the world stays invisible.
global uniform vec4 snow_cover;  // 1 in winter, otherwise 0; altitude where snow begins (m); start and end of the climb to the pass, from west to east, in the frame of the altitude map (m)
global uniform vec4 snowfall;  // altitude above which it snows instead of raining; how much lower the fresh snow has brought the snow line (m)
global uniform sampler2D ski_runs : filter_linear, repeat_disable;  // distance to the edge of a groomed ski run: more than a half inside
global uniform vec4 ski_run_frame;  // corner of this picture in the frame of the altitude map (m), then one over its size; zero: no ski run
global uniform sampler2D shelters : filter_linear, repeat_disable;  // tunnels and galleries of the route: the road stays dry there

float random_n(vec2 p) {
	return fract(sin(dot(p, vec2(91.7, 233.1))) * 43758.5453);
}

float noise_n(vec2 p, float period) {
	vec2 i = floor(p);
	vec2 f = smoothstep(0.0, 1.0, fract(p));
	vec4 c = vec4(random_n(mod(i, period)), random_n(mod(i + vec2(1, 0), period)), random_n(mod(i + vec2(0, 1), period)), random_n(mod(i + vec2(1, 1), period)));
	return mix(mix(c.x, c.y, f.x), mix(c.z, c.w, f.x), f.y);
}

// Snow cover on the meadows: 0 at the snow line, 1 when everything is covered, 600 m higher, and a little more towards
// the pass. Negative below.
float snow_coat(float altitude) {
	return snow_cover.x * clamp((altitude - snow_cover.y) / 600.0, -1.0, 1.6);
}

// Share of what falls from the sky as snow rather than rain at this altitude.
float frozen(float altitude) {
	return smoothstep(-210.0, 0.0, altitude - snowfall.x);
}

// Snow on the roads: none up to La Grave, then more and more; east of the pass, where it is colder, it holds lower
// down. When the snow of the landscape begins above 1300 m, that of the road does so as much higher.
float road_snow(vec3 p) {
	float low = mix(1490.0, 1110.0, smoothstep(snow_cover.z, snow_cover.w, p.x + shadow_frame.x)) + max(snow_cover.y + snowfall.y - 1300.0, 0.0) - snowfall.y;
	float r = clamp((p.y - low) / 460.0, 0.0, 1.0) * smoothstep(0.0, 0.5, snow_coat(p.y));
	return r * (1.0 - smoothstep(0.15, 0.75, textureLod(shelters, (p.xz + shadow_frame.xy) * shadow_frame.zw, 0.0).r));
}

// Distance to the edge of the nearest groomed ski run (m): positive on it, -1000 without snow or far from any.
float inside_ski_run(vec3 p) {
	vec2 u = (p.xz + shadow_frame.xy - ski_run_frame.xy) * ski_run_frame.zw;
	if (snow_cover.x == 0.0 || ski_run_frame.z == 0.0 || u != clamp(u, 0.0, 1.0)) {
		return -1000.0;
	}
	return (textureLod(ski_runs, u, 0.0).r * 255.0 - 128.0) / 8.0;
}

const vec3 WHITE = vec3(0.635, 0.665, 0.715);

// Fresh snow close up: white, hardly carved by the wind. bump: added slope (east, south); d: distance to the eye.
vec3 fresh_snow(vec2 p, float d, out vec2 bump, out float rough) {
	vec2 e = vec2(0.25, 0.0);
	float a = noise_n(p * 0.5, 256.0);
	float b = noise_n(p * 2.0, 1024.0);
	bump = vec2(a - noise_n(p * 0.5 + e.xy, 256.0), a - noise_n(p * 0.5 + e.yx, 256.0)) * 0.9;
	float near = smoothstep(60.0, 15.0, d);
	if (near > 0.0) {
		bump += vec2(b - noise_n(p * 2.0 + e.xy, 1024.0), b - noise_n(p * 2.0 + e.yx, 1024.0)) * 0.35 * near;
	}
	rough = 0.75;
	float glare = 1.0;
	if (d < 16.0) {  // a few crystals sparkle as you move
		vec2 c = floor(p * 110.0);
		float h = random_n(mod(c, 4096.0));
		if (h > 0.985) {
			glare = 1.0 + 0.9 * step(0.72, fract(h * 971.0 + d * 0.9)) * smoothstep(16.0, 8.0, d);
		}
	}
	return WHITE * (0.92 + 0.12 * a + 0.05 * b * near) * glare;
}

// Groomed snow: smooth, whiter than the one around, a little bluish where the machines have piled it up along the edges.
vec3 groomed_snow(vec3 p, float inside) {
	float worn = noise_n(p.xz / 8.0, 64.0) * 0.6 + noise_n(p.xz / 2.0, 256.0) * 0.4;  // by the skis
	float bank = smoothstep(2.6, 1.0, inside) * smoothstep(-0.4, 0.6, inside);
	return WHITE * (1.12 + 0.07 * worn) * mix(vec3(1.0), vec3(0.80, 0.85, 0.93), bank * 0.8);
}

// Snow on what was built or placed there: roofs, low walls, rocks, parked cars. n: normal (world); returns the covered
// share.
float snow_on_top(vec3 p, vec3 n) {
	if (snow_cover.x == 0.0) {
		return 0.0;
	}
	float g = noise_n(p.xz * 0.5, 256.0) * 0.6 + noise_n(p.xz * 2.0, 1024.0) * 0.4;
	return smoothstep(0.05, 0.30, snow_coat(p.y) + (g - 0.5) * 0.45) * smoothstep(0.42, 0.62, n.y + (g - 0.5) * 0.16);
}


// In fragment(), before LIGHT_BY_SUN: layer of snow on a built surface. P: position in the game; N: normal of the
// surface, seen from the camera.
#define COVER_WITH_SNOW(P, N) if (snow_cover.x > 0.0) { \
	float share_n = snow_on_top(P, (INV_VIEW_MATRIX * vec4(N, 0.0)).xyz); \
	if (share_n > 0.0) { \
		vec2 bump_n; float gloss_n; \
		vec3 layer_n = fresh_snow((P).xz, length(VERTEX), bump_n, gloss_n); \
		ALBEDO = mix(ALBEDO, layer_n, share_n); \
		ROUGHNESS = mix(ROUGHNESS, gloss_n, share_n); \
		NORMAL = normalize(mix(NORMAL, normalize(N + (VIEW_MATRIX * vec4(bump_n.x, 0.0, bump_n.y, 0.0)).xyz * 0.7), 0.85 * share_n)); \
	} }

// Snowy distant landscape, from the summer photo. Firs stay dark under their snow; bare, grey-brown woods let the
// white ground show.
// blur: blurred photo; cv: tree cover (broadleaved, larches); w: covered share of the ground; t: noise.
vec3 whiten(vec3 c, vec3 blur, vec2 cv, float w, float t) {
	float l = dot(blur, vec3(0.3, 0.6, 0.1));
	float greenery = smoothstep(0.02, 0.12, (2.0 * blur.g - blur.r - blur.b) / (blur.r + blur.g + blur.b + 0.001));
	float dark = smoothstep(0.075, 0.038, l) * max(greenery, 0.55);
	float bare = smoothstep(0.05, 0.34, cv.x + cv.y);
	float detail = clamp(dot(c, vec3(0.3, 0.6, 0.1)) / max(l, 0.004), 0.4, 1.8);
	vec3 slope = mix(c, WHITE * mix(0.90, 1.05, clamp(detail - 0.5, 0.0, 1.0)), w);
	vec3 trunks = mix(vec3(0.112, 0.090, 0.072), vec3(0.150, 0.112, 0.074), cv.y / (cv.x + cv.y + 0.001)) * (0.75 + 0.5 * t) * detail;
	vec3 nu = mix(trunks, WHITE, w * (0.30 + 0.30 * t));
	vec3 fir = mix(c * vec3(0.80, 0.82, 0.95), WHITE, w * clamp(0.10 + 0.34 * (detail - 0.55), 0.04, 0.45));
	return mix(slope, mix(fir, nu, bare), dark);
}
#endif
