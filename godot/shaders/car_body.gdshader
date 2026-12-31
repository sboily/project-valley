shader_type spatial;
render_mode cull_disabled;
// Bodywork of the garage cars: varnished paint outside, dark trim as seen from inside.
#define VARNISH
varying float varnish;
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/mirrored.gdshaderinc"
uniform sampler2D color : source_color, filter_linear_mipmap_anisotropic, hint_default_white;
uniform vec3 tint : source_color = vec3(0.5);
uniform float metal = 0.5;  // 0: plain paint, 1: metallic
uniform float dull = 0.0;  // 1: matt paint, without varnish
#include "res://shaders/cabin.gdshaderinc"
#include "res://shaders/dents.gdshaderinc"
#include "res://shaders/flap.gdshaderinc"

varying float high;
varying vec3 local_pos;
varying vec3 on_car;  // before any dent (m)

void vertex() {
	high = VERTEX.y;
	local_pos = VERTEX;
	on_car = (dent_part * vec4(VERTEX, 1.0)).xyz;
	DENT(VERTEX, NORMAL);
}

void fragment() {
	CLEAR_SLOT(local_pos, false)
	bool cut;
	float seam = flap_seam(on_car, cut);
	if (cut) {
		discard;
	}
	vec3 c = texture(color, UV).rgb;
	float painted = smoothstep(0.03, 0.25, c.g);
	if (FRONT_FACING) {
		float facing = dot(NORMAL, VIEW);
		vec3 paint = tint * c * mix(1.0, metallic_paint(facing), metal);
		paint += tint * flakes(local_pos, -VERTEX.z) * metal * 0.5;
		ALBEDO = mix(vec3(0.02), paint, painted);
		METALLIC = 0.25 * metal * painted;
		ROUGHNESS = mix(0.5, mix(0.10, 0.55, dull), painted);
		SPECULAR = SHINE(NORMAL, VIEW, mix(0.4, mix(0.95, 0.35, dull), painted));
		varnish = painted * (1.0 - dull);
		if (battered > 0.0) {  // creases that catch the light, then paint scraped off down to the primer and the metal
			vec3 p = undented * vec3(16.0, 24.0, 16.0);
			vec3 creases = vec3(dent_noise(p), dent_noise(p + 17.0), dent_noise(p + 53.0)) - 0.5;
			NORMAL = normalize(NORMAL + battered * 0.75 * creases);
			float scratches = 0.6 * dent_noise(undented * vec3(26.0, 130.0, 7.0)) + 0.4 * dent_noise(undented * vec3(11.0, 17.0, 5.0) + 9.0);
			float bare = smoothstep(0.70, 0.76, scratches + 0.13 * battered) * smoothstep(0.25, 0.7, battered);
			float dirt = dent_noise(undented * 6.0 + 3.0) * dent_noise(undented * 31.0);
			ALBEDO = mix(ALBEDO * (1.0 - battered * (0.2 + 0.9 * dirt)), vec3(0.12, 0.12, 0.125) * (0.5 + scratches), bare);
			METALLIC = mix(METALLIC, 0.6, bare);
			ROUGHNESS = mix(max(ROUGHNESS, 0.32 * battered), 0.48, bare);
			varnish *= (1.0 - bare) * (1.0 - 0.6 * battered);
		}
	} else {
		ALBEDO = vec3(0.035, 0.035, 0.038);
		ROUGHNESS = 0.95;
		SPECULAR = 0.2;
		varnish = 0.0;
	}
	ALBEDO *= 1.0 - 0.94 * seam;
	SPECULAR *= 1.0 - seam;
	varnish *= 1.0 - seam;
	AO = mix(0.4, 1.0, smoothstep(0.1, 0.45, high));
	LIGHT_BY_SUN((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, 0.5);
}
