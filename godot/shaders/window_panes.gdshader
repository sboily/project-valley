shader_type spatial;
// Window panes of Le Monêtier. COLOR, written by the workshop (village/): two draws specific to the window, then its kind (0
// home, 0.5 church, 1 shop).
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/window.gdshaderinc"

void fragment() {
	ALBEDO = vec3(0.022, 0.027, 0.033);
	METALLIC = 0.75;
	ROUGHNESS = 0.06;
	SPECULAR = 0.5;
	float folds = 0.86 + 0.14 * sin(UV.x * 34.0) * sin(UV.x * 11.0 + 1.0);
	EMISSION = interior(COLOR.r, COLOR.g, COLOR.b) * folds;
	LIGHT_BY_SUN((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, SPECULAR);
}
