shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
// Light point seen from the front: car lights, street lamps. A square turned towards the camera, which never gets
// smaller than one pixel of the screen: a lamp can be seen from very far at night. Vertex: place of the lamp; UV:
// corner; UV2: radius (m), directivity (0: visible from everywhere);
// alpha of the colour: 1 for the rear lights.
global uniform float lamps_on;
#include "res://shaders/air.gdshaderinc"
uniform bool street = false;  // street lighting: follows the general switch-on
instance uniform float lit = 0.0;
instance uniform float stop = 0.0;  // brakes: rear lights only
instance uniform float flash = 0.0;  // headlight flash: front lights only

varying flat vec3 tint;

void vertex() {
	vec3 m = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 c = CAMERA_POSITION_WORLD - m;
	float d = length(c);
	float face = UV2.y > 0.0 ? pow(max(dot(normalize(mat3(MODEL_MATRIX) * NORMAL), c / d), 0.0), UV2.y) : 1.0;
	float point = d * 2.0 / (PROJECTION_MATRIX[1][1] * -VIEWPORT_SIZE.y);
	point = abs(point);
	float glare = flash * (1.0 - COLOR.a);
	float front;
	float hidden = fog_bank.x + cloud_bank.x > 0.0 ? air_layers(CAMERA_POSITION_WORLD, m, front).a : 0.0;
	hidden = 1.0 - (1.0 - hidden) * exp(-d * max(air_haze.a - 1e-4, 0.0));
	float r = max(UV2.x, 2.4 * point) * (1.0 + 0.13 * glare);
	float force = (street ? lamps_on : lit + 1.5 * stop * COLOR.a + glare) * face * pow(UV2.x / r, 0.9) * exp(-d * 1.2e-4);
	force *= 1.0 - hidden;
	r *= 1.0 + 1.6 * hidden;  // in the fog, a lamp is a glow
	tint = COLOR.rgb * force;
	vec4 v = VIEW_MATRIX * vec4(m, 1.0);
	v.xyz *= 1.0 - min((0.30 + 2.5 * hidden * UV2.x) / max(d, 0.6), 0.5);  // slightly in front of the lamp, so as not to sink into it
	v.xy += (UV * 2.0 - 1.0) * r;
	POSITION = force < 0.003 ? vec4(2.0, 2.0, 2.0, 1.0) : PROJECTION_MATRIX * v;
}

void fragment() {
	float r2 = dot(UV * 2.0 - 1.0, UV * 2.0 - 1.0);
	float edge = clamp(1.0 - r2, 0.0, 1.0);
	ALBEDO = tint * (exp(-r2 * 26.0) * 1.6 + exp(-r2 * 5.0) * 0.13) * edge;
}
