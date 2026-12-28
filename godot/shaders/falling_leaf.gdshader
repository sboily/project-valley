shader_type spatial;
render_mode cull_disabled, skip_vertex_transform;
// Dead leaf in the air: it spins as it falls. The colour depends on the number of the particle.
#define BACKLIT
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/season.gdshaderinc"
#include "res://shaders/under_car.gdshaderinc"
varying flat vec3 tint;

void vertex() {
	vec3 center = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	float g = fract(float(INSTANCE_ID) * 0.61803);
	float t = TIME * (2.0 + 3.0 * g) + g * 40.0;
	vec3 x = normalize(vec3(cos(t * 0.7 + g * 9.0), 0.55 * sin(t), sin(t * 0.7 + g * 9.0)));
	vec3 n = normalize(vec3(0.7 * sin(t * 1.3), 1.0, 0.7 * cos(t * 1.1 + g * 5.0)));
	vec3 y = normalize(cross(n, x));
	n = cross(x, y);
	tint = leaf_color(fract(g * 7.31));
	size *= step(0.05, car_gap(center));  // none of them goes through the cockpit
	VERTEX = (VIEW_MATRIX * vec4(center + (x * VERTEX.x + y * VERTEX.y) * size, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(n, 0.0)).xyz;
}

void fragment() {
	vec2 u = UV * 2.0 - 1.0;
	if (0.9 * (1.0 - u.x * u.x) * (1.0 + 0.16 * sin(u.x * 14.0)) < abs(u.y)) {
		discard;
	}
	NORMAL = normalize(FRONT_FACING ? NORMAL : -NORMAL);
	ALBEDO = tint * (1.0 - 0.3 * smoothstep(0.12, 0.0, abs(u.y)));
	BACKLIGHT = ALBEDO * 0.8;
	ROUGHNESS = 0.75;
	SPECULAR = 0.3;
	LIGHT_BY_SUN((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, SPECULAR);
}
