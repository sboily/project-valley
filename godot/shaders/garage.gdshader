shader_type spatial;
// Interior, trim and lamps of the garage cars. Sheets written by "workshop garage": colour; roughness and metal;
// lamps (red: rear light, green: turn signal, blue: headlight).
#include "res://shaders/lighting.gdshaderinc"
uniform sampler2D color : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D properties : filter_linear_mipmap;
uniform sampler2D lamps : filter_linear_mipmap, hint_default_black;
uniform float lights = 0.0;  // 0 off, 1 on
uniform float stop = 0.0;
uniform float light_value = 1.0;  // lightens the sheets that are too dark
uniform float ground = 0.12;  // below this height (m), the underside of the body stays in shadow

uniform vec4 lens = vec4(0.0);  // headlight without a lamp sheet (old truck): place and radius of the glass

#include "res://shaders/cabin.gdshaderinc"
#include "res://shaders/turn_signal.gdshaderinc"
#include "res://shaders/dents.gdshaderinc"

varying vec3 local_pos;
varying float high;
varying float underneath;

void vertex() {
	local_pos = VERTEX;
	high = VERTEX.y;
	underneath = NORMAL.y;
	DENT(VERTEX, NORMAL);
}

void fragment() {
	CLEAR_SLOT(local_pos, true)
	vec4 p = texture(properties, UV);
	vec3 l = texture(lamps, UV).rgb;
	float orange = max(smoothstep(0.25, 0.6, l.g - l.b), added_lamp(local_pos));  // painted yellow in the picture, or added
	float front = smoothstep(1.0, 1.2, local_pos.z);
	l.b = max(l.b, l.r) * front;  // at the front, everything lights up white; at the rear, red; nothing on the sides
	l.r *= smoothstep(-1.0, -1.2, local_pos.z);
	if (distance(vec3(abs(local_pos.x), local_pos.yz), lens.xyz) < lens.w) l.b = 1.0;
	ALBEDO = texture(color, UV).rgb * light_value;
	ROUGHNESS = clamp(p.r, 0.06, 1.0);
	METALLIC = p.g;
	SPECULAR = 0.45;
	float left = lamp_left(local_pos);
	ALBEDO *= (1.0 - 0.75 * l.b * (1.0 - left)) * (1.0 - 0.45 * battered * dent_noise(local_pos * 22.0));
	l.b *= left;
	float lit = max(max(l.r, l.b), orange);
	l *= 1.0 - orange;
	ROUGHNESS = mix(ROUGHNESS, 0.15, lit);
	EMISSION = l.r * vec3(1.0, 0.012, 0.008) * (0.03 + 0.45 * lights + 2.2 * stop) + l.b * vec3(1.0, 0.97, 0.9) * (0.05 + 5.0 * lights);
	EMISSION += ORANGE * orange * (0.03 + 7.0 * on_side(local_pos.x));
	AO = mix(1.0, 0.25, smoothstep(-0.3, -0.9, underneath) * smoothstep(ground + 0.35, ground, high));
	LIGHT_BY_SUN((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, SPECULAR);
}
