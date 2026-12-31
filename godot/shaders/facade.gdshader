shader_type spatial;
// House fronts: like photo.gdshader, plus the windows lit at night. The sheet has four windows by four; the glass is
// its smooth part.
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/snow.gdshaderinc"
#include "res://shaders/wet.gdshaderinc"
#include "res://shaders/window.gdshaderinc"
uniform sampler2D color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roughness : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint = vec3(1.0);
uniform float texture_scale = 1.0;
uniform float relief = 1.0;
uniform sampler2D patina : filter_linear_mipmap, repeat_enable;
uniform float exposure = 0.0;
varying vec2 masonry;
varying float variation;

void vertex() {
	// Tile-local metres stay fixed when the game recentres. The wall UVs repeat every four windows.
	vec2 along = vec2(NORMAL.z, -NORMAL.x);
	masonry = vec2(dot(VERTEX.xz, along), VERTEX.y);
	float plane = dot(VERTEX.xz, NORMAL.xz);
	vec3 seed = vec3(floor(plane * 4.0 + 0.5), floor(NORMAL.xz * 16.0 + 0.5));
	vec3 key = fract(seed * vec3(0.1031, 0.1030, 0.0973));
	key += dot(key, key.yzx + 33.33);
	variation = fract((key.x + key.y) * key.z);
}

vec3 weathered(vec3 plaster, vec2 uv, float glass) {
	// Old limewash, runoff below the sills and damp rising to an uneven height from the pavement.
	vec2 p = masonry + vec2(variation * 17.0, 0.0);
	float cloud = texture(patina, p * vec2(0.055, 0.075)).g;
	float streak = texture(patina, p * vec2(0.34, 0.029) + 0.3).g;
	float grit = texture(patina, p * 0.39).g;
	float wear = clamp((0.71 - cloud) * 2.5 + (0.71 - grit) * 1.2, -0.5, 0.8);
	float run = smoothstep(0.01, 0.23, 0.73 - streak + 0.18 * wear);
	vec2 bay = fract(uv * 4.0);
	float below = 1.0 - smoothstep(0.02, 0.30, fract(bay.y + 0.17));
	float corners = 1.0 - smoothstep(0.02, 0.14, abs(abs(bay.x - 0.5) - 0.21));
	float drip = run * (0.10 + 0.55 * below * corners);
	float ground = 1.0 - smoothstep(0.05, 0.95, (1.0 - uv.y) * 12.0 - 0.62 * wear - run * 0.25);
	float age = 0.57 + 0.43 * variation;
	vec3 pigment = mix(vec3(0.82, 0.89, 0.92), vec3(1.04, 0.86, 0.69), variation);
	vec3 finish = pigment * (1.0 - age * (0.13 + 0.34 * wear + drip + 0.42 * ground));
	return plaster * mix(vec3(1.0), finish, exposure * (1.0 - 0.91 * glass));
}

void fragment() {
	vec2 uv = UV * texture_scale;
	vec3 dp1 = dFdx(VERTEX);
	vec3 dp2 = dFdy(VERTEX);
	vec2 du1 = dFdx(uv);
	vec2 du2 = dFdy(uv);
	vec3 n = normalize(NORMAL);
	vec3 p2 = cross(dp2, n);
	vec3 p1 = cross(n, dp1);
	vec3 t = p2 * du1.x + p1 * du2.x;
	vec3 b = p2 * du1.y + p1 * du2.y;
	float i = inversesqrt(max(max(dot(t, t), dot(b, b)), 1e-20));
	vec3 m = texture(normal_tex, uv).xyz * 2.0 - 1.0;
	m.xy *= relief;
	float s = sign(dot(cross(dp1, dp2), n));  // orientation of the screen axes
	NORMAL = normalize(n * m.z + s * i * (t * m.x - b * m.y));
	ALBEDO = texture(color, uv).rgb * COLOR.rgb * tint;
	ROUGHNESS = texture(roughness, uv).r;
	SPECULAR = 0.5;
	vec3 here = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float glass = 1.0 - smoothstep(0.15, 0.45, ROUGHNESS);
	if (exposure > 0.0) {
		ALBEDO = weathered(ALBEDO, uv, glass);
	}
	COVER_WITH_SNOW(here, n)
	if (windows.x > 0.0 && glass > 0.0) {
		vec3 wall = floor((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz * 2.5 + 0.5);
		vec3 k = vec3(floor(uv * 4.0), dot(COLOR.rgb, vec3(31.7, 57.3, 91.1)) + dot(wall, vec3(3.1, 1.7, 5.3)));
		float a = fract(sin(dot(k, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
		float indoor = 0.75 + 0.5 * clamp(dot(texture(color, uv).rgb, vec3(2.0)), 0.0, 1.0);
		EMISSION = interior(a, fract(a * 91.7 + 0.13), 0.0) * glass * indoor;
	}
	SOAK(here, 0.78, 0.8)
	LIGHT_BY_SUN(here, SPECULAR);
}
