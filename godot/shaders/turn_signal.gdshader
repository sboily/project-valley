shader_type spatial;
// Turn signals that the model lacks. Either a second drawing on top of the bodywork (Car Concept, with its red light
// bar), or a small separate lamp (old truck).
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/turn_signal.gdshaderinc"
#include "res://shaders/dents.gdshaderinc"
uniform float side = 0.0;  // separate lamp: 1 left, -1 right
uniform mat4 part = mat4(1.0);  // from the part to the car
uniform float whole = 0.0;  // 1: the whole part is a turn signal
uniform vec4 bar = vec4(0.0);  // red lights: from which offset to which offset, height, half thickness
uniform float lights = 0.0;
uniform float stop = 0.0;
varying vec3 local_pos;

void vertex() {
	local_pos = (part * vec4(VERTEX, 1.0)).xyz;
	DENT(VERTEX, NORMAL);
	VERTEX += NORMAL * (side == 0.0 ? 0.002 : 0.0);
}

void fragment() {
	float orange = side == 0.0 && whole == 0.0 ? added_lamp(local_pos) : 1.0;
	float red = local_pos.z < -0.8 && bar.w > 0.0 && abs(local_pos.x) > bar.x && abs(local_pos.x) < bar.y ? step(abs(local_pos.y - bar.z), bar.w) : 0.0;
	if (max(orange, red) < 0.5) {
		discard;
	}
	ALBEDO = orange > 0.5 ? vec3(0.30, 0.085, 0.006) : vec3(0.16, 0.004, 0.004);
	ROUGHNESS = 0.18;
	SPECULAR = 0.5;
	EMISSION = orange > 0.5 ? ORANGE * 7.0 * (side == 0.0 ? on_side(local_pos.x) : on_side(side)) : vec3(1.0, 0.025, 0.02) * (0.10 + 0.8 * lights + 5.0 * stop);
	LIGHT_BY_SUN((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, SPECULAR);
}
