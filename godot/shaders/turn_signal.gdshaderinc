// Turn signals: the lamp is a rounded shape laid on the bodywork, at the front and rear, in addition to those painted
// in the lamp picture. Switched on by car_body.gd.
uniform vec2 blinking = vec2(0.0);  // left, right
uniform vec4 front_signal = vec4(0.0);  // centre (offset from the middle, height) and half dimensions (m); 0: no added lamp
uniform vec4 rear_signal = vec4(0.0);
const vec3 ORANGE = vec3(1.0, 0.30, 0.012);

float added_lamp(vec3 p) {
	vec4 l = p.z > 0.0 ? front_signal : rear_signal;
	vec2 d = (vec2(abs(p.x), p.y) - l.xy) / max(l.zw, vec2(1e-4));
	d *= d;
	return l.z > 0.0 && abs(p.z) > 0.8 ? 1.0 - smoothstep(0.75, 1.0, dot(d, d)) : 0.0;
}

float on_side(float x) {
	return x > 0.0 ? blinking.x : blinking.y;
}
