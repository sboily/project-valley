// What collisions do to the bodywork of a player's car: metal pushed in and crumpled, paint scraped off, broken headlights.
// The values come from src/damage/dents.gd. In vertex(), write DENT(VERTEX, NORMAL); in fragment(), battered tells how
// much this place has suffered (0 to 1).
uniform int dent_count = 0;
uniform vec4 dent_places[8];  // in the axes of the car (m); radius
uniform vec4 dent_pushes[8];  // how far the metal is pushed (m); depth
uniform mat4 dent_part = mat4(1.0);  // from the part to the car
uniform vec2 broken_lamps = vec2(0.0);  // 1: the left headlight, the right headlight no longer shines
varying float battered;
varying vec3 undented;  // place on the car as new (m)

const float DENT_STEP = 0.03;  // between the points that give the new slope of the surface (m)

float dent_random(vec3 cell) {
	cell = fract(cell * 0.1031);
	cell += dot(cell, cell.zyx + 31.32);
	return fract((cell.x + cell.y) * cell.z);
}

// Smooth noise in space, from 0 to 1.
float dent_noise(vec3 p) {
	vec3 cell = floor(p);
	vec3 f = p - cell;
	f *= f * (3.0 - 2.0 * f);
	vec2 o = vec2(0.0, 1.0);
	vec4 low = vec4(dent_random(cell), dent_random(cell + o.yxx), dent_random(cell + o.xyx), dent_random(cell + o.yyx));
	vec4 high = vec4(dent_random(cell + o.xxy), dent_random(cell + o.yxy), dent_random(cell + o.xyy), dent_random(cell + o.yyy));
	vec4 mixed = mix(low, high, f.z);
	vec2 line = mix(mixed.xz, mixed.yw, f.x);
	return mix(line.x, line.y, f.y);
}

// Where a point of the car is now. Dents.moved() does the same for what the graphics card does not bend.
vec3 dented(vec3 p) {
	vec3 movement = vec3(0.0);
	float wide = dent_noise(p * 5.0 + 40.0);
	float crease = abs(dent_noise(p * 9.0 + 90.0) - 0.5) * 2.0;
	for (int i = 0; i < dent_count; i++) {
		float near = 1.0 - smoothstep(0.0, dent_places[i].w, distance(p, dent_places[i].xyz));
		movement += dent_pushes[i].xyz * near * (0.5 + 0.6 * wide + 0.35 * crease);
		// what is pushed from the front or from behind folds upwards, a little further
		movement.y += abs(dent_pushes[i].z) * near * (1.0 - near) * 4.0 * smoothstep(0.55, 0.85, p.y) * (0.15 + 0.5 * crease);
	}
	return p + movement;
}

// traces: where the point was on the car, and how much it has suffered.
void dent(inout vec3 vertex, inout vec3 normal, inout vec4 traces) {
	traces = vec4(vertex, 0.0);
	if (dent_count == 0) {
		return;
	}
	mat3 turn = mat3(dent_part);
	vec3 p = (dent_part * vec4(vertex, 1.0)).xyz;
	traces.xyz = p;
	vec3 n = normalize(turn * normal);
	vec3 along = normalize(cross(n, abs(n.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
	vec3 across = cross(n, along);
	vec3 here = dented(p);
	vec3 slope = cross(dented(p + along * DENT_STEP) - here, dented(p + across * DENT_STEP) - here);
	mat3 back = inverse(turn);
	vertex += back * (here - p);
	normal = normalize(back * normalize(slope));
	for (int i = 0; i < dent_count; i++) {
		float near = 1.0 - smoothstep(0.3, 0.95, distance(p, dent_places[i].xyz) / dent_places[i].w);
		traces.w = max(traces.w, near * smoothstep(0.0, 0.24, dent_pushes[i].w));
	}
}

#define DENT(V, N) vec4 traces; dent(V, N, traces); undented = traces.xyz; battered = traces.w

// Share of the light left to a lamp at the front of the car.
float lamp_left(vec3 p) {
	return p.z > 1.0 ? 1.0 - (p.x > 0.0 ? broken_lamps.x : broken_lamps.y) : 1.0;
}
