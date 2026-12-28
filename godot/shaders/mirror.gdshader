shader_type spatial;
render_mode ambient_light_disabled;
// Glass of a mirror: a single picture of the road behind the car serves all three; each point reads in it the
// direction its reflection looks at.
#define OWN_LIGHT
#include "res://shaders/lighting.gdshaderinc"
uniform sampler2D rear : filter_linear_mipmap, repeat_disable, hint_default_black;
uniform mat4 to_rear;  // from the world to the picture of the rear camera
uniform float active = 0.0;

void fragment() {
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xyz);
	vec3 r = reflect(v, n);
	vec4 c = to_rear * vec4(r, 0.0);
	vec2 u = clamp(c.xy / max(c.w, 1e-3) * vec2(0.5, -0.5) + 0.5, vec2(0.002), vec2(0.998));
	vec2 b = min(UV, 1.0 - UV);
	float edge = smoothstep(0.0, 0.03, min(b.x, b.y * 0.6));
	ALBEDO = vec3(0.0);
	if (active > 0.5) {
		EMISSION = texture(rear, u).rgb * vec3(0.86, 0.90, 0.92) * mix(0.55, 1.0, edge);
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
	} else {
		ALBEDO = vec3(0.55, 0.58, 0.60);  // without the rear picture: the sky is reflected in it
		METALLIC = 1.0;
		ROUGHNESS = 0.12;
	}
}

void light() {
}
