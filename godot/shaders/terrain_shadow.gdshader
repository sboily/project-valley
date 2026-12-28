shader_type canvas_item;
render_mode unshaded, blend_disabled;
// Shadow cast by the mountains, for the current direction of the sun or Moon. Red: how many metres the shadow rises
// above the ground at that place (negative: the ground is in the sun); green: width of the change from shadow to light
// (m). Read by lighting.gdshaderinc.
uniform sampler2D relief : filter_linear_mipmap, repeat_disable;
uniform vec2 extent;  // size of the map (m)
uniform vec3 sun_direction;  // towards the sun, y up
uniform float spacing = 31.25;

void fragment() {
	float z0 = textureLod(relief, UV, 0.0).r * 6553.5;
	vec2 h = sun_direction.xz;
	float l = max(length(h), 1e-4);
	float slope = sun_direction.y / l;
	vec2 direction = h / l / extent;
	float t = 50.0;
	float high = -900.0;
	float far = 0.0;
	for (int i = 0; i < 120; i++) {
		vec2 u = UV + direction * t;
		if (z0 + t * slope > 4150.0 || any(greaterThan(abs(u - 0.5), vec2(0.5)))) {
			break;
		}
		float dt = t * 0.058;
		float z = textureLod(relief, u, max(log2(dt / spacing) - 0.5, 0.0)).r * 6553.5 - t * slope - z0;
		if (z > high) {
			high = z;
			far = t;
		}
		t += max(dt, 20.0);
	}
	COLOR = vec4(high, 7.0 + 0.0093 * far, 0.0, 1.0);
}
