shader_type spatial;
// What does not move in a ski lift: pylons and stations. And the snow guns.
#include "res://shaders/lift.gdshaderinc"
uniform vec3 thin = vec3(0.0);  // 1: thickened from afar in this direction
uniform float seen = 0.0;  // each one disappears further away than this; 0: never (m)

void vertex() {
	if (seen > 0.0 && distance(MODEL_MATRIX[3].xyz, MAIN_CAM_INV_VIEW_MATRIX[3].xyz) > seen) {
		VERTEX = vec3(0.0);
	}
	if (thin != vec3(0.0)) {
		vec3 here = MODELVIEW_MATRIX[3].xyz;
		VERTEX *= mix(vec3(1.0), vec3(ENLARGED(here, 0.7, 1.9, 4.0)), thin);
	}
}
