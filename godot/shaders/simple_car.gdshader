shader_type spatial;
// Parked cars and furniture. Sheet: colour, and in alpha the share of bodywork that takes the tint of the car.
#define VARNISH
varying float varnish;
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/snow.gdshaderinc"
#include "res://shaders/wet.gdshaderinc"
uniform sampler2D board : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D properties : filter_linear_mipmap, repeat_disable;  // roughness, metal

instance uniform vec3 tint : source_color = vec3(1.0);  // paint of the cars on the road (that of the parked cars comes from COLOR)
instance uniform float rolling = 0.0;  // 1: it is driving, snow does not hold on it
instance uniform float height = 0.0;  // height of the origin of the part above the ground (wheels)
instance uniform float lights = 0.0;  // 0 off, 1 on, 4 during a headlight flash
instance uniform float stop = 0.0;
instance uniform float hazard = 0.0;  // hazard lights, after a crash

varying float high;
varying float grain;

void vertex() {
	high = VERTEX.y + height;
	grain = fract(sin(dot(MODEL_MATRIX[3].xz, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec4 c = texture(board, UV);
	vec4 p = texture(properties, UV);
	float painted = smoothstep(0.35, 0.65, c.a);
	vec3 base = mix(c.rgb, c.rgb * COLOR.rgb * tint, painted);
	// road dust, thicker on the lower body
	float dirty = (0.10 + 0.35 * grain) * smoothstep(0.95, 0.15, high) * (1.0 - 0.6 * p.g);
	ALBEDO = mix(base, vec3(0.20, 0.18, 0.15), dirty);
	METALLIC = p.g * 0.8;
	ROUGHNESS = clamp(mix(p.r, 0.32, painted * 0.6) + dirty * 0.6, 0.04, 1.0);
	SPECULAR = 0.5;
	CLEARCOAT = painted * (1.0 - dirty * 1.6);
	CLEARCOAT_ROUGHNESS = 0.06;
	float red = (1.0 - painted) * step(0.15, c.r) * step(c.g * 6.0, c.r);
	float headlight = (1.0 - painted) * step(0.4, c.g) * smoothstep(0.27, 0.33, p.g) * smoothstep(0.43, 0.37, p.g);
	EMISSION = red * vec3(1.0, 0.03, 0.02) * (0.7 * min(lights, 1.0) + 5.0 * stop) + headlight * vec3(1.0, 0.97, 0.9) * 5.0 * lights;
	float orange = (1.0 - painted) * step(0.3, c.r) * step(c.b * 4.0, c.g) * step(c.g * 1.8, c.r);
	EMISSION += orange * vec3(1.0, 0.38, 0.03) * 9.0 * hazard * step(fract(TIME * 1.4), 0.5);
	AO = mix(0.35, 1.0, smoothstep(0.1, 0.55, high));
	vec3 here = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (snow_cover.x > 0.0) {
		float white = snow_on_top(here, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz) * (1.0 - 0.94 * rolling);
		white = max(white, dirty * 1.3 * rolling * road_snow(here));  // splashes on the lower body
		ALBEDO = mix(ALBEDO, WHITE, white);
		ROUGHNESS = mix(ROUGHNESS, 0.75, white);
		METALLIC *= 1.0 - white;
		CLEARCOAT *= 1.0 - white;
	}
	SOAK(here, 0.92, 0.5)
	varnish = CLEARCOAT;
	LIGHT_BY_SUN(here, SPECULAR);
}
