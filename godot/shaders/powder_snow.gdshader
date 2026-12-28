shader_type spatial;
render_mode cull_disabled, depth_draw_never, skip_vertex_transform, shadows_disabled;
// Powder snow or water stirred up by a car: puffs that spread, then fade. They are lit like a surface facing up.
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/snow.gdshaderinc"
uniform sampler2D depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 tint = vec3(0.80, 0.82, 0.86);
uniform float density = 0.34;
varying flat float age;
varying flat float seed_value;

void vertex() {
	vec3 center = MODEL_MATRIX[3].xyz;
	age = INSTANCE_CUSTOM.y;
	seed_value = fract(float(INSTANCE_ID) * 0.61803);
	float t = length(MODEL_MATRIX[0].xyz) * mix(0.35, 1.7, sqrt(age));
	float a = seed_value * 6.2832 + age * (seed_value - 0.5) * 2.0;
	vec2 q = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * VERTEX.xy * t;
	VERTEX = (VIEW_MATRIX * vec4(center, 1.0)).xyz + vec3(q, 0.0);
	NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
}

void fragment() {
	vec2 u = UV * 2.0 - 1.0;
	float f = 1.0 - length(u);
	float g = noise_n(UV * 5.0 + seed_value * 37.0, 256.0) * 0.6 + noise_n(UV * 13.0 + seed_value * 91.0, 256.0) * 0.4;
	float a = smoothstep(0.0, 0.65, f) * smoothstep(0.25, 0.75, g + f * 0.45 - 0.35 * age);
	float d = texture(depth, SCREEN_UV).r;
	vec4 q = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	a *= smoothstep(0.0, 0.5, VERTEX.z - q.z / q.w) * smoothstep(0.6, 2.5, -VERTEX.z);  // blended where it meets the ground and very close to the eye
	ALBEDO = tint;
	ALPHA = a * density * smoothstep(1.0, 0.35, age) * smoothstep(0.0, 0.08, age);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	NORMAL = normalize(NORMAL);
	LIGHT_BY_SUN((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, SPECULAR);
}
