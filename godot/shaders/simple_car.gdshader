shader_type spatial;
// Parked cars, traffic and picnic tables. Sheets drawn by "workshop textures": colour, and in alpha the share of paint, which
// takes the tint of the car; then roughness, metal, relief, and in alpha what does not light up.
#define VARNISH
varying float varnish;
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/mirrored.gdshaderinc"
#include "res://shaders/snow.gdshaderinc"
#include "res://shaders/wet.gdshaderinc"
uniform sampler2D board : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D properties : filter_linear_mipmap, repeat_disable;  // roughness, metal, relief, 1 - lamp

instance uniform vec3 tint : source_color = vec3(1.0);  // paint of the cars on the road (that of the parked cars comes from COLOR)
instance uniform float rolling = 0.0;  // 1: it is driving, snow does not hold on it
instance uniform float height = 0.0;  // height of the origin of the part above the ground (wheels)
instance uniform float lights = 0.0;  // 0 off, 1 on, 4 during a headlight flash
instance uniform float stop = 0.0;
instance uniform float hazard = 0.0;  // hazard lights, after a crash

varying float high;
varying float grain;

const float DEEPEST = 0.0638;  // what the whole range of the relief stands for (m)

// Turns the normal as the relief of the sheet does, seen through the slopes from one pixel to the next: needs no tangents.
vec3 embossed(vec3 n, vec3 place, vec2 uv, float level, vec3 across, vec3 down) {
	vec2 rise = vec2(textureGrad(properties, uv + dFdx(uv), dFdx(uv), dFdy(uv)).b, textureGrad(properties, uv + dFdy(uv), dFdx(uv), dFdy(uv)).b) - level;
	rise = sign(rise) * max(abs(rise) - 0.008, 0.0) * DEEPEST;  // less than that is the noise of the compression
	vec3 a = cross(down, n);
	vec3 b = cross(n, across);
	float area = dot(across, a);
	return normalize(abs(area) * n - sign(area) * (rise.x * a + rise.y * b) * smoothstep(50.0, 20.0, -place.z));
}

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
	NORMAL = embossed(NORMAL, VERTEX, UV, p.b, dFdx(VERTEX), dFdy(VERTEX));
	METALLIC = p.g * 0.8;
	ROUGHNESS = clamp(mix(p.r, 0.32, painted * 0.6) + dirty * 0.6, 0.04, 1.0);
	SPECULAR = SHINE(NORMAL, VIEW, mix(0.6, 0.9, painted));
	CLEARCOAT = painted * (1.0 - dirty * 1.6);
	CLEARCOAT_ROUGHNESS = 0.06;
	float lamp = smoothstep(0.7, 0.4, p.a);  // its colour tells which one: red, orange or white
	float red = lamp * step(c.g * 12.0, c.r);
	float orange = lamp * step(c.g * 2.5, c.r) - red;
	EMISSION = red * vec3(1.0, 0.012, 0.008) * (0.45 * min(lights, 1.0) + 2.4 * stop) + (lamp - red - orange) * vec3(1.0, 0.97, 0.9) * 5.0 * lights;
	EMISSION += orange * vec3(1.0, 0.30, 0.012) * 6.0 * hazard * step(fract(TIME * 1.4), 0.5);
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
