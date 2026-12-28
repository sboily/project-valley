shader_type spatial;
// Face of a concrete dam: blocks, pour layers, dark streaks and calcite along the joints.
// UV in metres: x = distance down the slope from the crest, y = along the crest.
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/wet.gdshaderinc"
uniform sampler2D color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roughness : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint = vec3(0.55, 0.56, 0.56);
uniform float stud = 12.8;  // width of a block (m), a divisor of 64 so that tiles match each other
uniform float raised = 1.9;  // height of one layer of concrete (m)

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(0.0, 1.0, fract(p));
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float stroke(float x, float spacing, float half_size, out float d) {
	d = abs(fract(x / spacing + 0.5) - 0.5) * spacing;
	float l = fwidth(x);
	return (1.0 - smoothstep(half_size, half_size * 2.0 + l, d)) * clamp(half_size * 3.0 / max(l, half_size * 3.0), 0.0, 1.0);
}

void fragment() {
	float u = UV.x;
	float s = UV.y;
	vec2 uv = UV / 2.56;
	vec2 u2 = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * UV / 9.1;
	vec3 c = texture(color, uv).rgb * mix(vec3(1.0), texture(color, u2).rgb / max(vec3(0.02), textureLod(color, u2, 9.0).rgb), 0.7);
	vec3 t = texture(normal_tex, uv).xyz * 2.0 - 1.0;
	float r = texture(roughness, uv).r;
	c *= tint;

	// blocks and layers, each with its own shade
	float n_stud = floor(s / stud + 0.5);
	float n_raised = floor(u / raised + 0.5);
	c *= 0.84 + 0.32 * hash(vec2(n_stud, 3.0));
	c *= 0.94 + 0.12 * hash(vec2(n_stud, n_raised + 17.0));
	float dj;
	float dl;
	float joint = stroke(s, stud, 0.05, dj);
	float pickup = stroke(u, raised, 0.02, dl);

	// white calcite under the layer joints and along the block joints
	float calcite = exp(-dj * 1.6) * smoothstep(0.35, 0.8, noise(vec2(n_stud * 7.3 + s * 1.5, u * 0.16)));
	calcite = max(calcite, smoothstep(0.66, 0.9, noise(vec2(s * 1.3 + 40.0, u * 0.11))) * (0.4 + 0.6 * noise(vec2(s * 5.0, u * 0.5))) * 0.55);
	c = mix(c, vec3(0.50, 0.49, 0.46), calcite * 0.55);

	// dark streaks of water and lichen, denser below the crest
	float overlay = noise(vec2(s * 0.45, u * 0.035)) * 0.5 + noise(vec2(s * 1.9, u * 0.07 + 9.0)) * 0.3 + noise(vec2(s * 6.7, u * 0.16 + 3.0)) * 0.2;
	float dark = smoothstep(0.40, 0.72, overlay + 0.16 * exp(-u / 16.0));
	c = mix(c, c * vec3(0.46, 0.47, 0.47), dark * 0.8);
	c *= 0.80 + 0.40 * noise(UV * vec2(0.045, 0.06) + 5.0);
	c *= 1.0 - 0.62 * joint;
	c *= 1.0 - 0.34 * pickup;

	vec3 dp1 = dFdx(VERTEX);
	vec3 dp2 = dFdy(VERTEX);
	vec2 du1 = dFdx(uv);
	vec2 du2 = dFdy(uv);
	vec3 n = normalize(NORMAL);
	vec3 p2 = cross(dp2, n);
	vec3 p1 = cross(n, dp1);
	vec3 tx = p2 * du1.x + p1 * du2.x;
	vec3 ty = p2 * du1.y + p1 * du2.y;
	float i = inversesqrt(max(max(dot(tx, tx), dot(ty, ty)), 1e-20));
	float sg = sign(dot(cross(dp1, dp2), n));
	NORMAL = normalize(n * t.z + sg * i * (tx * t.x - ty * t.y));
	ALBEDO = c;
	ROUGHNESS = clamp(mix(r, r * 0.7, dark), 0.3, 1.0);
	SPECULAR = 0.4;
	vec3 here = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	SOAK(here, 0.72, 0.7)
	LIGHT_BY_SUN(here, SPECULAR);
}
