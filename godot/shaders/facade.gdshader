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
	COVER_WITH_SNOW(here, n)
	float glass = smoothstep(0.45, 0.15, ROUGHNESS);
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
