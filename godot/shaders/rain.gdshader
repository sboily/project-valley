shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;
// Drops, or flakes where it is cold enough, each at a place of its own in a box around the camera, which wraps as the
// camera moves: they stay put in the world, and all of them are in view. After Overcast, by Alan Fischer (MIT), see
// CREDITS.md. Added here: the streaks lean with the speed of the car, headlights light them, nothing falls inside the cars.
#define OWN_LIGHT
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/snow.gdshaderinc"
#include "res://shaders/rain_floor.gdshaderinc"
#include "res://shaders/under_car.gdshaderinc"
uniform vec3 eyes[2];  // places of the players' cameras
uniform vec3 speeds[2];  // of their cars (m/s)
uniform vec3 velocity = vec3(0.0, -8.5, 0.0);  // of the drops (m/s)
uniform float fallen = 0.0;  // by the drops, since the start (m)
uniform vec3 drift = vec3(0.0);  // how far the wind has carried them (m)

const vec3 BOX = vec3(44.0, 24.0, 44.0);
const float CLOSER = 0.62;  // size of the box of the flakes: slower, there are more of them in the same space
const float BLENDING = 0.026;  // time during which the eye blends the movement of a drop (s)

varying flat float strength;
varying flat float flake;

vec4 hash(uint n) {
	uvec4 v = uvec4(n) * uvec4(1597334677u, 3812015801u, 2798796415u, 1979697957u);
	v = (v.yzwx ^ (v >> 15u)) * uvec4(2246822519u, 3266489917u, 668265263u, 374761393u);
	v ^= v >> 13u;
	return vec4(v) / 4294967295.0;
}

void vertex() {
	vec4 h = hash(uint(INSTANCE_ID) + 1u);
	vec4 g = hash(uint(INSTANCE_ID) + 0x9e3779b9u);
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	float big = g.x * g.x * g.x;  // most drops are fine, a few are big, faster and brighter
	float pace = mix(0.85, 1.25, big);
	// where it would be as a drop tells whether it is cold enough there for a flake
	flake = step(g.w, frozen(eye.y));
	vec3 fall = velocity * mix(vec3(1.0, pace, 1.0), vec3(0.8, 0.13 * pace, 0.8), flake);
	vec3 box = BOX * mix(1.0, CLOSER, flake);
	vec3 middle = eye - INV_VIEW_MATRIX[2].xyz * vec3(1.0, 0.0, 1.0) * box.x * 0.3;  // more of them ahead than behind
	vec3 p = h.xyz * box + drift * mix(1.0, 0.8, flake) - vec3(0.0, fallen * pace * mix(1.0, 0.13, flake), 0.0);
	p += flake * vec3(sin(TIME * mix(0.6, 1.4, g.y) + g.z * TAU), 0.0, cos(TIME * mix(0.5, 1.3, g.z) + g.y * TAU)) * 0.35;
	p = middle + mod(p - middle + box * 0.5, box) - box * 0.5;
	vec3 to = p - eye;
	float d = length(to);
	vec3 rel = abs(p - middle);
	strength = smoothstep(box.x * 0.5, box.x * 0.36, max(rel.x, rel.z)) * smoothstep(box.y * 0.5, box.y * 0.36, rel.y) * smoothstep(0.4, 1.4, d);
	if (strength > 0.0 && (p.y < rain_floor(p.xz) || in_car(p))) {
		strength = 0.0;
	}
	if (strength <= 0.0) {
		VERTEX = vec3(0.0);  // no area: nothing is drawn
	} else {
		vec3 speed = distance(eye, eyes[0]) <= distance(eye, eyes[1]) ? speeds[0] : speeds[1];
		vec3 seen = (fall - speed) * BLENDING;  // the way it crosses the picture
		float wide = mix(mix(0.006, 0.013, big), mix(0.024, 0.052, g.x), flake);
		float pixel = d * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);  // size of a pixel at that distance (m)
		strength *= min(wide / pixel, 1.0) * mix(mix(0.55, 1.0, big), 1.0, flake);
		strength *= mix(1.0, 0.45, smoothstep(0.0, 0.5, to.y / d) * (1.0 - flake));  // against the sky, a drop hardly shows
		wide = max(wide, pixel);
		vec3 axis = normalize(seen + vec3(0.0, -1e-4, 0.0));
		vec3 side = normalize(cross(axis, to + vec3(1e-4)));
		float size = length(seen) + wide;
		strength /= mix(1.0, sqrt(max(size / 0.25, 1.0)), 0.6);  // a longer streak is fainter
		VERTEX = (VIEW_MATRIX * vec4(p + side * VERTEX.x * wide + axis * VERTEX.y * size, 1.0)).xyz;
	}
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float streak = smoothstep(1.0, 0.5, abs(q.y)) * (1.0 - abs(q.x));
	float round_one = smoothstep(1.0, 0.25, length(q));
	ALBEDO = mix(vec3(0.86, 0.90, 0.94), vec3(0.90, 0.92, 0.95), flake);
	ALPHA = strength * mix(0.62 * streak, 0.85 * mix(streak, round_one, 0.5), flake);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);  // lit by the sky, whichever side is seen
}

// A drop sends on the light that comes from behind it as well as from in front.
void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (LIGHT_IS_DIRECTIONAL ? 0.12 : 0.22);
}
