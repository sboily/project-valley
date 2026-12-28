shader_type spatial;
// Photographed rocks (6 shapes): their tint is that of the aerial photo at that place; moss and earth on top and at
// the foot.
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/season.gdshaderinc"
#include "res://shaders/wet.gdshaderinc"
#include "res://shaders/terrain.gdshaderinc"
uniform sampler2D color : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float brightness = 0.6;

varying flat vec3 tint;
varying vec3 pos;
varying vec3 nor;
varying float high;

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	float t = length(MODEL_MATRIX[0].xyz);
	float reach = min(60.0 + t * 420.0, 900.0);  // a small boulder disappears sooner than a big one
	float k = 1.0 - smoothstep(0.8, 1.0, distance(CAMERA_POSITION_WORLD, foot) / reach);
	VERTEX *= k;
	high = VERTEX.y;
	tint = COLOR.rgb;
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	nor = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 c = texture(color, UV).rgb;
	// axes of the texture recovered from the derivatives of the picture
	vec3 dp1 = dFdx(pos);
	vec3 dp2 = dFdy(pos);
	vec2 du1 = dFdx(UV);
	vec2 du2 = dFdy(UV);
	vec3 n = normalize(nor);
	vec3 a = cross(dp2, n);
	vec3 b = cross(n, dp1);
	vec3 tx = a * du1.x + b * du2.x;
	vec3 ty = a * du1.y + b * du2.y;
	float e = inversesqrt(max(max(dot(tx, tx), dot(ty, ty)), 1e-12));
	vec3 q = texture(normal_tex, UV).xyz * 2.0 - 1.0;
	n = normalize(tx * e * q.x - ty * e * q.y + n * max(q.z, 0.2));
	vec3 stone = clamp(correct(pow(tint, vec3(2.2)), brightness) * 1.25, vec3(0.085), vec3(0.26));
	ALBEDO = stone * clamp(c / 0.22, 0.25, 2.2);
	float moss = smoothstep(0.55, 0.9, n.y) * smoothstep(0.45, 0.75, noise(pos.xz * 2.0, 1024.0)) * smoothstep(2300.0, 1200.0, pos.y);
	ALBEDO = mix(ALBEDO, vec3(0.060, 0.072, 0.026), moss * 0.7);
	float white = snow_on_top(pos, n);
	ALBEDO = mix(ALBEDO, WHITE, white);
	float near = max(smoothstep(0.0, 0.3, high), white);
	ALBEDO *= mix(0.65, 1.0, near);
	AO = mix(0.6, 1.0, near);
	ROUGHNESS = mix(0.92, 0.75, white);
	SPECULAR = 0.3;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	SOAK(pos, 0.62, 0.55)
	LIGHT_BY_SUN(pos, SPECULAR);
}
