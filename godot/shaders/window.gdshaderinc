// Windows lit at night: each one has its own draw, tint and strength; some have the television on.
global uniform vec4 windows;  // lit share of homes, of shops

vec3 interior(float a, float b, float kind) {
	float share = kind > 0.75 ? windows.y : kind > 0.25 ? 0.0 : windows.x;
	if (a >= share) {
		return vec3(0.0);
	}
	vec3 c = mix(vec3(1.0, 0.40, 0.11), vec3(1.0, 0.60, 0.28), b);
	float force = mix(0.16, 0.62, fract(b * 7.31));
	if (kind < 0.25 && fract(b * 23.7) < 0.10) {
		c = vec3(0.42, 0.62, 1.0);
		force = 0.28 + 0.10 * sin(TIME * (3.0 + b * 4.0)) * sin(TIME * 7.3 + b * 50.0);
	}
	return c * force * (kind > 0.75 ? 1.5 : 1.0);
}
