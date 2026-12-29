#ifndef AIR
#define AIR
// What the air hides between the eye and a thing: haze everywhere, fog lying at the bottom of the valleys, clouds that
// come down on the mountains. Worked out along the line of sight: one can drive into the fog and out of it, and look at it
// from above. The values come from air.gd.
global uniform vec4 shadow_frame;  // from x, z in the game to the pictures: offset, then scale
global uniform vec3 sun_direction;  // towards the sun, or the Moon at night
global uniform vec4 air_haze;  // colour, density (per metre)
global uniform vec4 air_glare;  // light that the haze sends on around the sun
global uniform vec4 fog_bank;  // density (per metre), altitude of the top, thickness of the fringe, height of the waves (m)
global uniform vec4 fog_sun;  // sunlight on top of the fog
global uniform vec4 fog_sky;  // light of the sky, also reaching the inside
global uniform vec4 cloud_bank;  // density (per metre), altitude of the base, thickness of the fringe, depth of the rags (m)
global uniform vec4 cloud_light;  // light of the grey layer seen from below
global uniform vec4 air_drift;  // how far the wind has carried the fog (m), then the clouds (in heights of the layer)
global uniform vec4 air_eyes;  // places of the players' cameras (x, z)
global uniform vec4 air_player_1;  // direction of their headlights, times the strength; how far their camera is inside a tunnel (m)
global uniform vec4 air_player_2;
global uniform sampler2D billows : filter_linear_mipmap, repeat_enable;  // height of the waves, from 0 to 1

// Mean density, between two altitudes, of a layer that thickens from nothing at a to 1 at b.
float layer_filled(float y, float a, float b) {
	float t = clamp(y - a, 0.0, b - a);
	return t * t * 0.5 / (b - a) + max(y - b, 0.0);
}

float layer_mean(float y1, float y2, float a, float b) {
	float gap = y2 - y1;
	return abs(gap) > 0.5 ? (layer_filled(y2, a, b) - layer_filled(y1, a, b)) / gap : clamp(((y1 + y2) * 0.5 - a) / (b - a), 0.0, 1.0);
}

float billow(vec2 p, float level) {
	return textureLod(billows, p / 2300.0, level).r * 0.65 + textureLod(billows, p.yx / 610.0 + 0.37, level + 1.9).r * 0.35;
}

float cloud_random(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float cloud_puff(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(cloud_random(i), cloud_random(i + vec2(1, 0)), f.x), mix(cloud_random(i + vec2(0, 1)), cloud_random(i + vec2(1, 1)), f.x), f.y);
}

// Thickness of the grey layer in this direction, from 0 to 1: long rolls, ragged underneath.
float cloud_folds(vec3 d) {
	vec2 p = d.xz / (max(d.y, 0.0) + 0.10) * 1.1 + air_drift.zw;
	p += 0.9 * vec2(cloud_puff(p * 0.7 + 3.1), cloud_puff(p * 0.7 + 17.7));
	float sum = 0.0;
	float weight = 0.5;
	for (int i = 0; i < 5; i++) {
		sum += weight * cloud_puff(p);
		p = mat2(vec2(1.6, 1.2), vec2(-1.2, 1.6)) * p + 11.3;
		weight *= 0.52;
	}
	return clamp(sum, 0.0, 1.0);
}

// Colour of the grey layer seen from below: brighter overhead, as under any overcast sky, and where it is thin. high: sine of
// the angle above the horizon.
vec3 cloud_seen(float high, float thick) {
	return cloud_light.rgb * (0.70 + 0.45 * high) * mix(1.32, 0.68, smoothstep(0.22, 0.74, thick));
}

// Light of one's own headlights that the fog sends back: a pale sheet ahead, which stops at the height of the beam.
vec3 beam_seen(vec3 dir, vec3 beam, float d, float thickness) {
	float strength = length(beam);
	if (strength < 0.01) {
		return vec3(0.0);
	}
	float sideways = dot(normalize(dir.xz + vec2(1e-5)), normalize(beam.xz + vec2(1e-5)));
	float up = dir.y - beam.y / strength;
	float sheet = smoothstep(0.60, 1.0, sideways) * smoothstep(0.17, -0.03, up) * smoothstep(-0.75, -0.10, up);
	return vec3(1.0, 0.96, 0.88) * strength * sheet * (1.0 - exp(-1.3 * thickness * clamp(d - 7.0, 0.0, 70.0)));
}

// Fog and clouds from the eye to p: colour, share that they hide. front: distance to where they begin (m).
vec4 air_layers(vec3 eye, vec3 p, out float front) {
	vec3 to = p - eye;
	float d = max(length(to), 1e-3);
	vec2 e1 = eye.xz - air_eyes.xy;
	vec2 e2 = eye.xz - air_eyes.zw;
	vec4 mine = dot(e1, e1) <= dot(e2, e2) ? air_player_1 : air_player_2;
	float path = max(d - mine.w, 0.0);  // in the open
	vec3 dir = to / d;
	float slope = abs(dir.y) < 1e-4 ? 1e-4 : dir.y;
	front = d;
	float fog = 0.0;
	float cloud = 0.0;
	vec3 sent_on = vec3(0.0);
	if (fog_bank.x > 0.0) {
		float gap = fog_bank.y - eye.y;
		float reach = gap / slope;  // where the line of sight goes through the top
		reach = reach > 0.0 ? min(reach, d) : d;
		vec2 place = (eye + dir * reach).xz + shadow_frame.xy + air_drift.xy;
		float level = log2(max(reach * 2e-4 / sqrt(abs(slope) + 0.01), 1.0));
		float wave = billow(place, level);
		float top = fog_bank.y + (wave - 0.5) * fog_bank.w * smoothstep(4.0, 90.0, abs(gap));
		fog = path * fog_bank.x * (1.0 - layer_mean(eye.y, p.y, top - fog_bank.z, top));
		if (fog > 0.001) {
			front = gap < 0.0 ? reach : 0.0;
			float under_top = max(top - eye.y - dir.y * min(front + 1.0 / fog_bank.x, d), 0.0);  // of what one sees of it
			float facing = max(sun_direction.y, 0.0);
			if (gap < 0.0) {  // seen from above: rolls lit from one side
				vec2 e = vec2(38.0 * exp2(level * 0.5), 0.0);
				vec2 tilt = vec2(wave - billow(place + e.xy, level), wave - billow(place + e.yx, level)) * 120.0 / e.x;
				facing = mix(facing, max(dot(normalize(vec3(tilt.x, 1.0, tilt.y)), sun_direction), 0.0), 0.6) * mix(0.62, 1.20, wave);
			}
			float bright = exp(-under_top * 0.016);
			float ahead = pow(max(dot(dir, sun_direction), 0.0), 10.0);
			sent_on = fog * (fog_sky.rgb * mix(0.66, 1.0, exp(-under_top * 0.006)) + fog_sun.rgb * (facing * mix(0.32, 0.95, bright) + 0.55 * ahead * bright));
		}
	}
	if (cloud_bank.x > 0.0) {
		float rags = billow((p.xz + shadow_frame.xy) * 1.7 + air_drift.zw * 1500.0, 1.0) - 0.5;
		float base = cloud_bank.y + rags * cloud_bank.w * smoothstep(0.0, 150.0, abs(cloud_bank.y - eye.y));
		cloud = path * cloud_bank.x * layer_mean(eye.y, p.y, base, base + cloud_bank.z);
		if (cloud > 0.001) {
			front = min(front, eye.y < base ? (dir.y > 0.0 ? (base - eye.y) / slope : d) : 0.0);
			// a mountain vanishes into the very cloud that one sees beside it; from inside, there is only one grey
			float beneath = smoothstep(0.0, 160.0, cloud_bank.y - eye.y);
			sent_on += cloud * cloud_seen(max(dir.y, 0.0), beneath > 0.0 ? mix(0.46, cloud_folds(dir), beneath) : 0.46);
		}
	}
	front = clamp(front, 0.0, d);
	float hides = 1.0 - exp(-fog - cloud);
	float around = fog_bank.x * (1.0 - layer_mean(eye.y, eye.y, fog_bank.y - fog_bank.z, fog_bank.y)) + cloud_bank.x * layer_mean(eye.y, eye.y, cloud_bank.y, cloud_bank.y + cloud_bank.z);
	return vec4(sent_on / max(fog + cloud, 1e-5) + beam_seen(dir, mine.xyz, path, around) / max(hides, 0.02), hides);
}

// All that the air puts in front of p: colour, share that it hides.
vec4 air_between(vec3 eye, vec3 p) {
	float d = distance(eye, p);
	vec3 hazy = air_haze.rgb;
	if (max(air_glare.r, air_glare.g) > 1e-4) {
		hazy += air_glare.rgb * pow(max(dot((p - eye) / max(d, 1e-3), sun_direction), 0.0), 8.0);
	}
	if (fog_bank.x + cloud_bank.x <= 0.0) {
		return vec4(hazy, 1.0 - exp(-d * air_haze.a));
	}
	float front;
	vec4 thick = air_layers(eye, p, front);
	float before = exp(-front * air_haze.a);
	float behind = exp(-(d - front) * air_haze.a);
	// from the thing to the eye: haze, fog, haze
	float left = behind * (1.0 - thick.a) * before;
	vec3 sent = (hazy * (1.0 - behind) * (1.0 - thick.a) + thick.rgb * thick.a) * before + hazy * (1.0 - before);
	return vec4(sent / max(1.0 - left, 1e-5), 1.0 - left);
}

// Share of the sunlight that goes through the fog down to p.
float air_sunlight(vec3 p) {
	return fog_bank.x > 0.0 && p.y < fog_bank.y ? exp(-0.45 * fog_bank.x * layer_filled(fog_bank.y - p.y, 0.0, fog_bank.z) / max(sun_direction.y, 0.2)) : 1.0;
}
#endif
