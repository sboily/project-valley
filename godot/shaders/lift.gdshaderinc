// Pylons, stations, cabins and chairs of the ski lifts: painted by their vertices. COLOR: square root of the colour,
// and whether the paint of the lift goes on it; UV: metal and roughness. See src/drawing/painted_shapes.gd.
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/snow.gdshaderinc"
#include "res://shaders/wet.gdshaderinc"
#include "res://shaders/from_afar.gdshaderinc"
instance uniform vec3 paint : source_color = vec3(0.7);

void fragment() {
	ALBEDO = mix(COLOR.rgb * COLOR.rgb, paint, step(0.5, COLOR.a));
	METALLIC = UV.x;
	ROUGHNESS = UV.y;
	SPECULAR = 0.5;
	vec3 here = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	SOAK(here, 0.75, 0.6)
	vec3 n = NORMAL;
	COVER_WITH_SNOW(here, n)
	METALLIC *= 1.0 - snow_on_top(here, (INV_VIEW_MATRIX * vec4(n, 0.0)).xyz);
	LIGHT_BY_SUN(here, SPECULAR);
}
