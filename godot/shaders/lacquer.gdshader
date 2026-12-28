shader_type spatial;
// Painted metal, plastic, smooth materials: the colour comes from the vertices (linear).
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/snow.gdshaderinc"
#include "res://shaders/wet.gdshaderinc"

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.38;
	SPECULAR = 0.5;
	vec3 n = NORMAL;
	vec3 here = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	SOAK(here, 0.9, 0.45)
	COVER_WITH_SNOW(here, n)
	LIGHT_BY_SUN(here, SPECULAR);
}
