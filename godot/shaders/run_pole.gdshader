shader_type spatial;
// Pole at the edge of a ski run. INSTANCE_CUSTOM: colour, and whether its top is orange.
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/from_afar.gdshaderinc"
uniform vec3 orange : source_color;
uniform float top = 1.35;  // where the orange begins (m)

varying float height;
varying flat vec4 paint;

void vertex() {
	paint = INSTANCE_CUSTOM;
	height = VERTEX.y;
	VERTEX.xz *= ENLARGED(MODELVIEW_MATRIX[3].xyz, 0.06, 0.8, 5.0);
}

void fragment() {
	ALBEDO = mix(paint.rgb, orange, paint.a * step(top, height));
	ROUGHNESS = 0.6;
	SPECULAR = 0.4;
	LIGHT_BY_SUN((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, SPECULAR);
}
