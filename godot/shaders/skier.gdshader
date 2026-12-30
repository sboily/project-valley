shader_type spatial;
render_mode cull_disabled;
// A skier, or a snowboarder, who goes down a route in turns. The graphics card moves them all: the borders of the routes
// are in one picture. See src/world/ski_runs/skiers.gd.
// INSTANCE_CUSTOM: place at the start (0 to 1); speed (m/s); a number of their own (0 to 1); from which crowd on they are
// there. COLOR: square root of the colour, and which one is to be chosen here; UV: metal, roughness; UV2: limb, height
// of its joint (m).
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/from_afar.gdshaderinc"
#include "res://shaders/ski_clothes.gdshaderinc"
uniform sampler2D borders : filter_nearest, repeat_disable;  // two texels per point: left border; right border, and height of the hump between them (m)
uniform float pace = 6.0;  // between two points (m)
uniform float clock = 0.0;  // s
uniform float crowd = 0.0;  // 0 to 1
uniform float furthest = 1e5;  // this shape is not shown further away than this (m)
instance uniform float nearest = 0.0;  // nor nearer than this (m)
instance uniform int first = 0;  // point of this route in the picture
instance uniform int points = 2;
instance uniform float stride = 0.0;  // 1: cross-country skis
const float WIDEST = 4.5;  // of the turns, on each side (m)
const float LEANING = 0.6;  // at most (rad)
const float FADING = 2.0;  // points of a route over which they appear, then disappear
const float BOARDERS = 0.14;  // share of the snowboards
const float AROUND = 0.1;  // points of a route, to know where they are heading
const float STEP = 1.7;  // of a cross-country skier (m)

vec4 border(int k, int side) {
	k = (first + clamp(k, 0, points - 1)) * 2 + side;
	int wide = textureSize(borders, 0).x;
	return texelFetch(borders, ivec2(k % wide, k / wide), 0);
}

// lane: usual place on the run, from -1 to 1; wave: in the turns, from -1 to 1, to the right.
vec3 place(float along, float lane, float wave, out float turn) {
	int k = int(floor(along));
	vec4 left = mix(border(k, 0), border(k + 1, 0), along - float(k));
	vec4 right = mix(border(k, 1), border(k + 1, 1), along - float(k));
	float half_width = max(distance(left.xz, right.xz) * 0.5, 0.5);
	turn = min(half_width * 0.6, WIDEST) * (1.0 - 0.75 * stride);
	float share = 0.5 + 0.5 * (lane * (half_width - turn) + turn * wave) / half_width;
	return mix(left.xyz, right.xyz, share) + vec3(0.0, right.w * 4.0 * share * (1.0 - share), 0.0);
}

mat3 around_x(float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, c, s), vec3(0.0, -s, c));
}

void vertex() {
	float seed = INSTANCE_CUSTOM.z;
	float speed = INSTANCE_CUSTOM.y;
	float last = float(points - 1);
	float along = mod(INSTANCE_CUSTOM.x * last + clock * speed / pace, last);
	float lane = own(seed, 1.0) * 1.8 - 0.9;
	// from one turn to the right to the next one (rad per point)
	float bends = TAU * pace / ((7.0 + 3.4 * speed) * (0.8 + 0.5 * own(seed, 2.0)));
	float phase = along * bends + seed * TAU;
	float turn;
	vec3 here = place(along, lane, sin(phase), turn);
	float distance_to_eye = distance((MODEL_MATRIX * vec4(here, 1.0)).xyz, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	bool boarder = own(seed, 3.0) < BOARDERS && stride == 0.0;
	int limb = int(round(UV2.x));
	bool shown = INSTANCE_CUSTOM.w < crowd && distance_to_eye >= nearest && distance_to_eye < furthest;
	DRESS(seed);
	if (shown && limb != (boarder ? 5 : 6)) {
		vec3 before = place(along - AROUND, lane, sin(phase - AROUND * bends), turn);
		vec3 after = place(along + AROUND, lane, sin(phase + AROUND * bends), turn);
		vec3 ahead = normalize(after - before + vec3(1e-5, 0.0, 0.0));
		vec3 left = normalize(cross(vec3(0.0, 1.0, 0.0), ahead));
		vec3 up = cross(ahead, left);
		// the body leans towards the inside of the turn
		float pull = turn * pow(bends * speed / pace, 2.0) * sin(phase);
		float leaning = clamp(atan(pull / 9.8), -LEANING, LEANING) * (1.0 - stride);
		vec3 tilted = up * cos(leaning) + left * sin(leaning);
		mat3 body = mat3(cross(tilted, ahead), tilted, ahead);
		vec3 part = VERTEX;
		vec3 outwards = NORMAL;
		if (stride > 0.0 && limb != 0 && abs(limb) < 3) {  // arms and legs swing in turn
			float swing = sin(along * pace / STEP * PI + seed * TAU) * (limb == 1 || limb == -2 ? 1.0 : -1.0) * (abs(limb) == 1 ? 0.75 : 0.4);
			mat3 swung = around_x(swing);
			part = swung * (part - vec3(0.0, UV2.y, 0.0)) + vec3(0.0, UV2.y, 0.0);
			outwards = swung * outwards;
		} else if (stride == 0.0) {  // up between two turns, down in the middle of them
			part.y *= 1.0 + 0.05 * cos(2.0 * phase) * smoothstep(0.3, 0.9, part.y);
		}
		if (boarder && limb != 6) {  // sideways
			part = vec3(part.z, part.y, -part.x);
			outwards = vec3(outwards.z, outwards.y, -outwards.x);
		}
		float size = smoothstep(0.0, FADING, along) * smoothstep(last, last - FADING, along) * (0.9 + 0.16 * own(seed, 4.0));
		size *= ENLARGED((MODELVIEW_MATRIX * vec4(here, 1.0)).xyz, 1.7, 6.0, 2.8);
		VERTEX = here + body * part * size;
		NORMAL = body * outwards;
	} else {
		VERTEX = here;
	}
}

void fragment() {
	ALBEDO = CLOTHES(COLOR);
	METALLIC = UV.x;
	ROUGHNESS = UV.y;
	SPECULAR = 0.4;
	LIGHT_BY_SUN((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, SPECULAR);
}
