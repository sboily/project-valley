// What shiny bodywork reflects. The sky picture that Godot reflects knows neither the mountains nor the trees along the
// road: without them, cars look like plastic. Here they darken the reflections close to the horizon, in a band with an uneven
// edge. SHINE(N, V, STRENGTH): value for SPECULAR; N: normal and V: direction of the eye, as in fragment(). To be used only
// there.
float shine_under_ridges(vec3 r) {
	float round_about = atan(r.x, r.z);
	float ridge = 0.20 + 0.07 * sin(round_about * 3.0 + 0.7) + 0.035 * sin(round_about * 8.0 + 2.1) + 0.015 * sin(round_about * 23.0);
	return mix(0.34, 1.0, smoothstep(ridge - 0.03, ridge + 0.03, r.y)) * mix(0.8, 1.0, smoothstep(0.0, -0.25, r.y));
}

#define SHINE(N, V, STRENGTH) ((STRENGTH) * shine_under_ridges(mat3(INV_VIEW_MATRIX) * reflect(-(V), N)))

// Metallic paint: lighter facing the eye, darker as the surface turns away.
float metallic_paint(float facing) {
	return mix(0.58, 1.12, pow(clamp(facing, 0.0, 1.0), 1.4));
}

// Flakes of metal that catch the light, up close only. p: place on the bodywork (m).
float flakes(vec3 p, float distance_to_eye) {
	vec3 cell = floor(p * 900.0);
	float grain = fract(sin(dot(cell, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	return smoothstep(0.90, 1.0, grain) * smoothstep(4.0, 1.0, distance_to_eye);
}
