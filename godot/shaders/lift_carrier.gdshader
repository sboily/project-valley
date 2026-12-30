shader_type spatial;
// Cabins, chairs and bars that a cable carries. The graphics card moves them all: the way of each cable is a run of
// points in one picture. INSTANCE_CUSTOM.x: place of this one on the loop, from 0 to 1.
#include "res://shaders/lift.gdshaderinc"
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

void vertex() {
	float along = INSTANCE_CUSTOM.x * float(points) + travelled / pace;
	along = mod(along, float(points));
	int k = int(along);
	float share = along - float(k);
	vec3 before = point(k);
	vec3 after = point(k + 1);
	vec3 later = point(k + 2);
	vec2 ahead = normalize(mix(after.xz - before.xz, later.xz - after.xz, share));
	float swing = SWING * sin(travelled * 0.16 + INSTANCE_CUSTOM.x * 400.0);
	mat3 turned = mat3(vec3(ahead.y, 0.0, -ahead.x), vec3(0.0, 1.0, 0.0), vec3(ahead.x, 0.0, ahead.y));
	mat3 swung = mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, cos(swing), sin(swing)), vec3(0.0, -sin(swing), cos(swing)));
	vec3 cable = mix(before, after, share);
	float larger = ENLARGED((MODELVIEW_MATRIX * vec4(cable, 1.0)).xyz, 2.0, 4.0, 2.8);
	VERTEX = cable + turned * (swung * VERTEX) * larger;
	NORMAL = turned * (swung * NORMAL);
}
