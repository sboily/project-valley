shader_type spatial;
render_mode cull_disabled;
// Bodywork of the garage cars: varnished paint outside, dark trim as seen from inside.
#define VARNISH
varying float varnish;
#include "res://shaders/lighting.gdshaderinc"
uniform sampler2D color : source_color, filter_linear_mipmap_anisotropic, hint_default_white;
uniform vec3 tint : source_color = vec3(0.5);
uniform float metal = 0.35;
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
		ALBEDO = mix(vec3(0.02), tint * c, painted);
		METALLIC = metal * painted;
		ROUGHNESS = mix(0.6, 0.32, painted);
		CLEARCOAT = painted;
		CLEARCOAT_ROUGHNESS = 0.04;
	} else {
		ALBEDO = vec3(0.035, 0.035, 0.038);
		ROUGHNESS = 0.95;
		SPECULAR = 0.2;
	}
	AO = mix(0.4, 1.0, smoothstep(0.1, 0.45, high));
	varnish = CLEARCOAT;
	LIGHT_BY_SUN((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, SPECULAR);
}
