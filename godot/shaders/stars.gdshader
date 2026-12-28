shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
// The stars of the Yale catalogue: a small sharp point for each star, in its place, in its colour, twinkling all the
// more when it is low.
uniform sampler2D clouds : filter_linear_mipmap, repeat_enable;
uniform mat3 to_sky;  // star axes -> game axes
uniform float force = 0.0;
uniform float coverage = 0.0;
uniform vec3 moon = vec3(0.0, -1.0, 0.0);
uniform float sharpness = 1.0;  // share of the screen resolution actually computed

varying flat vec3 tint;

void vertex() {
	vec3 d = to_sky * INSTANCE_CUSTOM.xyz;
	float m = INSTANCE_CUSTOM.w;
	float screen = VIEWPORT_SIZE.y / 1080.0;
	// a star six times brighter is not six times wider: the size hardly follows, brightness does the rest
	float luma = pow(10.0, -0.4 * (m - 3.0) * 0.86);
	float radius = (1.25 + 0.75 * clamp((3.2 - m) / 4.5, 0.0, 1.2)) * max(screen, 0.75);
	float high = max(d.y, 0.0);
	float ext = exp(-0.16 / max(high + 0.03, 0.03)) / exp(-0.16);
	float s = fract(sin(float(INSTANCE_ID) * 12.9898) * 43758.5453);
	float vivid = mix(0.55, 0.10, smoothstep(0.05, 0.8, high));
	float sparkles = 1.0 + vivid * (sin(TIME * (5.0 + 7.0 * s) + s * 40.0) * 0.6 + sin(TIME * (11.0 + 9.0 * s) + s * 90.0) * 0.4);
	vec2 u = vec2(atan(d.x, -d.z) / TAU + 0.5, acos(clamp(d.y, 0.0, 1.0)) / (PI * 0.5));
	float o = coverage < 0.01 ? 0.0 : clamp((textureLod(clouds, u, 1.0).r - (1.0 - coverage)) / max(coverage, 0.05), 0.0, 1.0);
	float vu = force * luma * ext * sparkles * (1.0 - o) * step(0.0, d.y) * step(dot(d, moon), 0.99995);
	tint = mix(vec3(1.0), COLOR.rgb, 0.8) * vu * 0.9;
	vec4 p = PROJECTION_MATRIX * vec4(mat3(VIEW_MATRIX) * d, 1.0);
	p.xy += VERTEX.xy * 2.0 * radius * 2.2 / VIEWPORT_SIZE * p.w;
	p.z = 1e-8 * p.w;  // behind all the mountains
	POSITION = vu < 0.004 ? vec4(2.0, 2.0, 2.0, 1.0) : p;
	UV = VERTEX.xy * 2.2;
}

void fragment() {
	float r2 = dot(UV, UV);
	ALBEDO = tint * exp(-r2 * 1.9) * smoothstep(4.84, 3.0, r2);
}
