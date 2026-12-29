// Light shared by all materials: the same as Godot's, plus the shadow of the mountains, even distant ones, over the
// sun and Moon, and minus what the air hides.
// In fragment(), call LIGHT_BY_SUN(position in the game, SPECULAR).
#include "res://shaders/air.gdshaderinc"
global uniform sampler2D terrain_shadow : filter_linear, repeat_disable;
global uniform sampler2D altitudes : filter_linear, repeat_disable;

varying float sunny;
varying float reflection;

// Material whose relief is expensive to compute (the ground): Godot first draws the relief of the whole picture to
// place the soft shadows of the hollows, and would then do the whole computation again. With FINE_NORMAL, NORMAL and
// ROUGHNESS stay simple; the detail, noted by REFINE, is used for light only.
#ifdef FINE_NORMAL
varying vec3 fine_normal;
varying float fine_roughness;
#define REFINE(N, R) fine_normal = N; fine_roughness = R
#define N_LIGHT fine_normal
#define R_LIGHT fine_roughness
#else
#define N_LIGHT NORMAL
#define R_LIGHT ROUGHNESS
#endif

float sunlit(vec3 p) {
	vec2 u = (p.xz + shadow_frame.xy) * shadow_frame.zw;
	vec2 o = textureLod(terrain_shadow, u, 0.0).rg;
	return smoothstep(-o.y, o.y, p.y - textureLod(altitudes, u, 0.0).r * 6553.5 - o.x + 5.0);
}

#define LIGHT_BY_SUN(P, S) sunny = sunlit(P) * air_sunlight(P); reflection = S; FOG = air_between(CAMERA_POSITION_WORLD, P)

#ifndef OWN_LIGHT
void light() {
	float nl = clamp(dot(N_LIGHT, LIGHT), 0.0, 1.0);
#ifdef SOFT_EDGE
	nl *= smoothstep(0.02, 0.30, nl);  // the shadow settles in before light grazes the surface: its facets no longer show
#endif
	float a = ATTENUATION * (LIGHT_IS_DIRECTIONAL ? sunny : 1.0);
	vec3 h = normalize(VIEW + LIGHT);
	float lh = clamp(dot(LIGHT, h), 0.0, 1.0);
	float nv = max(dot(N_LIGHT, VIEW), 1e-4);
	float r = max(R_LIGHT, 0.03);
	// Burley diffuse
	float f90 = 2.0 * lh * lh * r - 0.5;
	float k1 = 1.0 - nv;
	float k2 = 1.0 - nl;
	float dif = (1.0 + f90 * k1 * k1 * k1 * k1 * k1) * (1.0 + f90 * k2 * k2 * k2 * k2 * k2) * nl / PI;
	DIFFUSE_LIGHT += LIGHT_COLOR * a * dif;
#ifdef BACKLIT
	DIFFUSE_LIGHT += LIGHT_COLOR * a * (1.0 / PI - dif) * BACKLIGHT;
#endif
	// GGX specular
	float al = r * r;
	float nh = clamp(dot(N_LIGHT, h), 0.0, 1.0);
	float q = nh * nh * (al * al - 1.0) + 1.0;
	float dgx = al * al / (PI * q * q);
	float g = 0.5 / mix(2.0 * nl * nv, nl + nv, al);
	vec3 f0 = mix(vec3(0.16 * reflection * reflection), ALBEDO, METALLIC);
	float k = 1.0 - lh;
	vec3 f = f0 + (clamp(dot(f0, vec3(50.0 * 0.33)), 0.0, 1.0) - f0) * k * k * k * k * k;
	float glare = dgx * g * nl;
	SPECULAR_LIGHT += LIGHT_COLOR * a * SPECULAR_AMOUNT * glare / (1.0 + glare * 0.3) * f;  // the brightest reflections are softened
#ifdef VARNISH
	float av = 0.0025;
	float qv = nh * nh * (av * av - 1.0) + 1.0;
	SPECULAR_LIGHT += LIGHT_COLOR * a * SPECULAR_AMOUNT * varnish * min(av * av / (PI * qv * qv), 4000.0) * 0.25 / max(lh * lh, 0.1) * (0.04 + 0.96 * k * k * k * k * k) * nl;
#endif
#ifdef REFLECTOR
	// signs and reflective strips: the light of the headlights comes back to the driver
	SPECULAR_LIGHT += (LIGHT_IS_DIRECTIONAL ? 0.0 : 1.0) * LIGHT_COLOR * a * reflector * pow(clamp(dot(LIGHT, VIEW), 0.0, 1.0), 60.0);
#endif
}
#endif
