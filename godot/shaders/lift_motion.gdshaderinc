// How a cable carries what hangs from it. The graphics card moves everything: the way of each cable is a run of points in
// one picture.
#include "res://shaders/from_afar.gdshaderinc"
uniform sampler2D ways : filter_nearest, repeat_disable;  // x, y, z of each point (m)
uniform float pace = 4.0;  // between two points (m)
instance uniform int first = 0;  // point of this lift in the picture
instance uniform int points = 1;
instance uniform float travelled = 0.0;  // by the cable (m)
const float SWING = 0.03;  // (rad)

vec3 point(int k) {
	k = first + k % points;
	int wide = textureSize(ways, 0).x;
	return texelFetch(ways, ivec2(k % wide, k / wide), 0).xyz;
}

// Place on the loop (points) of what started at this share of it.
float place_on_loop(float start) {
	return mod(start * float(points) + travelled / pace, float(points));
}

// Brings a vertex and its normal from under the origin to under the cable. view: MODELVIEW_MATRIX; pixel: size of one, one
// metre away from the eye (m), or 0 in the shadows.
void hang(float start, mat4 view, float pixel, inout vec3 vertex, inout vec3 normal) {
	float along = place_on_loop(start);
	int k = int(along);
	float share = along - float(k);
	vec3 before = point(k);
	vec3 after = point(k + 1);
	vec3 later = point(k + 2);
	vec2 ahead = normalize(mix(after.xz - before.xz, later.xz - after.xz, share));
	float swing = SWING * sin(travelled * 0.16 + start * 400.0);
	mat3 turned = mat3(vec3(ahead.y, 0.0, -ahead.x), vec3(0.0, 1.0, 0.0), vec3(ahead.x, 0.0, ahead.y));
	mat3 swung = mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, cos(swing), sin(swing)), vec3(0.0, -sin(swing), cos(swing)));
	vec3 cable = mix(before, after, share);
	float larger = clamp(length((view * vec4(cable, 1.0)).xyz) * pixel * 2.0, 1.0, 2.8);
	vertex = cable + turned * (swung * vertex) * larger;
	normal = turned * (swung * normal);
}
