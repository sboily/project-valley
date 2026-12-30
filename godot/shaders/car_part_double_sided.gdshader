shader_type spatial;
render_mode cull_disabled;
// Like car_part.gdshader, for parts visible from both sides.
#define DOUBLE_SIDED
#define DENTED
#include "res://shaders/plain.gdshaderinc"
