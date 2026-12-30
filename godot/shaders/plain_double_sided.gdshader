shader_type spatial;
render_mode cull_disabled;
// Like plain.gdshader, for parts visible from both sides.
#define DOUBLE_SIDED
#include "res://shaders/plain.gdshaderinc"
