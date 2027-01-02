shader_type spatial;
// Grass, stabilised gravel, edging and safety surfacing. Keep the texture in metres across tiles.
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/season.gdshaderinc"
#include "res://shaders/wet.gdshaderinc"
uniform sampler2D finish : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color;
uniform bool lawn;

void fragment() {
	vec3 here = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 uv = here.xz * 0.5;
	vec3 grain = mix(texture(finish, uv).rgb, texture(finish, -uv.yx * 0.5).rgb, 0.34);
	vec3 colour = tint;
	float patches = noise_n(here.xz / 8.0, 64.0);
	if (lawn) {
		float clover = noise_n(here.xz * 1.5, 768.0);
		float edge = 0.72 * clover + 0.72 * patches + 0.28 * grain.g;
		if (UV.x < edge) {
			discard;
		}
		colour *= mix(vec3(0.67, 0.81, 0.8), vec3(1.4, 1.04, 1.07), patches);
		colour *= 0.80 + 0.37 * clover;
		float dry = max(autumn * 0.6, snow_cover.x);
		colour = mix(colour, vec3(0.18, 0.14, 0.067), dry);
	}
	float detail = dot(grain / max(textureLod(finish, uv, 12.0).rgb, vec3(0.01)), vec3(0.28, 0.56, 0.16));
	ALBEDO = colour * clamp(detail, 0.42, 1.75) * (0.86 + 0.26 * patches);
	ROUGHNESS = 0.93;
	vec3 n = NORMAL;
	SOAK(here, 0.83, 0.6)
	COVER_WITH_SNOW(here, n)
	LIGHT_BY_SUN(here, SPECULAR);
}
