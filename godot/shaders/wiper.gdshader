shader_type spatial;
render_mode cull_disabled;
// A wiper, bent onto the windscreen wherever it is. In its mesh, x goes along it, y across, z above the glass
// (windscreen_shape.gd).
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/windscreen.gdshaderinc"
uniform vec2 pivot;  // on the drawing of the windscreen
uniform float angle;

void vertex() {
	vec2 along = vec2(cos(angle), sin(angle));
	vec2 across = vec2(-along.y, along.x);
	vec2 drawn = pivot + along * VERTEX.x + across * VERTEX.y;
	vec3 p = lay(drawn);
	vec3 a = normalize(lay(drawn + along * 0.01) - p);
	vec3 b = normalize(lay(drawn + across * 0.01) - p);
	vec3 n = normalize(cross(a, b));
	NORMAL = normalize(b * NORMAL.y + n * NORMAL.z);
	VERTEX = p + n * VERTEX.z;
}

void fragment() {
	ALBEDO = vec3(0.012);
	ROUGHNESS = 0.45;
	SPECULAR = 0.2;
	LIGHT_BY_SUN((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, SPECULAR);
}
