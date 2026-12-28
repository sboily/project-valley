shader_type spatial;
// Cockpit materials: leather, alcantara, fabric, grained plastic, metal, carbon. The vertex colour tells what share of
// the skylight gets that far (square root, computed by the workshop, blender/cockpits.py). The grain is laid along the three
// axes: no seams.
#define VARNISH
#define SOFT_EDGE
uniform vec3 tint = vec3(0.04);
uniform float roughness = 0.5;
uniform float metal = 0.0;
uniform float shininess = 0.5;
uniform float varnish = 0.0;
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform float relief = 0.0;
uniform float texture_scale = 20.0;  // repeats per metre
uniform float weave = 0.0;  // carbon: the picture gives the colour too
uniform float velvet = 0.0;  // soft reflection on the edges
uniform vec3 lamp = vec3(0.0);
global uniform float night;
#include "res://shaders/lighting.gdshaderinc"
varying vec3 local_pos;
varying vec3 direction;

void vertex() {
	local_pos = VERTEX;
	direction = NORMAL;
}

void fragment() {
	float daylight = COLOR.r * COLOR.r;
	vec3 n = normalize(direction);
	float r = roughness;
	vec3 c = tint;
	if (relief > 0.0) {
		vec3 w = pow(abs(n), vec3(5.0));
		w /= w.x + w.y + w.z;
		vec3 a = texture(grain, local_pos.zy * texture_scale).rgb;
		vec3 b = texture(grain, local_pos.xz * texture_scale).rgb;
		vec3 d = texture(grain, local_pos.xy * texture_scale).rgb;
		float hollow = a.b * w.x + b.b * w.y + d.b * w.z;
		vec3 p = vec3(0.0, a.g - 0.5, a.r - 0.5) * w.x + vec3(b.r - 0.5, 0.0, b.g - 0.5) * w.y + vec3(d.r - 0.5, d.g - 0.5, 0.0) * w.z;
		n = normalize(n + p * 2.0 * relief);
		r = clamp(r + (0.6 - hollow) * 0.18 * (1.0 - weave), 0.05, 1.0);
		c *= mix(mix(0.72, 1.08, hollow), hollow * 2.2, weave);
	}
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n, 0.0)).xyz);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float sky = smoothstep(0.0, 0.75, daylight);  // deep in the cockpit the sky cannot be seen: it is not reflected there
	ALBEDO = c * (1.0 + velvet * edge * 2.5) * mix(1.0, mix(0.22, 1.0, sky), metal);
	ROUGHNESS = r;
	METALLIC = metal;
	SPECULAR = shininess * mix(0.12, 0.8, sky);
	CLEARCOAT = varnish * mix(0.2, 1.0, sky);
	CLEARCOAT_ROUGHNESS = 0.05;
	AO = pow(daylight, 1.3) * 0.8;
	AO_LIGHT_AFFECT = 0.25;
	EMISSION = lamp * mix(0.35, 0.9, night);
	LIGHT_BY_SUN((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, shininess);
}
