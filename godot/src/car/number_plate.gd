class_name NumberPlate
extends RefCounted
## French number plates: "AB-123-CD" in black on white, a blue band on each side, the country and the department. Each
## plate is a small mesh put together from the pictures of the characters ("workshop number-plates").

const SIZE := Vector2(0.52, 0.11)  ## (m)
const LONGEST := 9  ## characters
const LETTERS := "ABCDEFGHJKLMNPQRSTVWXYZ"  ## of the plates given by the state: no I, O nor U
const CHARACTERS := "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789- "  ## in the order of the picture
const SMALL := "0123456789AB"  ## then those of the department
const COUNTRY := 60  ## cells of the picture: blue bands, then the black of the holder
const REGION := 61
const HOLDER := 62
const COLUMNS := 16
const ROWS := 4
const BAND := 0.044  ## width of the blue bands (m)
const ADVANCE := 0.046  ## width of a character (m)
const DASH := 0.028  ## and of a hyphen or a space (m)
const EDGE := 0.007  ## of the holder around the plate (m)
const THICKNESS := 0.012  ## of the plate and its holder (m)
## Where the cars seen around here come from.
const NEARBY: Array[String] = ["38", "38", "38", "05", "05", "73", "69", "26", "74", "07", "13", "75", "84", "42", "01", "63"]

static var _surface: Material


## The plate, in the given places: middle of its back, z axis outwards.
static func mesh(text: String, department: String, places: Array[Transform3D]) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for place in places:
		_add_holder(tool, place)
		for cell in cells(text, department):
			var area: Rect2 = cell[0]
			var z := THICKNESS + (0.0006 if cell[2] else 0.0)
			var low := area.position - SIZE / 2.0
			var high := area.end - SIZE / 2.0
			_add_face(tool, place, [Vector3(low.x, low.y, z), Vector3(low.x, high.y, z), Vector3(high.x, high.y, z), Vector3(high.x, low.y, z)], cell[1])
	tool.generate_tangents()
	var plate := tool.commit()
	plate.surface_set_material(0, surface())
	return plate


## What a plate is made of, from left to right: place on it (m, from its lower left corner), part of the picture (shares, y
## downwards), and whether it is laid over another piece.
static func cells(text: String, department: String) -> Array[Array]:
	var widths: Array[float] = []
	var used := 0.0
	for c in text:
		widths.append(DASH if c in "- " else ADVANCE)
		used += widths[-1]
	var margin := (SIZE.x - 2.0 * BAND - used) / 2.0
	var blank := CHARACTERS.find(" ")
	var found: Array[Array] = [_cell(0.0, BAND, COUNTRY), _cell(BAND, margin, blank)]
	var x := BAND + margin
	for i in text.length():
		found.append(_cell(x, widths[i], CHARACTERS.find(text[i])))
		x += widths[i]
	found.append(_cell(x, margin, blank))
	found.append(_cell(SIZE.x - BAND, BAND, REGION))
	for i in mini(department.length(), 2):
		var figure := Rect2(SIZE.x - BAND * (0.92 - 0.42 * i), SIZE.y * 0.08, BAND * 0.42, SIZE.y * 0.36)
		found.append([figure, _picture_of(CHARACTERS.length() + SMALL.find(department[i]), 1.0), true])
	return found


## A cell as high as the plate.
static func _cell(x: float, width: float, picture: int) -> Array:
	var narrow := minf(width / ADVANCE, 1.0) if picture < COUNTRY else 1.0
	return [Rect2(x, 0.0, width, SIZE.y), _picture_of(picture, narrow), false]


## The middle of a cell of the picture; share: of its width. A thin border is left out: it belongs to the neighbours too, from
## afar.
static func _picture_of(cell: int, share: float) -> Rect2:
	var half := 0.485 * share / COLUMNS
	return Rect2((cell % COLUMNS + 0.5) / COLUMNS - half, float(cell / COLUMNS) / ROWS + 0.004, 2.0 * half, 1.0 / ROWS - 0.008)


## Four corners, clockwise from the lower left one as seen from outside.
static func _add_face(tool: SurfaceTool, place: Transform3D, corners: Array[Vector3], uv: Rect2) -> void:
	const SHARES: Array[Vector2] = [Vector2(0, 1), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1)]
	var normal := place.basis * (corners[2] - corners[0]).cross(corners[1] - corners[0]).normalized()
	for i: int in [0, 1, 2, 0, 2, 3]:
		tool.set_normal(normal)
		tool.set_uv(uv.position + uv.size * SHARES[i])
		tool.add_vertex(place * corners[i])


## Black plastic: a thin border around the plate, and its edges.
static func _add_holder(tool: SurfaceTool, place: Transform3D) -> void:
	var half := SIZE / 2.0 + Vector2(EDGE, EDGE)
	var black := Rect2((HOLDER % COLUMNS + 0.4) / COLUMNS, (HOLDER / COLUMNS + 0.4) / ROWS, 0.2 / COLUMNS, 0.2 / ROWS)
	var around: Array[Vector2] = [Vector2(-half.x, -half.y), Vector2(-half.x, half.y), half, Vector2(half.x, -half.y)]
	var front: Array[Vector3] = []
	for corner in around:
		front.append(Vector3(corner.x, corner.y, THICKNESS - 0.0012))
	_add_face(tool, place, front, black)
	for i in 4:
		var a := front[i]
		var b := front[(i + 1) % 4]
		_add_face(tool, place, [a, a * Vector3(1, 1, 0), b * Vector3(1, 1, 0), b], black)


static func surface() -> Material:
	if _surface == null:
		var material := StandardMaterial3D.new()
		material.albedo_texture = picture()
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		material.roughness = 0.35
		_surface = Materials.relight(material)
	return _surface


static func picture() -> Texture2D:
	return load("res://images/number_plates.png")


## Front and rear places of a car. places: height, distance ahead of or behind its origin, tilt of the top backwards (degrees).
static func on_car(places: Array) -> Array[Transform3D]:
	var found: Array[Transform3D] = []
	for i in 2:
		var p: Vector3 = places[i]
		var side := 1.0 if i == 0 else -1.0
		var outwards := Basis(Vector3.UP, 0.0 if side > 0.0 else PI) * Basis(Vector3.RIGHT, -deg_to_rad(p.z))
		found.append(Transform3D(outwards, Vector3(0, p.x, p.y * side)))
	return found


## The place of a plate on bodywork that has been pushed in: as deep as the corner that moved the least, and askew.
static func on_dented(place: Transform3D, dents: Dents) -> Transform3D:
	var least := INF
	var corners: Array[Vector3] = []
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var at := place * Vector3(corner.x * SIZE.x * 0.5, corner.y * SIZE.y * 0.5, 0.0)
		corners.append(dents.moved(at) - at)
		least = minf(least, corners[-1].dot(-place.basis.z))
	var tilt := clampf((corners[1].y - corners[0].y + corners[3].y - corners[2].y) * 2.0, -0.12, 0.12) + 0.12 * minf(least * 3.0, 1.0)
	return Transform3D(place.basis * Basis(Vector3.BACK, tilt), place.origin - place.basis.z * maxf(least - 0.012, 0.0))


# ------------------------------------------------------------------ texts

static func random(numbers: RandomNumberGenerator) -> String:
	var letters := func() -> String: return LETTERS[numbers.randi() % LETTERS.length()] + LETTERS[numbers.randi() % LETTERS.length()]
	return "%s-%03d-%s" % [letters.call(), numbers.randi_range(1, 999), letters.call()]


static func random_department(numbers: RandomNumberGenerator) -> String:
	return NEARBY[numbers.randi() % NEARBY.size()]


## A text as it can be written on a plate: capitals, figures, hyphens and spaces, not too many of them.
static func tidy(text: String) -> String:
	var kept := ""
	for c in text.to_upper():
		if c in CHARACTERS and kept.length() < LONGEST:
			kept += c
	return kept


## Number of a department of mainland France or of Corsica, or the usual one if it is not.
static func tidy_department(text: String, usual: String) -> String:
	var t := text.to_upper()
	if t in ["2A", "2B"] or t.length() == 2 and t.is_valid_int() and int(t) >= 1 and int(t) <= 95:
		return t
	return usual
