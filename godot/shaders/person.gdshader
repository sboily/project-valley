shader_type spatial;
render_mode cull_disabled, diffuse_burley;
// A passer-by: the graphics card bends the figure, from the picture that holds what each motion does to each bone.
// See src/people/figures.gd. CUSTOM0: four bones; CUSTOM1: their weights.
#include "res://shaders/lighting.gdshaderinc"
uniform sampler2D sheet : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D motions : filter_nearest, repeat_disable;  // one row per picture, three texels per bone
instance uniform vec4 pose = vec4(0.0);  // row of the motion, row of the previous one, share of the latter, lightness

vec4 part_of(int column, float row) {
	int before = int(row);
	return mix(texelFetch(motions, ivec2(column, before), 0), texelFetch(motions, ivec2(column, before + 1), 0), row - float(before));
}

vec4 line_of(int column) {
	vec4 line = part_of(column, pose.x);
	return pose.z > 0.0 ? mix(line, part_of(column, pose.y), pose.z) : line;
}

void vertex() {
	ivec4 bones = ivec4(round(CUSTOM0 * 255.0));
	vec4 x = vec4(0.0);
	vec4 y = vec4(0.0);
	vec4 z = vec4(0.0);
	for (int k = 0; k < 4; k++) {
		if (CUSTOM1[k] > 0.0) {
			x += line_of(bones[k] * 3) * CUSTOM1[k];
			y += line_of(bones[k] * 3 + 1) * CUSTOM1[k];
			z += line_of(bones[k] * 3 + 2) * CUSTOM1[k];
		}
	}
	vec4 place = vec4(VERTEX, 1.0);
	VERTEX = vec3(dot(x, place), dot(y, place), dot(z, place));
	NORMAL = normalize(vec3(dot(x.xyz, NORMAL), dot(y.xyz, NORMAL), dot(z.xyz, NORMAL)));
}

void fragment() {
	vec4 colour = texture(sheet, UV);
	ALBEDO = colour.rgb * pose.w;
	ALPHA = colour.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ROUGHNESS = 0.8;
	SPECULAR = 0.3;
	LIGHT_BY_SUN((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, SPECULAR);
}
