shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled;
// A windscreen that has been hit: around each blow, cracks run away from it and others go round, like a spider's web.
// UV: place on the drawing of the glass (m), see src/cockpit/windscreen_shape.gd.
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/dents.gdshaderinc"
uniform vec4 blows[3];  // place on the drawing, reach (m); chance, different for each one; no reach: no blow
const float RAYS = 17.0;
varying vec2 drawn;

void vertex() {
	drawn = UV;
	DENT(VERTEX, NORMAL);
}

// How visible a line is, at this distance from its middle. pixel: size of a pixel on the glass (m).
float crack(float away, float half_width, float pixel) {
	float width = max(half_width, pixel * 0.7);
	return (1.0 - smoothstep(width * 0.5, width * 1.4, away)) * half_width / width;
}

// One blow: x how white the glass is, y how much it sparkles.
vec2 star(vec2 p, vec4 blow, float pixel) {
	vec2 d = p - blow.xy;
	float r = length(d);
	float reach = blow.z;
	if (reach <= 0.0 || r > reach * 1.3) {
		return vec2(0.0);
	}
	float seed_value = blow.w * 100.0;
	float turn = atan(d.y, d.x) / TAU + 0.5;
	turn += (dent_noise(vec3(d * 22.0, seed_value)) - 0.5) * 0.035 * smoothstep(0.02, 0.2, r);  // they do not run straight
	float sector = floor(turn * RAYS);
	float seen = 0.0;
	for (float k = -1.0; k <= 1.0; k += 1.0) {
		float which = mod(sector + k + RAYS, RAYS);
		float chance = dent_random(vec3(which, seed_value, 3.0));
		float middle = (sector + k + 0.2 + 0.6 * chance) / RAYS;
		float length_of_it = reach * mix(0.35, 1.25, dent_random(vec3(which, seed_value, 7.0)));
		seen = max(seen, crack(abs(turn - middle) * TAU * r, 0.0011, pixel) * (1.0 - smoothstep(length_of_it * 0.8, length_of_it, r)));
	}
	for (float ring = 1.0; ring <= 5.0; ring += 1.0) {
		float chance = dent_random(vec3(sector, ring, seed_value));
		float radius = reach * 0.13 * ring * (0.75 + 0.5 * chance) * (1.0 + 0.2 * abs(fract(turn * RAYS) - 0.5));
		seen = max(seen, crack(abs(r - radius), 0.0009, pixel) * step(0.18 * ring - 0.1, chance));
	}
	float crushed = (1.0 - smoothstep(0.012, 0.045, r)) * smoothstep(0.35, 0.65, dent_noise(vec3(d * 260.0, seed_value)));
	return vec2(max(seen, crushed), crushed);
}

void fragment() {
	float pixel = length(fwidth(drawn)) * 0.7;
	vec2 worst = vec2(0.0);
	for (int i = 0; i < 3; i++) {
		worst = max(worst, star(drawn, blows[i], pixel));
	}
	if (worst.x < 0.01) {
		discard;
	}
	ALBEDO = vec3(0.62, 0.66, 0.66);
	ROUGHNESS = 0.35;
	SPECULAR = 0.7;
	ALPHA = clamp(worst.x * 0.72 + worst.y * 0.15, 0.0, 0.85);
	LIGHT_BY_SUN((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, SPECULAR);
}
