// From the driver's seat, the cockpit drawn by the workshop (blender/cockpits.py) replaces the model's own: the original roof,
// pillars, windows, trim and mirrors are no longer drawn. With two players, only in that player's view: "indoor" is
// their layer, see camera.gd; the shadow, however, is always that of the cockpit.
uniform int indoor = 0;
#define CLEAR_SLOT(P, LINING) if (indoor != 0 && (IN_SHADOW_PASS || (CAMERA_VISIBLE_LAYERS & uint(indoor)) != 0u) && hidden(P, LINING)) { discard; }
uniform vec4 cabin = vec4(0.9, 0.92, 1.02, 2.2);  // waistline of the doors, bottom of the windscreen (height, place), slope of the windscreen (z per metre of height)
uniform vec4 body = vec4(0.8, 0.9, -1.5, 0.15);  // half width, front and rear of the cockpit, floor

bool hidden(vec3 p, bool lining) {
	float corner = smoothstep(body.x * 0.70, body.x * 0.80, abs(p.x)) * step(abs(p.x), body.x);  // foot of the pillars
	bool high = p.y > mix(cabin.x, cabin.y - 0.02, smoothstep(cabin.z - 0.3, cabin.z - 0.05, p.z) * (1.0 - corner)) + 0.032 * smoothstep(cabin.z - 0.02, cabin.z + 0.04, p.z) && p.z < cabin.z + 0.05 - max(p.y - cabin.y, 0.0) * cabin.w + 0.10 && p.z > body.z;
	bool flank = abs(p.x) > body.x && p.y > cabin.x - 0.06 && p.z < cabin.z && p.z > 0.2;  // mirrors
	bool core = lining && abs(p.x) < body.x && p.y > body.w && p.z < body.y && p.z > body.z;
	bool foot = lining && p.y > cabin.x - 0.08 && p.z < cabin.z + 0.16 && p.z > 0.0;  // wipers and bottom of the windscreen
	bool lug = lining && abs(p.x) > body.x * 0.94 && p.y > cabin.x - 0.20 && p.z < cabin.z + 0.05 && p.z > 0.2;  // brackets of the mirrors
	return high || flank || core || foot || lug;
}
