shader_type spatial;
// Cabins, chairs and bars that a cable carries. INSTANCE_CUSTOM.x: place of this one on the loop, from 0 to 1.
#include "res://shaders/lift.gdshaderinc"
#include "res://shaders/lift_motion.gdshaderinc"

void vertex() {
	hang(INSTANCE_CUSTOM.x, MODELVIEW_MATRIX, PIXEL_AT_ONE_METRE, VERTEX, NORMAL);
}
