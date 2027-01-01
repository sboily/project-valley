class_name ChaletCarpentry
## What is made of logs around the chalet: fences, posts, piles, boards with letters; and what stops the cars there.

const LOG := Color(0.22, 0.115, 0.05)
const BARK := Color(0.085, 0.062, 0.045)
const CUT := Color(0.40, 0.25, 0.12)  ## the ends of a log


## A round log between two points.
static func add_log(shapes: TexturedShapes, from: Vector3, to: Vector3, radius: float, colour := LOG, sides := 6) -> void:
	var along := (to - from).normalized()
	var across := along.cross(Vector3.RIGHT if absf(along.x) < 0.9 else Vector3.BACK).normalized() * radius
	var up := along.cross(across).normalized() * radius
	var ring: Array[Vector3] = []
	for k in sides:
		ring.append(across * cos(TAU * k / sides) + up * sin(TAU * k / sides))
	for k in sides:
		var a := ring[k]
		var b := ring[(k + 1) % sides]
		shapes.lay("v_wood", [from + a, from + b, to + b, to + a], colour, along)
	for end: Vector3 in [from, to]:
		var disc := PackedVector3Array()
		for k in sides:
			disc.append(end + ring[k if end == to else sides - 1 - k])
		shapes.lay("v_wood", disc, CUT * (colour.r / LOG.r * 0.5 + 0.5), across.normalized())


## Round posts and two rails.
static func add_fence(shapes: TexturedShapes, run: PackedVector3Array) -> void:
	var gone := 0.0
	for k in run.size():
		if k > 0:
			for height: float in [0.48, 0.92]:
				add_log(shapes, run[k - 1] + Vector3.UP * height, run[k] + Vector3.UP * height, 0.055)
			var length := run[k - 1].distance_to(run[k])
			gone += length
			if length > 2.6:
				var count := roundi(length / 2.0)
				for n in range(1, count):
					_add_post(shapes, run[k - 1].lerp(run[k], float(n) / count))
		if k == 0 or k == run.size() - 1 or gone > 1.7:
			gone = 0.0
			_add_post(shapes, run[k])


static func _add_post(shapes: TexturedShapes, foot: Vector3) -> void:
	add_log(shapes, foot + Vector3.DOWN * 0.3, foot + Vector3.UP * 1.05, 0.075)


## Cut into a board: in the axes of the text, +z towards the reader. size: height of the capitals (m).
static func letters(words: String, size: float) -> MeshInstance3D:
	var text := TextMesh.new()
	text.text = words
	text.font = Look.bold(700)
	text.font_size = 48
	text.pixel_size = size / 34.0
	text.depth = 0.008
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.85, 0.80, 0.68)
	var cut := MeshInstance3D.new()
	cut.mesh = text
	cut.material_override = Materials.relight(paint)
	cut.visibility_range_end = ChaletSite.SMALL
	return cut


## What a car cannot go through.
static func add_barrier(body: StaticBody3D, from: Vector3, to: Vector3, height: float, width: float) -> void:
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(width, height, from.distance_to(to) + 0.05)
	shape.basis = Basis.looking_at(to - from)
	shape.position = (from + to) / 2.0 + Vector3.UP * height / 2.0
	body.add_child(shape)
