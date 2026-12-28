shader_type spatial;
render_mode cull_disabled;
// Banks left by the snowplough at the roadside ("workshop snowbanks"). UV.x = distance from the edge of the road (m),
// UV.y = distance along the road, COLOR.r = opening: 0 in front of a street or a car park. Their height follows the
// snow cover: a thin line below La Grave, a wall at the pass.
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/snow.gdshaderinc"
#include "res://shaders/under_car.gdshaderinc"

varying vec3 pos;
varying float high;

void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float m = snow_coat(pos.y);
	float h = 0.26 * smoothstep(0.15, 1.0, m) + 0.50 * smoothstep(0.7, 1.6, m) + 0.34 * road_snow(pos);
	float bumps = 0.58 + 0.70 * noise_n(pos.xz * 0.125, 64.0) + 0.22 * (noise_n(pos.xz * 0.25, 128.0) - 0.5);
	float profile = smoothstep(-0.12, 0.85, UV.x) * (1.0 - smoothstep(0.95, 2.8, UV.x));
	h *= COLOR.r * bumps * mix(0.2, 1.0, smoothstep(-0.1, 0.5, car_gap(pos)));  // packed under the wheels
	high = h * profile;
	VERTEX.y += high - 0.14 * (1.0 - smoothstep(0.02, 0.10, h));  // without snow, it goes back underground
	pos.y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	if (in_car(pos)) {  // no snow in the cockpit
		discard;
	}
	vec3 n = normalize(cross(dFdx(pos), dFdy(pos)));
	n = n.y < 0.0 ? -n : n;
	n = normalize(n + vec3(0.0, 0.35, 0.0));
	vec2 bump;
	float gloss;
	float d = length(VERTEX);
	vec3 c = fresh_snow(pos.xz, d, bump, gloss);
	// lumps thrown by the blade, smaller than the mesh
	vec2 e = vec2(0.12, 0.0);
	vec2 q = pos.xz + vec2(pos.y * 0.7);
	float a = noise_n(q * 4.0, 2048.0);
	bump += vec2(a - noise_n((q + e.xy) * 4.0, 2048.0), a - noise_n((q + e.yx) * 4.0, 2048.0)) * smoothstep(50.0, 12.0, d) * 0.9;
	float dirty = smoothstep(1.0, 0.0, UV.x + 0.6 * high + (a - 0.5) * 0.6);  // on the road side, salt and mud
	c = mix(c, c * mix(vec3(0.62, 0.59, 0.55), vec3(0.86, 0.85, 0.84), road_snow(pos)), dirty * 0.8) * (0.90 + 0.14 * a);
	ALBEDO = c;
	ROUGHNESS = gloss;
	SPECULAR = 0.35;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n + vec3(bump.x, 0.0, bump.y)), 0.0)).xyz);
	LIGHT_BY_SUN(pos, SPECULAR);
}
