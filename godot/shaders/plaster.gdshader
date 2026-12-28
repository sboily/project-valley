shader_type spatial;
// Village walls: like photo.gdshader, plus the grime of time. UV in metres, 1 - UV.y = height above the ground.
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/snow.gdshaderinc"
#include "res://shaders/wet.gdshaderinc"
uniform sampler2D color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roughness : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint = vec3(1.0);
uniform float texture_scale = 1.0;
uniform float relief = 1.0;

// In winter the flower boxes are empty: leaves and flowers are recognised by their colour (jardiniere() in
// the workshop, village/; pure green is used elsewhere too).
void vertex() {
	if (snow_cover.x > 0.0) {
		vec3 c = COLOR.rgb;
		vec2 q = c.rb / max(c.g, 0.004);
		bool red = c.r > 0.3 && c.g < 0.02 && c.b < 0.03;
		bool green = c.g > 0.04 && c.g < 0.16 && all(lessThan(abs(q - vec2(0.364, 0.237)), vec2(0.08))) && (abs(c.g * 255.0 - 25.0) > 0.6 || abs(NORMAL.y) > 0.02);
		bool rose = c.r > 0.6 && all(lessThan(abs(q - vec2(1.182, 1.075)), vec2(0.014)));
		if (red || green || rose) {
			VERTEX = vec3(0.0);
		}
	}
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
	float h = 1.0 - UV.y;
	float g = texture(color, UV * vec2(0.11, 0.09)).g * 1.8 - 0.99;  // large shades of the plaster
	float c = texture(color, UV * vec2(0.62, 0.021) + 0.37).g * 1.8 - 0.99;  // vertical runs
	float low = smoothstep(0.75 + g * 1.1, -0.1, h);  // splashes at the foot of the wall
	float far = smoothstep(260.0, 40.0, -VERTEX.z);
	vec3 a = texture(color, uv).rgb * COLOR.rgb * tint;
	a *= 1.0 + 0.42 * g + 0.26 * c;
	a = mix(a, a * vec3(0.60, 0.58, 0.55), low * 0.75 * far);
	ALBEDO = a;
	ROUGHNESS = texture(roughness, uv).r;
	SPECULAR = 0.5;
	vec3 here = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	SOAK(here, 0.74, 0.75)
	COVER_WITH_SNOW(here, n)
	LIGHT_BY_SUN(here, SPECULAR);
}
