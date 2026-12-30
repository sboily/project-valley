#ifndef FROM_AFAR
#define FROM_AFAR
// How much larger to draw what is here (view), so that it covers as many pixels as asked: seen from the road, two or
// three kilometres away, a pylon would otherwise be thinner than a pixel. size: of the thing (m); most: the limit.
#define PIXEL(HERE) (length(HERE) * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y))
// The same one metre away from the eye; zero in the shadows.
#define PIXEL_AT_ONE_METRE (IN_SHADOW_PASS ? 0.0 : 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y))
#define ENLARGED(HERE, SIZE, PIXELS, MOST) (IN_SHADOW_PASS ? 1.0 : clamp(PIXEL(HERE) * (PIXELS) / (SIZE), 1.0, MOST))
#endif
