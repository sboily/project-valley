// Replaces Godot's standard material, whose lighting knows nothing of the shadow of the mountains: colour, metal,
// roughness, relief, varnish, lamps. DOUBLE_SIDED: for parts visible from both sides. DENTED: for the cars of the players, which
// collisions deform (dents.gdshaderinc).
#define VARNISH
#define REFLECTOR
uniform vec4 tint : source_color = vec4(1.0);
uniform sampler2D image : source_color, filter_linear_mipmap_anisotropic, hint_default_white;
uniform vec3 roof_tile = vec3(1.0);
uniform float metal = 0.0;
uniform float roughness = 0.5;
uniform sampler2D metal_image : filter_linear_mipmap, hint_default_white;
uniform vec4 metal_channel = vec4(1.0, 0.0, 0.0, 0.0);
uniform sampler2D roughness_image : filter_linear_mipmap, hint_default_white;
uniform vec4 roughness_channel = vec4(1.0, 0.0, 0.0, 0.0);
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform float relief = 0.0;
uniform sampler2D occlusion : filter_linear_mipmap, hint_default_white;
uniform float occlusion_uv2 = 0.0;
uniform vec3 lamp : source_color = vec3(0.0);
uniform sampler2D lamp_image : source_color, filter_linear_mipmap, hint_default_white;
uniform float lamp_strength = 1.0;
uniform float terracotta = 0.0;  // 1: this lamp is in fact daylight painted into the model
global uniform float night;
uniform float shininess = 0.5;  // SPECULAR
uniform float varnish = 0.0;
uniform float reflector = 0.0;  // share of the headlight reflected back to the driver
uniform float outside = 0.0;  // 1: fixed in the scenery, snow settles on it
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/snow.gdshaderinc"
#include "res://shaders/wet.gdshaderinc"
#ifdef DENTED
#include "res://shaders/dents.gdshaderinc"

void vertex() {
	DENT(VERTEX, NORMAL);
}
#endif

void fragment() {
	vec2 uv = UV * roof_tile.xy;
	ALBEDO = tint.rgb * texture(image, uv).rgb;
	METALLIC = metal * dot(texture(metal_image, uv), metal_channel);
	ROUGHNESS = roughness * dot(texture(roughness_image, uv), roughness_channel);
	SPECULAR = shininess;
	CLEARCOAT = varnish;
	CLEARCOAT_ROUGHNESS = 0.04;
	if (relief != 0.0) {
		NORMAL_MAP = texture(normal_tex, uv).rgb;
		NORMAL_MAP_DEPTH = relief;
	}
	AO = texture(occlusion, mix(uv, UV2, occlusion_uv2)).r;
	EMISSION = lamp * texture(lamp_image, uv).rgb * lamp_strength * (1.0 - 0.96 * night * terracotta);
#ifndef DOUBLE_SIDED
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
#endif
	vec3 here = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
#ifdef DENTED
	EMISSION *= lamp_left(undented);
	ALBEDO *= 1.0 - 0.5 * battered * dent_noise(undented * 22.0);
	ROUGHNESS = mix(ROUGHNESS, 0.6, battered * 0.7);
#else
	if (outside > 0.0) {
		SOAK(here, 0.68, 0.5)
#ifdef DOUBLE_SIDED
		if (snow_cover.x > 0.0) {
			float white = snow_on_top(here, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
			ALBEDO = mix(ALBEDO, WHITE, white);
			ROUGHNESS = mix(ROUGHNESS, 0.75, white);
			METALLIC *= 1.0 - white;
		}
#else
		vec3 n = NORMAL;
		COVER_WITH_SNOW(here, n)
		METALLIC *= 1.0 - snow_cover.x * smoothstep(0.3, 0.7, (INV_VIEW_MATRIX * vec4(n, 0.0)).y) * smoothstep(0.0, 0.3, snow_coat(here.y));
#endif
	}
#endif
	LIGHT_BY_SUN(here, shininess);
}
