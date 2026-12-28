// Functions shared by the ground and the grass: a tuft takes exactly the colour of the ground it grows on.
// All periods divide 512 m: the recentring of the world stays invisible.
float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p, float period) {
	vec2 i = floor(p);
	vec2 f = smoothstep(0.0, 1.0, fract(p));
	vec4 c = vec4(hash(mod(i, period)), hash(mod(i + vec2(1, 0), period)), hash(mod(i + vec2(0, 1), period)), hash(mod(i + vec2(1, 1), period)));
	return mix(mix(c.x, c.y, f.x), mix(c.z, c.w, f.x), f.y);
}

// Aerial photos have a blue veil: this brings back the colours seen from the ground.
vec3 correct(vec3 p, float brightness) {
	p *= brightness * vec3(1.03, 1.0, 0.78);
	return max(mix(vec3(dot(p, vec3(0.3, 0.6, 0.1))), p, 1.25), vec3(0.002));
}

// Detail level at which the photo is blurred over about 7 m, whatever its size (1024 or 2048 pixels per tile).
float blur_level(sampler2D photo) {
	return log2(float(textureSize(photo, 0).x) * 0.0118);
}

// Share of grass from the aerial photo.
float greenness(vec3 blur, float wide_scale) {
	return smoothstep(0.02, 0.10, (2.0 * blur.g - blur.r - blur.b) / (blur.r + blur.g + blur.b + 0.001) + (wide_scale - 0.5) * 0.05);
}

// High mountains: short turf, patches of earth, scree.
float mountain(float altitude) {
	return smoothstep(1050.0, 1650.0, altitude);
}

// Dry pastures of the pass: at the bottom of the valleys and on the first slopes, the grass stays green.
float dryness(float altitude) {
	return smoothstep(1400.0, 1950.0, altitude);
}

// Snow and ice of the glaciers: very light on the raw aerial photo, or clearly blue in the shade.
float snow(vec3 raw_value, float altitude) {
	float pale = smoothstep(0.46, 0.70, min(raw_value.r, raw_value.b));
	float shaded = smoothstep(1.25, 1.7, raw_value.b / max(raw_value.r, 0.01)) * smoothstep(0.15, 0.30, raw_value.b);
	return max(pale, shaded) * smoothstep(2300.0, 2600.0, altitude);
}

// First snow of autumn, powdering the summits; steep rock and sheltered hollows stay bare. n: normal, grain: noise.
float powder(float altitude, vec3 n, float grain) {
	return autumn * smoothstep(2650.0, 3050.0, altitude + (grain - 0.5) * 420.0 - n.z * 160.0) * smoothstep(0.50, 0.80, n.y + (grain - 0.5) * 0.25);
}

// Their colour: white, greyer and bluer in the crevasses.
vec3 ice(vec3 raw_value) {
	float l = clamp(dot(raw_value, vec3(0.3, 0.5, 0.2)), 0.0, 1.0);
	return mix(vec3(0.30, 0.38, 0.47), vec3(0.76, 0.79, 0.82), smoothstep(0.12, 0.85, l));
}

// Colour of the grass: green in the valley, mixed with straw at altitude, in patches of a few metres; yellowed and
// russet in autumn.
vec3 lawn(vec3 actual, float wide_scale, float mean, float sec, float bank) {
	vec3 greenery = mix(vec3(0.048, 0.078, 0.018), vec3(0.090, 0.098, 0.032), smoothstep(0.35, 0.8, wide_scale * 0.6 + mean * 0.4));
	greenery = mix(greenery, vec3(0.122, 0.108, 0.046), sec * smoothstep(0.42, 0.78, mean * 0.55 + wide_scale * 0.45) * 0.75);
	if (autumn > 0.0) {
		float t = wide_scale * 0.55 + mean * 0.45;
		vec3 wilted = mix(mix(vec3(0.098, 0.100, 0.030), vec3(0.150, 0.118, 0.045), smoothstep(0.35, 0.65, t)), mix(vec3(0.152, 0.117, 0.056), vec3(0.128, 0.078, 0.036), smoothstep(0.45, 0.75, t)), sec);
		greenery = mix(greenery, wilted, autumn * mix(0.55, 0.95, sec));
	} else if (snow_cover.x > 0.0) {  // winter grass: flattened, washed out, still a little green in the plain
		float t = wide_scale * 0.55 + mean * 0.45;
		greenery = mix(greenery, mix(mix(vec3(0.088, 0.088, 0.034), vec3(0.128, 0.110, 0.055), smoothstep(0.35, 0.65, t)), vec3(0.135, 0.108, 0.062), sec), mix(0.70, 0.98, sec));
	}
	vec3 c = mix(mix(actual * 0.85, greenery, 0.5), greenery, bank * 0.75);
	c.b = min(c.b, c.g * 0.5);  // never bluish grass, even under a veiled photo
	return c;
}
