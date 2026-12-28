shader_type spatial;
render_mode unshaded, blend_mul, cull_front, depth_test_disabled, shadows_disabled, fog_disabled;
// Contact shadow of a car: under the body, and above all at the foot of the tyres, the sky hardly lights the road any
// more. An invisible box around the bottom of the car; for each pixel, the spot of ground drawn behind it is found and
// darkened.
uniform sampler2D depth : hint_depth_texture, filter_nearest, repeat_disable;
instance uniform vec4 shape = vec4(0.95, 2.2, 1.3, -1.3);  // half width, half length, front and rear axles (m)
instance uniform float track_width = 0.8;  // distance from the tyres to the axis (m)

void fragment() {
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth, SCREEN_UV).r, 1.0);
	vec3 p = (inverse(MODEL_MATRIX) * INV_VIEW_MATRIX * vec4(v.xyz / v.w, 1.0)).xyz;
	p.y -= 0.15;  // the box sits 15 cm below the origin of the car
	vec2 d = abs(p.xz) - shape.xy + 0.25;
	float edge = length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0) - 0.25;
	float k = 0.86 * smoothstep(0.28, -0.30, edge);
	vec2 tyre = vec2(max(abs(abs(p.x) - track_width) - 0.09, 0.0), max(min(abs(p.z - shape.z), abs(p.z - shape.w)) - 0.05, 0.0));
	k = max(k, 0.95 * smoothstep(0.30, 0.0, length(tyre)));
	k *= smoothstep(0.26, 0.12, p.y) * smoothstep(-0.75, -0.15, p.y);
	ALBEDO = vec3(1.0 - k);
}
