shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, depth_draw_never, cull_disabled;
// Water on the windscreen, seen from the driver's seat: drops that land, stay, run and are wiped away. Each one shows the
// road upside down, as a drop does. Nothing is kept from one picture to the next: a drop is there if it fell after the
// blade last passed (windscreen.gd).
// The picture of the scenery that Godot gives has black holes where trees, grass and distant mountains will be drawn: they come
// later, because their edges are transparent. A drop fills them with the colour of leaves.
#include "res://shaders/air.gdshaderinc"
uniform sampler2D view : hint_screen_texture, filter_linear, repeat_disable;
uniform float fallen = 0.0;  // rain received so far; a downpour gives 1 per second to a parked car
uniform float wiped[64];  // what it was when the blades last passed, along their sweep
uniform vec4 wipers[2];  // of each one: where it turns, on the drawing of the glass; angle at rest, sweep (rad)
uniform vec4 blades = vec4(0.0);  // beginning and end of each blade (m); 0: no such wiper
uniform float wet = 0.0;  // share of the drops that have not dried yet
uniform float film = 0.0;  // water running between the drops, in heavy rain
uniform float snow = 0.0;  // share of flakes
uniform float flow = 0.0;  // how far the water has run up the glass (m)
uniform float rising = 0.0;  // 1 when the wind of the drive pushes it up, -1 when it runs down
const vec3 LEAVES = vec3(0.085, 0.10, 0.06);
varying vec2 drawn;
varying vec2 place;

const float LENS = 0.13;  // how far from it a drop shows the scenery, in heights of the picture

void vertex() {
	drawn = UV;
	place = UV2;
}

vec4 random4(vec2 p) {
	vec4 q = fract(vec4(p.xyxy) * vec4(0.1031, 0.1030, 0.0973, 0.1099));
	q += dot(q, q.wzxy + 33.33);
	return fract((q.xxyz + q.yzzw) * q.zywx);
}

// The rain received when a blade last passed here; very low where none ever does. ridge: next to the edge of the swept part,
// where the water that is pushed away gathers.
float last_wiped(vec2 p, out float ridge, out float radius) {
	float last = -1e4;
	ridge = 0.0;
	radius = 0.0;
	for (int i = 0; i < 2; i++) {
		vec2 blade = i == 0 ? blades.xy : blades.zw;
		vec2 d = p - wipers[i].xy;
		float r = length(d);
		float turn = atan(d.y, d.x);
		turn = turn < -1.5 ? turn + TAU : turn;
		float a = (turn - wipers[i].z) / wipers[i].w;
		if (blade.y > 0.0 && r > blade.x && r < blade.y && a > 0.0 && a < 1.0) {
			float k = a * 63.0;
			int low = int(k);
			last = max(last, mix(wiped[low], wiped[min(low + 1, 63)], fract(k)));
			radius = r;
		} else if (blade.y > 0.0 && a > -0.03 && a < 1.03 && r > blade.x) {
			ridge = max(ridge, smoothstep(0.022, 0.0, r - blade.y) * step(blade.y, r) + smoothstep(0.03, 0.0, a - 1.0) * step(1.0, a) * step(r, blade.y));
		}
	}
	return last;
}

// One drop at most in each square of the glass, now and then replaced by another. Returns the place in the drop, from its centre
// (0) to its edge (1), then how much of the pixel it covers.
vec3 drops(vec2 p, float cell, vec2 radii, float period, float seed, float last, float pixel, out float age) {
	vec2 i = floor(p / cell);
	vec4 h = random4(i + seed);
	float pace = period * (0.4 + 1.2 * h.x);
	float turn = floor(fallen / pace + h.y);
	float born = (turn - h.y) * pace;
	age = fallen - born;
	vec4 g = random4(i.yx + seed * 3.1 + turn * 7.7);
	if (born < last || g.w > wet) {
		return vec3(0.0);
	}
	float r = mix(radii.x, radii.y, g.z * g.z * g.z) * mix(1.25, 1.0, smoothstep(0.0, 0.06, age));  // it spreads as it lands
	vec2 d = p - (i + 0.5) * cell - (g.xy - 0.5) * (cell - 2.0 * r);
	float around = atan(d.y, d.x);
	r *= 0.92 + 0.08 * sin(around * 2.0 + g.x * 40.0) + 0.05 * sin(around * 3.0 + g.y * 40.0);
	return vec3(d / r, smoothstep(r + pixel, r - pixel, length(d)));
}

// Big drops that run, each on its winding way, and leave beads behind.
vec3 runners(vec2 p, float last, float pixel, out float track) {
	const float WIDE = 0.030;
	const float LONG = 0.34;
	float column = floor(p.x / WIDE);
	vec4 h = random4(vec2(column, 91.0));
	float y = p.y - flow * (0.5 + h.x) + h.y * 9.0;
	float rank = floor(y / LONG);
	vec4 g = random4(vec2(column, rank + 300.0));
	track = 0.0;
	if (g.w > wet * 0.55 || fallen - last < 0.5 + g.z * 3.0) {
		return vec3(0.0);
	}
	float way = (column + 0.5 + (h.z - 0.5) * 0.3) * WIDE + 0.0035 * sin(p.y * 55.0 + h.w * 6.0) + 0.0025 * sin(p.y * 131.0 + h.x * 6.0);
	float r = mix(0.0022, 0.0042, g.x);
	float ahead = (y - (rank + 0.2 + 0.6 * g.y) * LONG) * (rising >= 0.0 ? 1.0 : -1.0);
	float beside = p.x - way;
	float behind = -ahead;
	track = smoothstep(r * 1.3, r * 0.7, abs(beside)) * smoothstep(0.0, r, behind) * smoothstep(0.16, 0.02, behind);
	vec2 d = vec2(beside, ahead / (ahead > 0.0 ? 1.0 : 1.7));
	vec3 head = vec3(d.x / r, d.y / r * (rising >= 0.0 ? 1.0 : -1.0), smoothstep(r + pixel, r - pixel, length(d)));
	if (head.z > 0.0) {
		return head;
	}
	float spacing = 0.0075;
	float bead = floor(p.y / spacing);
	float size = r * (0.25 + 0.35 * random4(vec2(bead, column)).x) * smoothstep(0.17, 0.05, behind) * step(r, behind);
	vec2 b = vec2(beside, p.y - (bead + 0.5) * spacing);
	return vec3(b / max(size, 1e-5), smoothstep(size + pixel, size - pixel, length(b)) * step(1e-4, size));
}

float ripple(vec2 p) {
	return cloud_puff(p * 32.0) + 0.16 * cloud_puff(p * 90.0 + 7.0);
}

void fragment() {
	float ridge;
	float radius;
	float last = last_wiped(drawn, ridge, radius);
	float since = fallen - last;
	float pixel = 0.6 * length(fwidth(place));
	float age;
	float youngest = 1e3;
	float track;
	vec3 drop = runners(place, last, pixel, track);
	vec3 big = drops(place, 0.019, vec2(0.0020, 0.0052), 9.0, 0.0, last, pixel, age);
	if (big.z > drop.z) {
		drop = big;
		youngest = age;
	}
	float lens = LENS;  // the smallest drops, hardly larger than a pixel, only blur the view
	float gathered = mix(1.0, 0.45, ridge);
	vec3 medium = drops(place + 0.37, 0.0085, vec2(0.0010, 0.0027), 6.0 * gathered, 50.0, last, pixel, age);
	if (medium.z > drop.z && track < 0.5) {
		drop = medium;
		lens = LENS * 0.6;
		youngest = age;
	}
	vec3 small = drops(place + 0.71, 0.0042, vec2(0.0005, 0.0013), 5.0 * gathered, 120.0, last, pixel, age);
	if (small.z > drop.z && track < 0.5) {
		drop = small;
		lens = LENS * 0.22;
		youngest = age;
	}
	// what the drop shows: the other side of the scenery; at its edge, hardly anything
	vec3 side = (VIEW_MATRIX * MODEL_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz;
	vec3 rise = (VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 0.8, -0.6, 0.0)).xyz;
	vec2 screen = vec2(VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, -1.0);
	float far = min(length(drop.xy), 1.0);
	vec2 aside = -(side.xy * drop.x + rise.xy * drop.y) * (0.35 + 0.65 * far * far) * lens;
	// between the drops, a film of water makes the view tremble; the blade leaves thin lines behind it
	float water = film * (1.0 - snow) * smoothstep(0.15, 1.6, since) * (1.0 - 0.8 * track);
	vec2 q = place - vec2(0.0, flow * 0.8);
	float here = ripple(q);
	vec2 slope = vec2(ripple(q + vec2(0.002, 0.0)) - here, ripple(q + vec2(0.0, 0.002)) - here);
	float lines = smoothstep(0.55, 0.9, cloud_puff(vec2(radius * 420.0, 3.0))) * exp(-max(since, 0.0) * 7.0) * step(0.001, radius) * wet;
	vec2 tremble = slope * 0.085 * water + vec2(0.0, 0.004) * lines;
	float inside = drop.z;
	vec2 shift = mix(tremble, aside, inside) * screen;
	shift.y *= shift.y > 0.0 ? 0.4 : 1.0;  // the dashboard is not in front of the glass: it hardly shows in the drops
	vec3 seen = texture(view, clamp(SCREEN_UV + shift, vec2(0.001), vec2(0.999))).rgb;
	float drawn_yet = smoothstep(0.0, 0.002, seen.r + seen.g + seen.b);
	seen = mix(fog_sky.rgb * LEAVES, seen, drawn_yet);
	vec3 color = seen * mix(1.0, (1.0 - 0.45 * far * far * far * far) * 1.04, inside);
	// a flake stays white for a while, then melts into a drop
	float flake = snow * inside * smoothstep(1.4, 0.5, youngest) * step(youngest, 100.0);
	color = mix(color, fog_sky.rgb * 0.9 + fog_sun.rgb * 0.25, flake * 0.85);
	ALBEDO = color;
	ALPHA = max(inside, max(min(water * 1.5, 1.0) * 0.9, lines * 0.8) * drawn_yet);
}
