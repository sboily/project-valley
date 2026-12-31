shader_type spatial;
// Cabins, chairs and bars that a cable carries. INSTANCE_CUSTOM.x: place of this one on the loop, from 0 to 1.
#include "res://shaders/lift.gdshaderinc"
#include "res://shaders/lift_motion.gdshaderinc"
const float IN_SHADE = 0.85;  // above the snow, the eye takes what is far away for a dark dot, whatever its colour

void vertex() {
	float afar = hang(INSTANCE_CUSTOM.x, MODELVIEW_MATRIX, PIXEL_AT_ONE_METRE, VERTEX, NORMAL);
	float darker = IN_SHADE * afar * clamp(snow_coat((MODEL_MATRIX * vec4(VERTEX, 1.0)).y), 0.0, 1.0) * COLOR.a;
	COLOR = mix(COLOR, vec4(0.2, 0.2, 0.22, 0.0), darker);
}
