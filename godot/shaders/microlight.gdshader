shader_type spatial;
render_mode cull_disabled;
// The microlight, painted by its vertices: see src/flight/microlight_body.gd. COLOR: square root of the colour; UV: metal
// and roughness; from 1.5 on, the metal is a lamp, which shines at night.
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/wet.gdshaderinc"
global uniform float night;

void fragment() {
	float lamp = step(1.5, UV.x);
	ALBEDO = COLOR.rgb * COLOR.rgb;
	METALLIC = UV.x * (1.0 - lamp);
	ROUGHNESS = UV.y;
	SPECULAR = 0.5;
	EMISSION = ALBEDO * lamp * mix(0.6, 5.0, night);
	vec3 here = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	SOAK(here, 0.8, 0.6)
	LIGHT_BY_SUN(here, SPECULAR);
}
