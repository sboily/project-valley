shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, shadows_disabled;
// Rivers, streams and lakes. UV = position in the tile (east, north) in metres.
// Vertex colour: direction of the current (east, north) and strength (0 = still water, 1 = torrent).
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/snow.gdshaderinc"
uniform sampler2D waves : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D background : hint_screen_texture, filter_linear, repeat_disable;

varying vec3 pos;

void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 wave_layer(vec2 p, vec2 v, float texture_scale, float speed) {
	// two phases blended into each other: the pattern follows the current without stretching
	float t = TIME * speed;
	float a = fract(t);
	float b = fract(t + 0.5);
	vec3 n1 = texture(waves, (p - v * a * 3.0) * texture_scale).xyz;
	vec3 n2 = texture(waves, (p - v * b * 3.0) * texture_scale + 0.43).xyz;
	return mix(n1, n2, abs(a * 2.0 - 1.0)) * 2.0 - 1.0;
}

void fragment() {
	float force = COLOR.b;
	vec2 direction = vec2(COLOR.r * 2.0 - 1.0, -(COLOR.g * 2.0 - 1.0));
	direction = length(direction) > 0.2 ? normalize(direction) : vec2(0.7, 0.7);
	vec2 v = direction * mix(0.12, 1.0, force);
	vec2 p = mod(pos.xz, 512.0);
	float dist = length(VERTEX);
	vec3 n = wave_layer(p, v, 0.125, 0.35 + force * 0.9) * 0.55 + wave_layer(p, v, 0.375, 0.5 + force * 1.1) * 0.45;
	n.xy *= mix(0.10, 0.42, force) * mix(1.0, 0.25, smoothstep(40.0, 600.0, dist));
	vec3 nv = normalize((VIEW_MATRIX * vec4(n.x, 1.0, -n.y, 0.0)).xyz);
	// thickness of water crossed by the line of sight
	float d = texture(depth, SCREEN_UV).r;
	vec4 q = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	float ep = max(0.0, -q.z / q.w + VERTEX.z);
	vec2 uv2 = SCREEN_UV + n.xy * 0.05 * clamp(ep, 0.0, 1.0) / max(1.0, dist * 0.08);
	float d2 = texture(depth, uv2).r;
	vec4 q2 = INV_PROJECTION_MATRIX * vec4(uv2 * 2.0 - 1.0, d2, 1.0);
	float ep2 = -q2.z / q2.w + VERTEX.z;
	vec3 underneath = texture(background, ep2 > 0.0 ? uv2 : SCREEN_UV).rgb;
	ep = ep2 > 0.0 ? ep2 : ep;
	vec3 water = mix(vec3(0.030, 0.075, 0.062), vec3(0.085, 0.125, 0.105), force);  // torrents loaded with glacial silt
	float overlay = exp(-ep * mix(0.55, 1.3, force));
	// foam: in the rapids and along the banks
	float t1 = fract(TIME * 0.4);
	float t2 = fract(TIME * 0.4 + 0.5);
	float raw = 0.0;
	for (int i = 0; i < 2; i++) {  // two blended phases, as for the waves
		vec2 d_ = v * (i == 0 ? t1 : t2) * 4.0;
		float g = texture(waves, (p - d_) * 0.47 + float(i) * 0.31).x * 0.45 + texture(waves, (p - d_) * 0.13 + 0.17).y * 0.35 + texture(waves, (p - d_).yx * 0.043).x * 0.2;
		raw += g * (i == 0 ? 1.0 - abs(t1 * 2.0 - 1.0) : 1.0 - abs(t2 * 2.0 - 1.0));
	}
	float foam = 0.75 * smoothstep(0.60 - 0.10 * force, 0.78 - 0.08 * force, raw) * smoothstep(0.35, 0.9, force);
	foam = max(foam, smoothstep(0.35, 0.0, ep) * smoothstep(0.42, 0.62, raw) * mix(0.15, 0.7, force));
	ALBEDO = mix(water, vec3(0.62, 0.66, 0.65), foam * 0.8);
	EMISSION = underneath * overlay * vec3(0.72, 0.86, 0.80) * (1.0 - foam);
	ALBEDO *= 1.0 - overlay * 0.85;
	ALPHA = smoothstep(0.0, 0.10, ep);
	ROUGHNESS = mix(mix(0.04, 0.16, force), 0.7, foam);
	SPECULAR = 0.5;
	if (snow_cover.x > 0.0) {  // high up, still water freezes and snow covers the ice; torrents get an edge of ice
		float m = snow_coat(pos.y);
		float g = noise_n(pos.xz / 16.0, 32.0) * 0.55 + noise_n(pos.xz / 2.0, 256.0) * 0.45;
		float frost = smoothstep(0.35, 0.62, m * 0.75 + (g - 0.5) * 0.55 - force * 0.75 + 0.45 * smoothstep(0.45, 0.0, ep) * smoothstep(0.2, 0.6, m));
		float white = smoothstep(0.42, 0.62, g + m * 0.25);
		ALBEDO = mix(ALBEDO, mix(vec3(0.30, 0.38, 0.42), WHITE, white), frost);
		EMISSION *= 1.0 - frost;
		ROUGHNESS = mix(ROUGHNESS, mix(0.22, 0.75, white), frost);
		nv = normalize(mix(nv, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, frost));
	}
	NORMAL = nv;
	LIGHT_BY_SUN(pos, SPECULAR);
}
