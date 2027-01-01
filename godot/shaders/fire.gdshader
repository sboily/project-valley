shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add, shadows_disabled;
// Flames in a hearth, on upright sheets. UV: across, then from the top to the embers.
global uniform sampler2D billows : filter_linear_mipmap, repeat_enable;
uniform float strength = 1.0;

void fragment() {
	float up = 1.0 - UV.y;
	float a = texture(billows, vec2(UV.x * 0.55 + UV2.x, UV.y * 0.5 + TIME * 0.62)).r;
	float b = texture(billows, vec2(UV.x * 1.3 - UV2.x, UV.y * 0.9 + TIME * 1.1)).r;
	float across = 1.0 - pow(abs(UV.x * 2.0 - 1.0), 2.0);
	float flame = smoothstep(0.30, 0.62, (a * 0.65 + b * 0.35) + across * 0.42 - up * 0.72 - 0.10);
	flame *= smoothstep(0.0, 0.10, up) * across;
	ALBEDO = mix(vec3(1.0, 0.16, 0.015), vec3(1.0, 0.62, 0.20), flame) * flame * 2.4 * strength;
	ALPHA = flame;
}
