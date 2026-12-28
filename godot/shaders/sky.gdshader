shader_type sky;
render_mode use_quarter_res_pass;
// Sky at any hour: scattering of light in the air (tables of "workshop sky"), photographed clouds relit by the sun
// or Moon of the moment, the Moon and its phases, the Milky Way. The stars are drawn separately, one by one
// (stars.gdshader).
uniform sampler2D transmission : filter_linear, repeat_disable;  // sunlight that reaches a given altitude
uniform sampler2D multiples : filter_linear, repeat_disable;  // light scattered several times
uniform sampler2D clouds : filter_linear_mipmap, repeat_enable;  // red: opacity, green: lightness
uniform sampler2D milky_way : filter_linear_mipmap, repeat_enable;
uniform sampler2D moon_disc : source_color, filter_linear_mipmap, repeat_disable;

uniform vec3 sun = vec3(-0.3775, 0.7415, 0.5547);  // towards the sun
uniform vec3 glare = vec3(9.4);  // sunlight, at the exposure of the moment
uniform float altitude = 1.0;  // of the viewer (km)
uniform vec3 moon = vec3(0.0, -1.0, 0.0);
uniform vec3 celestial_north = vec3(0.0, 0.7, -0.7);
uniform float moon_glare = 0.0;  // brightness of the disc
uniform float moon_phase = 1.0;  // lit part
uniform float coverage = 1.0;  // 0 clear sky, 1 all the clouds of the photo
uniform vec3 cloud_daylight = vec3(2.0);  // sunlight at cloud height
uniform vec3 cloud_moonlight = vec3(0.0);
uniform vec3 vault = vec3(0.2);  // average ambient light
uniform vec3 night_background = vec3(0.0);  // glow of the night sky
uniform vec3 night_light = vec3(0.0);  // added only to the ambient light of the night: the eye gets used to the dark
uniform float spread = 0.0;  // low sun: the glow of the sunset does not overwhelm the rest of the ambient light
uniform vec3 ground = vec3(0.1);  // light reflected by the ground
uniform float milky_way_strength = 0.0;
uniform mat3 to_stars;  // game axes -> star axes
uniform float deck = 0.0;  // grey layer that closes the sky: 0 none, 1 no gap left
uniform vec3 deck_light = vec3(0.3);  // seen from below
uniform vec2 deck_drift = vec2(0.0);  // how far the wind has carried it, in heights of the layer
uniform vec3 mist = vec3(0.3);  // colour of the haze, which hides the foot of the layer
uniform float mist_height = 0.1;  // sine of the angle where it ends
uniform vec4 shooting_star = vec4(0.0);  // shooting star: head, progress (0: none)
uniform vec3 shooting_star_heading = vec3(1.0, 0.0, 0.0);

const float RT = 6371.0;
const float HA = 100.0;
const vec3 RAY = vec3(5.802, 13.558, 33.1) * 1e-3;
const float MIE_D = 3.996e-3 * 0.55;
const float MIE_A = 4.40e-3 * 0.55;
const vec3 OZO = vec3(0.650, 1.881, 0.085) * 1e-3;

vec3 read_t(float h, float mu) {
	return textureLod(transmission, vec2((sign(mu) * sqrt(abs(mu)) + 1.0) * 0.5, sqrt(clamp(h / HA, 0.0, 1.0))), 0.0).rgb;
}

vec3 air(vec3 v, vec3 s, float h) {
	float r = RT + h;
	float mu = v.y;
	float cs = dot(v, s);
	float t1 = -r * mu + sqrt(max(r * r * (mu * mu - 1.0) + (RT + HA) * (RT + HA), 0.0));
	float d = r * r * (mu * mu - 1.0) + RT * RT;
	if (mu < 0.0 && d >= 0.0) {
		t1 = -r * mu - sqrt(d);
	}
	float ph_r = 3.0 / (16.0 * PI) * (1.0 + cs * cs);
	const float g = 0.8;
	float ph_m = 3.0 / (8.0 * PI) * (1.0 - g * g) * (1.0 + cs * cs) / ((2.0 + g * g) * pow(1.0 + g * g - 2.0 * g * cs, 1.5));
	vec3 tr = vec3(1.0);
	vec3 l = vec3(0.0);
	float a = 0.0;
	const int N = 26;
	for (int i = 0; i < N; i++) {
		float b = float(i + 1) / float(N);
		b *= b;
		float dt = t1 * (b - a);
		float t = t1 * (a + b) * 0.5;
		a = b;
		float q = sqrt(r * r + t * t + 2.0 * r * t * mu);
		float al = max(q - RT, 0.0);
		float ms = (r * s.y + t * cs) / q;
		vec3 dr = exp(-al / 8.0) * RAY;
		float m = exp(-al / 1.2);
		vec3 ex = dr + m * (MIE_D + MIE_A) + max(0.0, 1.0 - abs(al - 25.0) / 15.0) * OZO;
		vec3 spacing = exp(-ex * dt);
		vec3 src = (dr * ph_r + m * MIE_D * ph_m) * read_t(al, ms) + textureLod(multiples, vec2(ms * 0.5 + 0.5, sqrt(clamp(al / HA, 0.0, 1.0))), 0.0).rgb * (dr + m * MIE_D);
		l += tr * (1.0 - spacing) / ex * src;
		tr *= spacing;
	}
	return l;
}

vec2 plan(vec3 d) {
	return vec2(atan(d.x, -d.z) / TAU + 0.5, acos(clamp(d.y, 0.0, 1.0)) / (PI * 0.5));
}

float opacity(vec3 d, float level) {
	float o = textureLod(clouds, plan(normalize(d)), level).r;
	return clamp((o - (1.0 - coverage)) / max(coverage, 0.05), 0.0, 1.0) * step(0.01, coverage);
}

// Cloud lit by the sun or Moon: darker behind other clouds, with a bright rim against the light.
vec3 light_up(vec3 d, vec3 sun_direction, vec3 light_amount, float o, float brightness, float level) {
	if (max(light_amount.r, light_amount.b) < 1e-4) {
		return vec3(0.0);
	}
	vec3 t = normalize(sun_direction - d * dot(sun_direction, d) + vec3(1e-4));
	float ahead = opacity(d + t * 0.02, level) * 0.4 + opacity(d + t * 0.05, level + 1.0) * 0.35 + opacity(d + t * 0.10, level + 2.0) * 0.25;
	float c = dot(d, sun_direction);
	float low = smoothstep(0.35, 0.0, sun_direction.y);  // low sun: it lights the side and the underside
	float shadow = exp(-ahead * mix(0.9, 1.7, low)) ;
	float seam = pow(max(c, 0.0), 10.0) * (1.0 - o * 0.75) * 2.2;
	return light_amount * ((0.12 + 0.88 * brightness) * mix(0.42, 1.0, shadow) * (0.62 + 0.18 * c) + seam * shadow);
}

float random_c(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float puff(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(random_c(i), random_c(i + vec2(1, 0)), f.x), mix(random_c(i + vec2(0, 1)), random_c(i + vec2(1, 1)), f.x), f.y);
}

// Thickness of the grey layer in this direction, from 0 to 1: long rolls, ragged underneath.
float folds(vec3 d) {
	vec2 p = d.xz / (max(d.y, 0.0) + 0.10) * 1.1 + deck_drift;
	p += 0.9 * vec2(puff(p * 0.7 + 3.1), puff(p * 0.7 + 17.7));
	float sum = 0.0;
	float weight = 0.5;
	for (int i = 0; i < 5; i++) {
		sum += weight * puff(p);
		p = mat2(vec2(1.6, 1.2), vec2(-1.2, 1.6)) * p + 11.3;
		weight *= 0.52;
	}
	return clamp(sum, 0.0, 1.0);
}

void sky() {
	vec3 d = normalize(EYEDIR);
	if (AT_QUARTER_RES_PASS) {
		vec3 v = d;
		v.y = max(v.y, 0.0005);
		COLOR = deck < 1.0 ? air(normalize(v), sun, altitude) * glare : vec3(0.0);
		ALPHA = deck > 0.0 ? folds(d) : 0.0;
	} else {
		vec3 c = QUARTER_RES_COLOR.rgb;
		if (AT_CUBEMAP_PASS) {
			c = deck < 1.0 ? air(normalize(vec3(d.x, max(d.y, 0.0005), d.z)), sun, altitude) * glare : vec3(0.0);
		}
		float high = max(d.y, 0.0);
		vec3 background = night_background * (1.0 + 1.6 * exp(-high * 7.0));
		if (!AT_CUBEMAP_PASS) {
			vec3 e = to_stars * d;
			if (milky_way_strength > 0.0) {
				vec3 g = textureLod(milky_way, vec2(0.5 - atan(e.y, e.x) / TAU, 0.5 - asin(clamp(e.z, -1.0, 1.0)) / PI), 0.0).rgb;
				g = max(g - 0.012, vec3(0.0));
				g = g / (1.0 + 2.2 * dot(g, vec3(0.33)));
				g = mix(vec3(dot(g, vec3(0.3, 0.5, 0.2))), g, 0.6);  // to the eye, the Milky Way is almost white
				background += pow(g, vec3(1.3)) * vec3(0.88, 0.95, 1.18) * milky_way_strength * exp(-0.13 / max(high, 0.02)) * 1.25;
			}
			if (shooting_star.w > 0.0) {  // trail behind the head, fading out
				vec3 f = d - shooting_star.xyz;
				float x = -dot(f, shooting_star_heading);
				float y = length(f + shooting_star_heading * x);
				background += vec3(0.85, 0.95, 1.0) * shooting_star.w * 1.6 * exp(-y * y / 1.2e-6) * smoothstep(-0.001, 0.001, x) * exp(-x * 14.0) * milky_way_strength * 6.0;
			}
			// Moon: twice its natural size, as it feels to the eye
			float cl = dot(d, moon);
			if (cl > 0.9 && moon_glare > 0.0) {
				vec3 hl = normalize(celestial_north - moon * dot(celestial_north, moon));
				vec3 dl = cross(hl, moon);
				vec2 p = vec2(dot(d, dl), dot(d, hl)) / 0.0095;
				float r2 = dot(p, p);
				float px = fwidth(p.x) + 1e-5;
				float inside = 1.0 - smoothstep(1.0 - px, 1.0 + px, sqrt(r2));
				vec3 n = dl * p.x + hl * p.y - moon * sqrt(max(1.0 - r2, 0.0));
				float daylight = smoothstep(-0.02, 0.22, dot(n, sun));
				vec3 disc = texture(moon_disc, p * vec2(0.5, -0.5) + 0.5).rgb;
				vec3 t = read_t(altitude, moon.y);
				background = mix(background, disc * vec3(1.0, 0.97, 0.90) * t * moon_glare * (daylight + 0.012), inside);
				background += t * vec3(0.8, 0.9, 1.0) * moon_glare * moon_phase * (0.010 * exp(-(1.0 - cl) * 900.0) + 0.0022 * exp(-(1.0 - cl) * 60.0)) * (1.0 - inside);
			}
			float cs = dot(d, sun);
			float disc = smoothstep(cos(0.0062), cos(0.0045), cs);
			c += disc * min(glare.g * 9.0, 60.0) * read_t(altitude, sun.y);
		}
		c += background;
		float level = AT_CUBEMAP_PASS ? 4.0 : 0.0;
		float o = opacity(vec3(d.x, high, d.z), level);
		if (o > 0.002) {
			float brightness = textureLod(clouds, plan(normalize(vec3(d.x, high, d.z))), level).g;
			vec3 n = light_up(d, sun, cloud_daylight, o, brightness, level) + light_up(d, moon, cloud_moonlight, o, brightness, level) + vault * (0.55 + 0.6 * brightness);
			n = mix(n, c, 0.75 * exp(-high * 9.0));  // far away, the clouds blend into the haze
			c = mix(c, n, o * mix(0.94, 0.7, 1.0 - smoothstep(0.0, 0.2, high)));
		}
		if (deck > 0.0) {
			float thick = AT_CUBEMAP_PASS ? 0.5 : QUARTER_RES_COLOR.a;
			// brighter overhead, as under any overcast sky, and where the layer is thin
			vec3 grey = deck_light * (0.70 + 0.45 * high) * mix(1.32, 0.68, smoothstep(0.22, 0.74, thick));
			grey = mix(mist, grey, smoothstep(0.0, mist_height, high));
			// it comes and goes by its thickest parts first
			c = mix(c, grey, smoothstep(1.0 - deck, 1.35 - deck, thick * 0.35 + deck));
		}
		if (AT_CUBEMAP_PASS) {
			const vec3 grey = vec3(0.3, 0.5, 0.2);
			c /= 1.0 + spread * (1.0 - deck) * dot(c, grey) / max(dot(vault, grey) * 2.5, 0.001);
			c = mix(c, ground, smoothstep(0.02, -0.12, d.y)) + night_light;
		} else {
			c = mix(c, ground * 0.5, smoothstep(-0.01, -0.05, d.y));  // through the gaps between two meshes, the ground and not a bright sky
		}
		COLOR = c;
	}
}
