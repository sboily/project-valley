shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;
// Where the drops land: droplets thrown up, falling back, then again somewhere else. After Overcast, by Alan Fischer
// (MIT), see CREDITS.md. The rings on the puddles are drawn by the ground itself (wet.gdshaderinc).
#define OWN_LIGHT
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/snow.gdshaderinc"
#include "res://shaders/rain_floor.gdshaderinc"
#include "res://shaders/under_car.gdshaderinc"

const float BOX = 26.0;  // (m)
const float PERIOD = 0.55;  // between two splashes (s)
const float LIFE = 0.2;
const vec2 SIZE = vec2(0.17, 0.09);

varying float age;
varying flat float seed_value;
varying flat float strength;

vec4 hash(uint n) {
	uvec4 v = uvec4(n) * uvec4(1597334677u, 3812015801u, 2798796415u, 1979697957u);
	v = (v.yzwx ^ (v >> 15u)) * uvec4(2246822519u, 3266489917u, 668265263u, 374761393u);
	v ^= v >> 13u;
	return vec4(v) / 4294967295.0;
}

void vertex() {
	uint id = uint(INSTANCE_ID);
	float t = TIME / PERIOD + hash(id + 3u).w;
	age = fract(t) * PERIOD / LIFE;
	vec4 r = hash(id * 7919u + uint(int(mod(floor(t), 65536.0))) * 104729u + 11u);
	seed_value = r.z;
	strength = 0.0;
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	vec2 middle = eye.xz - normalize(INV_VIEW_MATRIX[2].xz + vec2(1e-5)) * 9.0;
	vec2 place = middle + mod(r.xy * BOX - middle + BOX * 0.5, BOX) - BOX * 0.5;
	vec3 p = vec3(place.x, 0.0, place.y);
	if (age < 1.0) {
		p.y = smooth_floor(place);
		vec2 rel = abs(place - middle);
		if (p.y > NO_FLOOR + 1.0 && r.w > frozen(p.y) && !in_car(p + vec3(0.0, 0.2, 0.0))) {
			strength = smoothstep(BOX * 0.5, BOX * 0.35, max(rel.x, rel.y)) * mix(0.6, 1.0, r.w);
		}
	}
	if (strength <= 0.0) {
		VERTEX = vec3(0.0);
	} else {
		float s = mix(0.7, 1.4, r.w);
		vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), eye - p + vec3(1e-4, 0.0, 0.0)));
		VERTEX = (VIEW_MATRIX * vec4(p + side * VERTEX.x * SIZE.x * s + vec3(0.0, (VERTEX.y + 0.5) * SIZE.y * s + 0.004, 0.0), 1.0)).xyz;
	}
}

void fragment() {
	vec2 q = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);  // across, then up from the ground
	float a = 0.0;
	for (int i = 0; i < 6; i++) {
		float k = fract(seed_value * 13.7 + float(i) * 0.618);
		float m = fract(seed_value * 7.3 + float(i) * 0.382);
		vec2 c = vec2(cos(k * TAU) * mix(0.4, 1.0, m) * age, mix(0.45, 1.0, k * m) * 4.0 * age * (1.0 - age));
		float size = mix(0.17, 0.08, age);
		a += smoothstep(size, 0.0, length((q - c) * vec2(1.0, SIZE.y / SIZE.x * 2.0)));
	}
	ALBEDO = vec3(0.66, 0.70, 0.74);
	ALPHA = min(a, 1.0) * strength * 0.6 * (1.0 - age * age);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);  // lit by the sky, whichever side is seen
}

void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (LIGHT_IS_DIRECTIONAL ? 0.12 : 0.22);
}
