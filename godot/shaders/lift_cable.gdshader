shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;
// Cable of a ski lift: a ribbon that faces the eye. Never drawn thinner than a pixel, which would make it flicker: it
// turns transparent instead. NORMAL: its direction; UV.x: -1 or 1, side of the ribbon.
#include "res://shaders/lighting.gdshaderinc"
uniform float width = 0.05;  // m
const float FADING = 0.45;  // the eye still finds a line much finer than what it can resolve

varying float strength;

void vertex() {
	vec3 here = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 along = mat3(MODELVIEW_MATRIX) * NORMAL;
	float pixel = max(-here.z, 0.1) * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);  // (m)
	float drawn = max(width, pixel * 1.3);
	vec3 aside = cross(along, normalize(here));
	VERTEX = here + aside / max(length(aside), 1e-4) * UV.x * drawn * 0.5;
	NORMAL = -normalize(here);
	strength = pow(width / drawn, FADING);
}

void fragment() {
	ALBEDO = vec3(0.05);
	ROUGHNESS = 0.6;
	SPECULAR = 0.3;
	ALPHA = strength;
	LIGHT_BY_SUN((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, SPECULAR);
}
