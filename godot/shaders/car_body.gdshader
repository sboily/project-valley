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

varying float high;
varying vec3 local_pos;

void vertex() {
	high = VERTEX.y;
	local_pos = VERTEX;
}

void fragment() {
	CLEAR_SLOT(local_pos, false)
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
	} else {
		ALBEDO = vec3(0.035, 0.035, 0.038);
		ROUGHNESS = 0.95;
		SPECULAR = 0.2;
		varnish = 0.0;
	}
	AO = mix(0.4, 1.0, smoothstep(0.1, 0.45, high));
	LIGHT_BY_SUN((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, 0.5);
}
