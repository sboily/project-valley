shader_type spatial;
// Skiers sitting on a chairlift, all those of one chair in one shape. INSTANCE_CUSTOM.x: place of the chair on the loop, from
// 0 to 1. UV2.x: seat. See lift_carriers.gd; COLOR and UV: as in skier.gdshader.
#include "res://shaders/lighting.gdshaderinc"
#include "res://shaders/lift_motion.gdshaderinc"
#include "res://shaders/ski_clothes.gdshaderinc"
uniform float crowd = 0.0;  // share of the skiers of a fine day who are there (0 to 1)
const float TAKEN = 0.8;  // share of the seats on such a day
const vec2 WAY_UP = vec2(0.012, 0.485);  // part of the loop where they sit: they get off at the top

void vertex() {
	float seed = own(INSTANCE_CUSTOM.x + float(first) * 0.013, UV2.x);
	float along = place_on_loop(INSTANCE_CUSTOM.x) / float(points);
	bool shown = own(seed, 1.0) < crowd * TAKEN && along > WAY_UP.x && along < WAY_UP.y;
	DRESS(seed);
	if (shown) {
		hang(INSTANCE_CUSTOM.x, MODELVIEW_MATRIX, PIXEL_AT_ONE_METRE, VERTEX, NORMAL);
	} else {
		VERTEX = point(0);
	}
}

void fragment() {
	ALBEDO = CLOTHES(COLOR);
	METALLIC = UV.x;
	ROUGHNESS = UV.y;
	SPECULAR = 0.4;
	LIGHT_BY_SUN((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, SPECULAR);
}
