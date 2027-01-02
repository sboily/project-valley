extends RefCounted
## The three timber footbridges, the landing and the small island chalet.

const OAK := Color("754b36")
const SLATS := Color("9c7252")
const METAL := Color("30463f")
const TILES := Color("70483c")
const LIGHT := Color("c49460")


static func deck(b: StreetBlocks, length: float, rise: float, bridge: bool) -> void:
	var base := b.frame
	var width := 1.86 if bridge else 2.64
	var count := ceili(length / 1.3)
	for i in count:
		var t := float(i) / count - 0.5
		var u := float(i + 1) / count - 0.5
		var crown := 0.53 if bridge else 0.0
		var a := t * rise + crown * (1.0 - 4.0 * t * t)
		var c := u * rise + crown * (1.0 - 4.0 * u * u)
		var width_x := Vector2(length / count, c - a).length()
		for side in [-1, 1]:
			b.frame = base
			var z: float = side * (0.5 * width - 0.096)
			if bridge:
				b.post(length * t, a + 0.51, z, 0.086, 1.18, METAL)
				if i == count - 1:
					b.post(length * u, c + 0.51, z, 0.086, 1.18, METAL)
			if i % 3 == 1 or i == count - 1:
				b.post(length * t, a - 1.49, z * 0.85, 0.19, 3, OAK)
		b.frame = base * Transform3D(Basis(Vector3.BACK, atan2(c - a, length / count)), Vector3((t + u) * length / 2, (a + c) / 2, 0))
		for side in [-1, 1]:
			var z: float = side * (0.5 * width - 0.096)
			b.box(0, -0.15, z, width_x + 0.018, 0.2, 0.18, OAK)
			if bridge:
				for y in [0.24, 0.64, 1.05]:
					b.box(0, y, z, width_x + 0.02, 0.052, 0.055, METAL)
				b.box(0, 1.1, z, width_x + 0.02, 0.069, 0.119, SLATS)
				b.solid(Vector3(0, 0.55, z), Vector3(width_x, 1.1, 0.1))
		for plank in 6:
			var shade := SLATS.lightened(0.026 * ((i + plank * 3) % 5))
			b.box((plank - 2.5) * width_x / 6, -0.039, 0, width_x / 6 - 0.005, 0.08, width, shade)
		b.solid(Vector3(0, -0.12, 0), Vector3(width_x + 0.01, 0.24, width))


static func pavilion(b: StreetBlocks) -> void:
	var base := b.frame
	b.solid(Vector3(0, 1.15, 0), Vector3(3.63, 3.67, 4.31))
	b.box(0, -0.74, 0, 3.78, 1.86, 4.41, Color("ad9f87"), "masonry")
	b.box(0, 1.48, 0, 3.45, 2.68, 4.09, OAK)
	for side in [-1, 1]:
		b.frame = base.rotated_local(Vector3.UP, side * PI / 2)
		for i in 22:
			b.box((i - 10.5) * 0.184, 1.5, 1.746, 0.16, 2.66, 0.064, SLATS if i % 4 else OAK)
		for x in [-1.04, 1.04]:
			b.box(x, 1.65, 1.81, 0.96, 1.42, 0.091, LIGHT)
			b.box(x, 1.65, 1.87, 0.8, 1.27, 0.052, METAL)
			b.box(x, 1.65, 1.91, 0.058, 1.26, 0.05, OAK)
			b.box(x, 1.65, 1.91, 0.79, 0.064, 0.05, OAK)
		b.box(0, 3.43, 1.07, 4.92, 0.18, 2.76, TILES, "trim", 0.65)
		for j in 10:
			b.box(0, 2.69 + j * 0.166, 2.20 - j * 0.219, 4.93, 0.048, 0.32, TILES.darkened(0.13 * (j % 2)), "trim", 0.57)
		b.box(0, 2.59, 2.15, 5.02, 0.16, 0.13, OAK)
		b.frame = base.rotated_local(Vector3.UP, PI if side < 0 else 0.0)
		for i in 19:
			var height := 4.04 - 0.14 * absf(i - 9)
			b.box((i - 9) * 0.18, 0.18 + height * 0.5, 2.06, 0.16, height, 0.07, OAK if i % 3 else SLATS)
		b.box(0, 1.24, 2.105, 1.48, 2.27, 0.12, LIGHT)
		b.box(0, 1.21, 2.183, 1.29, 2.16, 0.068, Color("382a22"))
		b.box(0, 0.19, 2.29, 2.18, 0.32, 0.84, StreetBlocks.KERB, "stone")
		for x in [-1.55, 1.55]:
			b.box(x, 1.51, 2.13, 0.14, 2.78, 0.14, LIGHT)
	b.frame = base.translated_local(Vector3(0, 0, -0.75))
	b.box(0, 4.22, 0, 1.82, 1.77, 1.82, OAK)
	for i in 4:
		b.frame = b.frame.rotated_local(Vector3.UP, PI / 2)
		b.box(0, 4.51, 0.921, 1.48, 0.76, 0.08, Color("352e27"))
		for j in 5:
			b.box(0, 4.22 + 0.155 * j, 1, 1.58, 0.052, 0.15, SLATS, "trim", 0.32)
	for i in 8:
		var size := 2.91 - i * 0.31
		b.box(0, 5.06 + i * 0.116, 0, size, 0.14, size, TILES, "coping")
	b.post(0, 6.1, 0, 0.14, 0.42, METAL)
