shader_type canvas_item;
// Keeps only what falls inside a circle of the picture: the small map (mini_map.gd).

uniform vec2 center;
uniform float radius;
varying vec2 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	COLOR.a *= 1.0 - smoothstep(radius - 1.0, radius + 0.5, distance(place, center));
}
