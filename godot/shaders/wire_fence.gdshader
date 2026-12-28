shader_type spatial;
render_mode cull_disabled, depth_draw_never;
// Welded wire fence: 5 x 20 cm mesh, UV in metres, vertex colours. From afar, the wires blend into a veil of the same
// density.
#include "res://shaders/lighting.gdshaderinc"
const vec2 MESH_STEP = vec2(0.05, 0.20);
const vec2 WIRE = vec2(0.0055, 0.007);

vec2 wires(vec2 p, vec2 dp) {
	vec2 e = max(dp, vec2(1e-5));  // width of one pixel on screen (m)
	vec2 d = abs(mod(p + MESH_STEP * 0.5, MESH_STEP) - MESH_STEP * 0.5);
	vec2 crisp = clamp((WIRE * 0.5 + e * 0.5 - d) / e, 0.0, 1.0) * min(WIRE / e, vec2(1.0));
	return mix(crisp, WIRE / MESH_STEP, smoothstep(vec2(0.25), vec2(0.7), e / MESH_STEP));
}

void fragment() {
	vec2 f = wires(UV, vec2(length(vec2(dFdx(UV.x), dFdy(UV.x))), length(vec2(dFdx(UV.y), dFdy(UV.y)))));
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.5;
	ALPHA = 1.0 - (1.0 - f.x) * (1.0 - f.y);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	LIGHT_BY_SUN((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, SPECULAR);
}
