shader_type spatial;
render_mode skip_vertex_transform, cull_disabled;
// Tuft: four strips of grass, scattered and leaning a little (never crossed like a star), each with its own picture:
// short, medium, tall grass, grass in ear, yellow flowers, mixed flowers, large leaves, dry grass.
#define BACKLIT
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/season.gdshaderinc"
#include "res://shaders/wet.gdshaderinc"
#include "res://shaders/terrain.gdshaderinc"
#include "res://shaders/under_car.gdshaderinc"
uniform sampler2D grasses : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D photo : source_color, filter_linear_mipmap, repeat_disable;
uniform float brightness = 0.6;
global uniform float grass_range;

varying flat vec3 ground;
varying flat vec2 corner;
const float AVERAGE = 0.10;  // average lightness of the blades on the sheet ("workshop textures")
varying flat float glare;
varying flat float crowd;  // 1: a car is very close
varying flat float mount;  // height of the grass in the strip, without the blades that stick out

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	vec3 tile = NODE_POSITION_WORLD;
	vec2 q = vec2(foot.x - tile.x, tile.z - foot.z);  // position in the tile (east, north)
	float high = MODEL_MATRIX[1].y;
	float h = hash(floor(q * 16.0));
	float h2 = fract(h * 57.31 + UV2.x * 0.377);
	float wide_scale = noise(foot.xz / 16.0, 32.0);
	float mean = noise(foot.xz / 2.0, 256.0);
	float alpine = mountain(foot.y);
	vec3 ph = correct(textureLod(photo, vec2((q.x + 32.0) / 576.0, 1.0 - (q.y + 32.0) / 576.0), blur_level(photo)).rgb, brightness);
	float green = greenness(ph, wide_scale);
	if (autumn + snow_cover.x > 0.0) {
		ph = turn_russet(ph, ph, foot, cover(foot), wide_scale);
	}
	ground = lawn(ph, wide_scale, mean, dryness(foot.y), max(mix(0.25, 0.9, smoothstep(0.75, 1.15, high)), 1.3 * (1.0 - green)));  // on grey ground, the tuft keeps a grass green

	// picture of the strip: by height, then patches of flowers
	float flowers = smoothstep(0.52, 0.72, noise(foot.xz / 8.0 + 31.0, 64.0)) * mix(0.45, 1.0, alpine) * (1.0 - autumn) * (1.0 - snow_cover.x);
	float v = h2 < 0.62 ? 0.0 : 1.0;
	if (high > 1.0) {
		v = h2 < 0.5 ? 2.0 : (h2 < 0.85 ? 3.0 : 6.0);
	} else if (fract(h2 * 7.7) < flowers * 0.6) {
		v = noise(foot.xz / 32.0, 16.0) + (h2 - 0.5) * 0.6 > 0.5 ? 4.0 : 5.0;
	} else if (green < 0.3 || h2 < autumn * 0.45 + snow_cover.x * 0.6) {
		v = 7.0;
	} else if (h2 > 0.9 && alpine < 0.5) {
		v = 6.0;
	}
	corner = vec2(mod(v, 2.0), floor(v * 0.5));
	mount = v == 2.0 || v == 3.0 ? 0.5 : 0.24;
	glare = mix(0.8, 1.2, h2);

	float d = distance(CAMERA_POSITION_WORLD, foot);
	float k = 1.0 - smoothstep(grass_range * (0.35 + 0.35 * h), grass_range * (0.65 + 0.35 * h), d);
	k *= step(UV2.x, 1.5 + 6.0 * step(d, 55.0));  // far away, two strips out of four
	// seen from above, a strip is no more than a line: it fades out
	k *= 1.0 - smoothstep(0.6, 0.88, (CAMERA_POSITION_WORLD.y - foot.y) / max(d, 0.1)) * smoothstep(2.5, 6.0, d);
	k *= smoothstep(0.5, 1.3, d);  // no blade stuck to the lens
	float buried = 0.0;
	if (snow_cover.x > 0.0) {  // buried little by little: only the longest blades stick out
		float m = snow_coat(foot.y) + (0.35 * wide_scale + 0.30 * mean + 0.35 * noise(foot.xz / 64.0, 8.0) - 0.5) * 0.6;
		buried = clamp(m, 0.0, 1.0) * 0.42 + 0.10 * smoothstep(0.7, 1.3, high);  // and flattened by the frost
		k *= step(m, 0.25 + 0.75 * h2 * smoothstep(0.5, 1.3, high)) * mix(1.0, 0.85, h);
	}
	vec3 w = (MODEL_MATRIX * vec4(VERTEX * k, 1.0)).xyz;
	w.y -= buried * k;
	crowd = 0.0;
	if (car_gap(foot) < 2.0) {  // flattened by the car, then upright again about forty centimetres away from it
		crowd = 1.0;
		w.y = mix(min(w.y, foot.y + 0.09), w.y, smoothstep(0.05, 0.45, car_gap(w)));
	}
	float supple = high * VERTEX.y * VERTEX.y;
	w.xz += vec2(sin(TIME * 1.6 + foot.x * 0.6 + foot.z * 0.4), cos(TIME * 1.1 + foot.x * 0.35)) * 0.10 * supple;
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	// lit like the ground it grows on, hardly turned by the strip
	vec3 n = normalize(cross(MODEL_MATRIX[2].xyz, MODEL_MATRIX[0].xyz));
	NORMAL = normalize((VIEW_MATRIX * vec4(n + normalize(mat3(MODEL_MATRIX) * NORMAL) * 0.22, 0.0)).xyz);
}

void fragment() {
	vec3 here = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (crowd > 0.5 && in_car(here)) {
		discard;
	}
	vec4 c = texture(grasses, (corner + vec2(clamp(UV.x, 0.004, 0.996), clamp(UV.y, 0.006, 0.994))) / vec2(2.0, 4.0));
	ALPHA = c.a * (1.0 + min(length(VERTEX) * 0.012, 0.9));
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(1024.0, 512.0);
	float blade = clamp(dot(c.rgb, vec3(0.3, 0.6, 0.1)) / AVERAGE, 0.75, 2.0);
	// petals and ears keep their colour; the blades take that of the ground
	float petal = clamp(max(max(c.r - c.g * 1.15, c.b - c.g * 0.9), min(c.r, min(c.g, c.b)) - 0.3) * 8.0, 0.0, 1.0);
	float foot = 1.0 - UV.y;
	vec3 grass = mix(ground * blade, c.rgb * dot(ground, vec3(0.33)) / AVERAGE, 0.3) * mix(1.0, 1.36, smoothstep(0.0, mount, foot)) * glare;
	grass = mix(ground * 1.1, grass, smoothstep(0.0, mount * 0.5, foot));  // the foot blends into the ground
	ALBEDO = mix(grass, c.rgb * 0.8, petal);
	NORMAL = normalize((FRONT_FACING ? 1.0 : -1.0) * NORMAL);
	AO = mix(0.85, 1.0, smoothstep(0.0, mount * 0.5, foot));
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
	BACKLIGHT = ALBEDO * 0.7;
	SOAK(here, 0.86, 0.62)
	LIGHT_BY_SUN(here, SPECULAR);
}
