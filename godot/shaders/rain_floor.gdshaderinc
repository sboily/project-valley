#ifndef RAIN_FLOOR
#define RAIN_FLOOR
// Where the rain stops around each player, one height per square metre, kept by rain_floor.gd.
global uniform sampler2D rain_floor_1 : filter_nearest, repeat_enable;
global uniform sampler2D rain_floor_2 : filter_nearest, repeat_enable;
global uniform vec4 rain_floor_centres;  // place of player 1's eye, then of player 2's (x, z)

const float FLOOR_SIZE = 64.0;  // (m), as in rain_floor.gd
const float NO_FLOOR = -10000.0;

// Height where the rain stops at this place; NO_FLOOR where it is not known.
float rain_floor(vec2 p) {
	vec2 a = abs(p - rain_floor_centres.xy);
	if (max(a.x, a.y) < FLOOR_SIZE * 0.5 - 1.0) {
		return textureLod(rain_floor_1, p / FLOOR_SIZE, 0.0).r;
	}
	vec2 b = abs(p - rain_floor_centres.zw);
	return max(b.x, b.y) < FLOOR_SIZE * 0.5 - 1.0 ? textureLod(rain_floor_2, p / FLOOR_SIZE, 0.0).r : NO_FLOOR;
}

// The four cells around a place: their heights, and where the place lies between them.
vec4 floors_around(vec2 p, out vec2 share) {
	vec2 c = floor(p - 0.5) + 0.5;
	share = p - c;
	return vec4(rain_floor(c), rain_floor(c + vec2(1.0, 0.0)), rain_floor(c + vec2(0.0, 1.0)), rain_floor(c + vec2(1.0, 1.0)));
}

float between(vec4 h, vec2 share) {
	return mix(mix(h.x, h.y, share.x), mix(h.z, h.w, share.x), share.y);
}

// Height where the rain stops, smoothed unless there is a step: the edge of a roof, a wall.
float smooth_floor(vec2 p) {
	vec2 share;
	vec4 h = floors_around(p, share);
	float low = min(min(h.x, h.y), min(h.z, h.w));
	float high = max(max(h.x, h.y), max(h.z, h.w));
	return high - low > 0.7 ? rain_floor(p) : between(h, share);
}

// Share of the rain that a canopy or a bridge keeps off the ground, close to a player.
float sheltered(vec3 p) {
	vec2 a = abs(p.xz - rain_floor_centres.xy);
	vec2 b = abs(p.xz - rain_floor_centres.zw);
	float d = min(max(a.x, a.y), max(b.x, b.y));
	if (d > 30.0) {
		return 0.0;
	}
	vec2 share;
	vec4 h = floors_around(p.xz, share);
	return smoothstep(0.1, 0.9, between(step(vec4(p.y + 1.8), h), share)) * smoothstep(30.0, 20.0, d);
}
#endif
