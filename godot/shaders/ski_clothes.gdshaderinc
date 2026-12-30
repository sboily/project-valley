// What skiers wear: each one has their own colours, drawn from a number of their own (0 to 1).
const vec3 JACKETS[10] = vec3[](vec3(0.55, 0.02, 0.02), vec3(0.02, 0.10, 0.42), vec3(0.75, 0.42, 0.02), vec3(0.02, 0.30, 0.34), vec3(0.03),
		vec3(0.62, 0.14, 0.01), vec3(0.24, 0.42, 0.03), vec3(0.20, 0.03, 0.26), vec3(0.62, 0.06, 0.22), vec3(0.55, 0.56, 0.58));
const vec3 TROUSERS[5] = vec3[](vec3(0.02), vec3(0.09, 0.10, 0.12), vec3(0.02, 0.04, 0.13), vec3(0.32, 0.25, 0.16), vec3(0.45, 0.03, 0.03));
const vec3 HELMETS[5] = vec3[](vec3(0.03), vec3(0.62), vec3(0.45, 0.02, 0.02), vec3(0.03, 0.14, 0.4), vec3(0.55, 0.35, 0.02));

varying flat vec3 jacket;
varying flat vec3 trousers;
varying flat vec3 helmet;

float own(float seed, float which) {
	return fract(sin(seed * 917.3 + which * 78.233) * 43758.5453);
}

// In vertex().
#define DRESS(SEED) \
	jacket = JACKETS[int(own(SEED, 5.0) * 9.99)] * (0.7 + 0.6 * own(SEED, 6.0)); \
	trousers = TROUSERS[int(pow(own(SEED, 7.0), 1.6) * 4.99)]; \
	helmet = HELMETS[int(own(SEED, 8.0) * 4.99)]

// In fragment(). PAINTED: square root of the colour, and which one is to be chosen, see skiers.gd.
#define CLOTHES(PAINTED) ((PAINTED).a < 0.2 ? (PAINTED).rgb * (PAINTED).rgb : (PAINTED).a < 0.5 ? jacket : (PAINTED).a < 0.7 ? trousers : helmet)
