shader_type spatial;
// Granite slabs. Measure the joints in metres, independent of the width of the pavement.
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/snow.gdshaderinc"
#include "res://shaders/wet.gdshaderinc"
uniform sampler2D stone : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec2 plan;

void vertex() {
	plan = VERTEX.xz * vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[2].xyz));
}

void fragment() {
	vec3 here = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 grid = plan / vec2(0.75, 0.5);
	vec2 blur = max(fwidth(grid), vec2(0.001));
	grid.x += 0.5 * mod(floor(grid.y), 2.0);
	vec2 gap = abs(fract(grid + 0.5) - 0.5);
	vec2 seam = clamp((0.009 - gap) / blur + 0.5, 0.0, 1.0) * min(vec2(1.0), 0.025 / blur);
	float shade = fract(sin(dot(floor(grid), vec2(13.13, 57.31))) * 15942.8);
	vec3 grain = texture(stone, here.xz * 0.55).rgb;
	ALBEDO = COLOR.rgb * (0.67 + 0.15 * shade + grain) * (1.0 - 0.43 * max(seam.x, seam.y));
	ROUGHNESS = 0.84;
	vec3 n = NORMAL;
	SOAK(here, 0.87, 0.54)
	COVER_WITH_SNOW(here, n)
	LIGHT_BY_SUN(here, SPECULAR);
}
