shader_type spatial;
render_mode skip_vertex_transform, cull_disabled, diffuse_burley;
// Tree (or shrub) photographed from several angles: a single panel, turned towards the camera, shows the right view.
#define BACKLIT
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/season.gdshaderinc"
#include "res://shaders/wet.gdshaderinc"
#include "res://shaders/under_car.gdshaderinc"
uniform sampler2D foliage : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normals : filter_linear_mipmap_anisotropic, repeat_disable;
global uniform float tree_range;
global uniform float shadow_range;  // shadows stop at this distance from the camera (m)
uniform float proportions[10];  // cell width / tree height
uniform vec2 cells = vec2(16.0, 8.0);  // angles, species
uniform float kinds = 8.0;  // species that the instances count
uniform float first_broadleaf = 5.0;  // the species before it keep their leaves
uniform vec2 size = vec2(8192.0);
uniform float transparency = 0.9;  // light coming through the foliage against the light
uniform float bush = 0.0;  // 1: shrubs and heath
uniform float first_wild = 100.0;  // clumps of flowers: from this one on, those of the meadows, most of them gone in autumn
uniform float share = 1.0;  // range, as a share of the trees' range

varying flat float view_index;
varying flat float crowd;  // 1: a shrub very close to a car
varying flat float species;
varying flat vec3 tint;
varying vec2 cell_uv;
varying flat vec3 right;
varying flat vec3 toward;
varying flat float radius;
varying flat vec4 russet;  // autumn colour and share of the foliage that has taken it
varying flat float sparse;
varying flat float rime;  // snow on the branches

void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz;
	float h = length(MODEL_MATRIX[1].xyz);
	float l = length(MODEL_MATRIX[0].xyz);
	species = floor(COLOR.a * kinds);
	crowd = 0.0;
	if (bush > 0.5) {  // flattened by the car that drives over it
		float gap = car_gap(base);
		crowd = step(gap, 3.0);
		h *= mix(0.15, 1.0, smoothstep(-0.2, 0.5, gap));
	}
	tint = COLOR.rgb * 1.3;
	rime = 0.0;
	if (snow_cover.x > 0.0) {  // winter sheet: bare broadleaved trees instead of the others, bare larches on rows 8 and 9
		vec2 q = floor(mod(base.xz, 512.0) * 8.0);
		float a1 = randomness(q);
		bool larch = bush < 0.5 && species < 3.0 && fract(COLOR.a * kinds) > 0.65;
		if (larch) {
			species = a1 < 0.5 ? 8.0 : 9.0;
		}
		if (larch || species > first_broadleaf - 0.5 || bush > 0.5) {
			tint = vec3(0.66, 0.70, 0.71) * mix(0.75, 1.25, fract(a1 * 7.3));
		} else {
			tint = mix(tint, vec3(dot(tint, vec3(0.3, 0.6, 0.1))), 0.7) * vec3(0.66, 0.62, 0.72);  // firs and pines, dark and dull
		}
		rime = smoothstep(0.10, 0.95, snow_coat(base.y) + (a1 - 0.5) * 0.35) * (larch || species > first_broadleaf - 0.5 ? mix(0.35, 0.95, fract(a1 * 3.7)) : 1.0);
		h *= mix(1.0, 0.72, bush * clamp(snow_coat(base.y), 0.0, 1.0));  // half buried
	}
	russet = vec4(0.0);
	sparse = 0.0;
	if (autumn > 0.0 && !IN_SHADOW_PASS) {
		vec2 q = floor(mod(base.xz, 512.0) * 8.0);
		float a1 = randomness(q);
		float a2 = randomness(q + 41.0);
		float group = 0.5 + 0.5 * sin(base.x * TAU / 128.0 + 2.0 * sin(base.z * TAU / 64.0)) * sin(base.z * TAU / 128.0 + 1.3);
		float cold = smoothstep(250.0, 1100.0, base.y);  // autumn comes down from the summits: at the bottom it has hardly begun
		if (first_wild < 99.0) {
			russet = vec4(0.62, 0.50, 0.20, 0.6 * a2);
			h *= species > first_wild - 0.5 ? step(0.75, a1) : 1.0;
		} else if (bush > 0.5) {
			russet = vec4(leaf_color(mix(0.25, 1.0, a1 * 0.7 + 0.3 * cold)), mix(0.45, 0.95, cold) * step(a2, 0.85));
		} else if (species > first_broadleaf - 0.5) {
			russet = vec4(leaf_color(clamp(a1 * 0.75 + group * 0.35 - 0.05, 0.0, 1.0)), mix(mix(0.35, 0.95, a2), 1.0, cold));
			sparse = step(0.62, a2 * 0.8 + cold * 0.25) * (0.35 + 0.65 * a1);
		} else if (fract(COLOR.a * kinds) > 0.65) {
			russet = vec4(larch_color(clamp(a1 * 0.7 + group * 0.3, 0.0, 1.0)) * mix(vec3(0.8, 1.0, 1.0), vec3(1.0), cold), mix(0.55, 1.0, smoothstep(900.0, 1500.0, base.y + a2 * 300.0)));
		} else {
			tint *= mix(vec3(1.0), vec3(0.78, 0.74, 0.80), autumn);  // firs and pines, of a darker green
		}
		russet.a *= autumn;
		tint = mix(tint, vec3(dot(tint, vec3(0.35, 0.45, 0.2))) * 1.12, russet.a);
	}
	if (IN_SHADOW_PASS) {  // tree too far away for its shadow to show, even stretched by a low sun: it is not drawn
		float shadow = h * min(length(sun_direction.xz) / max(sun_direction.y, 0.02), 12.0);
		if (distance(MAIN_CAM_INV_VIEW_MATRIX[3].xz, base.xz) > shadow_range + shadow + 10.0) {
			h = 0.0;
			l = 0.0;
		}
	}
	vec2 d = CAMERA_POSITION_WORLD.xz - base.xz;
	d = dot(d, d) < 0.0001 ? vec2(0.0, 1.0) : normalize(d);
	toward = vec3(d.x, 0.0, d.y);
	right = vec3(d.y, 0.0, -d.x);
	float angle = atan(-d.y, d.x) + atan(MODEL_MATRIX[0].z, MODEL_MATRIX[0].x);
	view_index = fract(angle / TAU) * cells.x;
	float p = proportions[int(species)];
	// at the end of the range, each tree rises from the ground little by little instead of popping up
	float far = distance(CAMERA_POSITION_WORLD.xz, base.xz) / max(tree_range * share, 1.0) + fract(base.x * 0.37 + base.z * 0.71) * 0.08;
	float came = 1.0 - smoothstep(0.86, 1.0, far);
	h *= came;
	l *= mix(0.6, 1.0, came) * step(0.001, came);
	radius = 0.4 * p * l;
	float high = min(1.0, 0.52 / p);  // the empty space above wide trees is cut off
	float wind = sin(TIME * 0.9 + base.x * 0.13 + base.z * 0.21) * 0.006 * h * VERTEX.y * VERTEX.y;
	vec3 w = base + right * (VERTEX.x * p * l + wind) + vec3(0.0, VERTEX.y * high * 2.0 * p * h, 0.0);
	cell_uv = vec2(VERTEX.x + 0.5, 1.0 - VERTEX.y * high);
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(toward, 0.0)).xyz;
}

void fragment() {
	if (crowd > 0.5 && in_car((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz)) {
		discard;
	}
	// dithered blend between the two neighbouring views
	float t = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	float f = fract(view_index);
	float v = mod(floor(view_index) + (smoothstep(0.42, 0.58, f) > t ? 1.0 : 0.0), cells.x);
	vec2 uv = vec2((v + clamp(cell_uv.x, 0.004, 0.996)) / cells.x, (species + clamp(cell_uv.y, 0.003, 0.998)) / cells.y);
	vec2 dx = dFdx(cell_uv) / cells;
	vec2 dy = dFdy(cell_uv) / cells;
	vec4 c = textureGrad(foliage, uv, dx, dy);
	vec3 n = textureGrad(normals, uv, dx, dy).xyz * 2.0 - 1.0;
	float dist = length(VERTEX);
	float snow = 0.0;
	if (snow_cover.x > 0.0) {  // the blue of the winter normals tells where snow settles
		snow = n.z * 0.5 + 0.5;
		n.z = sqrt(max(1.0 - dot(n.xy, n.xy), 0.0));
		snow = species < first_broadleaf - 0.5 && bush < 0.5 ? smoothstep(0.92 - 0.62 * rime, 1.10 - 0.50 * rime, snow) * step(0.01, rime) : snow * rime;
	}
	if (russet.a > 0.0) {  // never for shadows
		float leaf = smoothstep(0.02, 0.16, (2.0 * c.g - c.r - c.b) / (c.r + c.g + c.b + 0.001));  // the bark keeps its colour
		float l = dot(c.rgb, vec3(0.3, 0.6, 0.1)) / 0.078;
		c.rgb = mix(c.rgb, russet.rgb * 0.54 * l, russet.a * leaf);
		c.a *= 1.0 - 0.42 * sparse * leaf * smoothstep(1.0, 0.45, l);  // the inner leaves have fallen
	}
	ALPHA = c.a * (1.0 + min(dist * 0.004, 0.9));  // makes up for the thinning of the foliage far away
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = uv * size;
	ALBEDO = mix(c.rgb * tint * 1.45, WHITE, snow);
	NORMAL = normalize((VIEW_MATRIX * vec4(right * n.x + vec3(0.0, n.y, 0.0) + toward * n.z, 0.0)).xyz);
	// the shadow panel faces the sun and would cut the tree in two: the shadow is received one radius closer to the
	// sun
	LIGHT_VERTEX = VERTEX + (VIEW_MATRIX * vec4(sun_direction, 0.0)).xyz * radius * (0.55 + 0.6 * n.z);
	ROUGHNESS = 0.8;
	SPECULAR = 0.25;
	BACKLIGHT = c.rgb * tint * transparency * (1.0 - snow) * (1.0 - 0.6 * snow_cover.x) + 0.25 * snow * WHITE;
	vec3 here = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	SOAK(here, 0.82, 0.7)
	LIGHT_BY_SUN(here, SPECULAR);
}
