// The curved surface of a windscreen, and the flat drawing on which its wipers turn. The same formulas are in
// windscreen_shape.gd, which gives the values.
uniform vec3 glass_pillar[3];
uniform vec4 glass_bulge;
uniform vec3 glass_crown;
uniform vec3 glass_origin;
uniform vec3 glass_up = vec3(0.0, 1.0, 0.0);
uniform float glass_height = 1.0;

vec3 glass(float u, float v) {
	vec3 edge = glass_pillar[0] + glass_pillar[1] * v + glass_pillar[2] * v * v;
	vec2 rise = ((glass_bulge.xy + glass_bulge.zw * u * u) * (1.0 - v) + vec2(glass_crown.x + glass_crown.z * 4.0 * (1.0 - v), glass_crown.y) * v) * (1.0 - u * u);
	return vec3(edge.x * u, edge.y + rise.x, edge.z + rise.y);
}

// From the drawing to the glass, by getting closer and closer.
vec3 lay(vec2 drawn) {
	float v = drawn.y / glass_height;
	vec3 p;
	for (int i = 0; i < 5; i++) {
		float side = (glass_pillar[0] + glass_pillar[1] * v + glass_pillar[2] * v * v).x;
		p = glass(clamp(drawn.x / side, -1.0, 1.0), v);
		v += (drawn.y - dot(p - glass_origin, glass_up)) / glass_height;
	}
	return p;
}
