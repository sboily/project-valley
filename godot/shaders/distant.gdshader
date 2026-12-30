shader_type spatial;
// Mountains far away: aerial photo, lit by the terrain measured every 8 m (ledges, gullies, ridges that the mesh does
// not have).
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/season.gdshaderinc"
#include "res://shaders/wet.gdshaderinc"
#include "res://shaders/terrain.gdshaderinc"
uniform sampler2D photo : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D relief : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D rock_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float brightness = 0.6;

varying vec3 pos;
varying vec3 nor;

void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	nor = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 rf = texture(relief, UV).rgb;
	vec2 nr = (rf.rg * 2.0 - 1.0) * 1.1;
	vec3 n = normalize(mix(normalize(nor), vec3(nr.x, sqrt(max(1.0 - dot(nr, nr), 0.02)), nr.y), 0.9));
	vec3 ph = texture(photo, UV).rgb * vec3(brightness, brightness, brightness * 0.82);
	float cold = 0.0;
	if (autumn + snow_cover.x > 0.0) {
		vec3 blur = textureLod(photo, UV, 2.0).rgb * vec3(brightness, brightness, brightness * 0.82);
		vec2 cv = cover(pos);
		float t = noise(pos.xz / 32.0, 16.0) * 0.6 + noise(pos.xz / 16.0, 32.0) * 0.4;
		ph = turn_russet(ph, blur, pos, cv, t);
		if (snow_cover.x > 0.0) {
			float m = snow_coat(pos.y) + (t - 0.5) * 0.45 + (noise(pos.xz / 128.0, 4.0) - 0.5) * 0.3 - n.z * 0.18;
			cold = smoothstep(0.0, 0.34, m) * smoothstep(0.38, 0.74, n.y + (t - 0.5) * 0.30 + 0.10 * m + (rf.b - 0.5) * -0.25);
			ph = whiten(ph, blur, cv, cold, t);
			float inside_run = inside_ski_run(pos);
			float run = smoothstep(-0.5, 0.5, inside_run);
			ph = mix(ph, groomed_snow(pos, inside_run), run);
			cold = max(cold, run);
		}
	}
	// rock faces: grain of the rock, at two scales, projected on three sides
	float w = smoothstep(0.16, 0.36, 1.0 - n.y);
	if (w > 0.01) {
		vec3 p = pow(abs(normalize(nor)), vec3(4.0));
		p /= p.x + p.y + p.z;
		float avg = dot(textureLod(rock_a, vec2(0.0), 11.0).rgb, vec3(0.33));
		float g = 0.0;
		for (int i = 0; i < 2; i++) {
			float e = i == 0 ? 0.03125 : 0.0078125;
			g += dot(texture(rock_a, pos.zy * vec2(1, -1) * e).rgb * p.x + texture(rock_a, pos.xz * e).rgb * p.y + texture(rock_a, pos.xy * vec2(1, -1) * e).rgb * p.z, vec3(0.33)) / avg * 0.5;
		}
		ph *= mix(1.0, clamp(g, 0.45, 1.8), w * 0.75 * (1.0 - 0.8 * cold));
	}
	ph *= mix(mix(0.6, 1.32, smoothstep(0.1, 0.9, rf.b)), mix(0.82, 1.06, smoothstep(0.1, 0.9, rf.b)), cold);
	if (pos.y > 2300.0 && cold < 0.99) {
		vec3 raw_value = texture(photo, UV).rgb;
		ph = mix(ph, ice(raw_value) * mix(0.85, 1.08, smoothstep(0.2, 0.8, rf.b)), snow(raw_value, pos.y) * (1.0 - cold));
		ph = mix(ph, vec3(0.74, 0.77, 0.81) * mix(0.85, 1.08, smoothstep(0.2, 0.8, rf.b)), powder(pos.y, n, noise(pos.xz / 16.0, 32.0) * 0.6 + noise(pos.xz / 64.0, 8.0) * 0.4) * 0.85);
	}
	ALBEDO = ph * mix(1.0, 0.76, water_at(pos));
	AO = mix(0.55, 1.0, smoothstep(0.05, 0.5, rf.b));
	ROUGHNESS = 0.97;
	SPECULAR = 0.3;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	LIGHT_BY_SUN(pos, SPECULAR);
}
