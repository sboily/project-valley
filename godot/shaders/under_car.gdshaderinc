// What grows or piles up on the ground does not go through the players' cars: grass lies down under them, and nothing
// is drawn inside the cockpit.
// Places kept up to date by world.gd.
global uniform mat4 car_1;  // player 1: from the world to the axes of their car, on the ground under its centre (z forwards)
global uniform vec4 car_1_size;  // half width, half length
global uniform mat4 car_2;
global uniform vec4 car_2_size;

float at_edge(vec3 q, vec4 t) {
	vec2 d = abs(q.xz) - t.xy;
	return abs(q.y) > 3.5 ? 99.0 : min(max(d.x, d.y), 0.0) + length(max(d, vec2(0.0)));
}

// Distance to the edge of the nearest car (m), negative underneath.
float car_gap(vec3 p) {
	return min(at_edge((car_1 * vec4(p, 1.0)).xyz, car_1_size), at_edge((car_2 * vec4(p, 1.0)).xyz, car_2_size));
}

// True above the lower body, even when the car leans.
bool in_car(vec3 p) {
	vec3 a = (car_1 * vec4(p, 1.0)).xyz;
	vec3 b = (car_2 * vec4(p, 1.0)).xyz;
	return a.y > 0.05 && at_edge(a, car_1_size) < 0.03 || b.y > 0.05 && at_edge(b, car_2_size) < 0.03;
}
