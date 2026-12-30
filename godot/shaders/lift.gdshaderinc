// Pylons, stations, cabins and chairs of the ski lifts: painted by their vertices. COLOR: square root of the colour,
// and whether the paint of the lift goes on it; UV: metal and roughness. See src/world/ski_lifts/lift_shapes.gd.
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/snow.gdshaderinc"
#include "res://shaders/wet.gdshaderinc"
instance uniform vec3 paint : source_color = vec3(0.7);

// How much larger to draw what is here (view), so that it covers as many pixels as asked: seen from the road, two or
// three kilometres away, a pylon would otherwise be thinner than a pixel. size: of the thing (m); most: the limit.
#define PIXEL(HERE) (length(HERE) * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y))
#define ENLARGED(HERE, SIZE, PIXELS, MOST) (IN_SHADOW_PASS ? 1.0 : clamp(PIXEL(HERE) * (PIXELS) / (SIZE), 1.0, MOST))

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
