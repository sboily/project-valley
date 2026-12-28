shader_type spatial;
// Tunnel linings: photographed material, formwork joints, soot, water runs and dirty lower walls.
// UV in metres: x = position along the cross-section (0 at the foot), y = along the centre line. Vertex colour: height
// / 8 m, distance to the exit / 64 m.
#include "res://shaders/lighting.gdshaderinc"
uniform sampler2D color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roughness : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint = vec3(1.0);
uniform float period = 2.56;  // size of the photo (m), a divisor of 64 so that tiles match each other
uniform float fine_period = 0.0;  // second scale, blended with the first (0: none)
uniform bool turned = false;  // horizontal courses: the photo lies on its side
uniform float relief = 1.0;
uniform float shininess = 1.0;  // multiplies the roughness
uniform float rings = 0.0;  // spacing of the formwork joints (m)
uniform float dirt = 1.0;
uniform float water = 0.0;  // dark, shiny runs
uniform bool seams = false;  // dark lower wall and colour stripes of the recent tunnels

global uniform vec2 tunnel_background;  // 1 when the camera is in a tunnel: the ambient light is then already that of the tunnel
#define MY_TUNNEL ((CAMERA_VISIBLE_LAYERS & 0x80000u) != 0u && (CAMERA_VISIBLE_LAYERS & 0x40000u) == 0u ? tunnel_background.y : tunnel_background.x)  // each player has their own layer, see camera.gd

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(0.0, 1.0, fract(p));
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	float h = COLOR.r * 8.0;
	vec2 m = UV;
	vec2 uv = (turned ? m.yx * vec2(1.0, -1.0) : m) / period;
	vec3 c = texture(color, uv).rgb;
	vec3 t = texture(normal_tex, uv).xyz * 2.0 - 1.0;
	float r = texture(roughness, uv).r;
	if (fine_period > 0.0) {
		vec2 u2 = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * m / fine_period;
		vec3 c2 = texture(color, u2).rgb;
		vec3 t2 = texture(normal_tex, u2).xyz * 2.0 - 1.0;
		c *= mix(vec3(1.0), c2 / max(vec3(0.02), textureLod(color, u2, 9.0).rgb), 0.65);
		t.xy += (mat2(vec2(0.8, -0.6), vec2(0.6, 0.8)) * t2.xy) * 0.8;
		r = mix(r, texture(roughness, u2).r, 0.5);
	}
	t.xy *= relief;
	c *= tint;
	float wide_scale = noise(m.yx * vec2(0.13, 0.45));
	float mean = noise(m.yx * vec2(0.9, 1.3) + 11.0);
	// joints between two concrete rings, slightly open
	if (rings > 0.0) {
		float d = abs(fract(m.y / rings + 0.5) - 0.5) * rings;
		float l = fwidth(m.y);
		float joint = 1.0 - smoothstep(0.012, 0.03 + l, d);
		c *= mix(1.0, 0.35, joint * clamp(0.05 / max(l, 0.05), 0.0, 1.0));
		c *= 0.93 + 0.14 * hash(vec2(floor(m.y / rings + 0.5), 3.0));
	}
	if (seams) {
		float l = max(fwidth(h), 0.004);
		float band = smoothstep(1.02 - l, 1.02 + l, h) - smoothstep(1.16 - l, 1.16 + l, h);
		c = mix(c, vec3(0.04, 0.13, 0.30), band);
		c *= mix(0.42, 1.0, smoothstep(0.44 - l, 0.44 + l, h));
	}
	// water seeping from the vault, in vertical streaks
	float trail = smoothstep(0.62, 0.86, noise(vec2(m.y * 1.7, m.x * 0.16)) * 0.7 + noise(vec2(m.y * 6.3, m.x * 0.4)) * 0.3) * smoothstep(0.42, 0.62, noise(vec2(m.y * 0.21, 5.0)));
	c *= 1.0 - 0.5 * water * trail;
	r = mix(r, r * 0.42, water * trail);
	// splashes at the foot of the walls, soot towards the vault
	float foot = 1.0 - smoothstep(0.16, 1.0 + 0.7 * mean, h);
	float soot = smoothstep(2.6, 5.4, h) * (0.55 + 0.45 * wide_scale);
	c *= mix(vec3(1.0), vec3(0.50, 0.46, 0.41), foot * 0.75 * dirt);
	c *= 1.0 - 0.34 * soot * dirt;
	c *= 0.86 + 0.28 * wide_scale;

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
	float s = sign(dot(cross(dp1, dp2), n));
	NORMAL = normalize(n * t.z + s * i * (tx * t.x - ty * t.y));
	ALBEDO = c;
	ROUGHNESS = clamp(r * shininess, 0.12, 1.0);
	SPECULAR = 0.5;
	// the sky only lights the entrance
	AO = mix(mix(1.0, 0.07, smoothstep(0.0, 0.42, COLOR.g)), 1.0, MY_TUNNEL);
	AO_LIGHT_AFFECT = 0.0;
	LIGHT_BY_SUN((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, SPECULAR);
}
