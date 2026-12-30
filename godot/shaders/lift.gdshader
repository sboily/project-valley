shader_type spatial;
// What does not move in a ski lift: pylons and stations.
#include "res://shaders/lift.gdshaderinc"
uniform vec3 thin = vec3(0.0);  // 1: thickened from afar in this direction

void vertex() {
	if (thin != vec3(0.0)) {
		vec3 here = MODELVIEW_MATRIX[3].xyz;
		VERTEX *= mix(vec3(1.0), vec3(ENLARGED(here, 0.7, 1.9, 4.0)), thin);
	}
}
