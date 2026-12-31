// The filler flap of a player's car, on both sides: its seam, and the hole that it leaves in the bodywork while it is open.
// The values come from src/fuel/fuel_flap.gd, in the axes of the car (m).
uniform vec4 flap = vec4(0.0);  // height, place along the car, half size (0: none), offset beyond which the metal is cut
uniform vec2 flap_open = vec2(0.0);  // 1: the left door, the right door no longer fills its hole

const float FLAP_CORNER = 0.02;  // radius
const float FLAP_SEAM = 0.0016;  // half its width

// How dark the seam is here, 0 to 1. cut: this place is in the hole.
float flap_seam(vec3 p, out bool cut) {
	vec2 q = abs(p.yz - flap.xy) - flap.z + FLAP_CORNER;
	float edge = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - FLAP_CORNER;  // distance to the outline, negative inside
	float pixel = max(fwidth(edge), 0.0001);
	bool here = flap.z > 0.0 && abs(p.x) > flap.w;
	cut = here && edge < 0.0 && (p.x > 0.0 ? flap_open.x : flap_open.y) > 0.5;
	return here ? (1.0 - smoothstep(FLAP_SEAM, FLAP_SEAM + pixel, abs(edge))) * min(1.0, 3.0 * FLAP_SEAM / pixel) : 0.0;
}
