extends RefCounted
## Northern end of the square and the island between the bus loop and the avenue.
## Coordinates are in the station frame, X along the platforms, Z towards the street.

const LETTERS := ["GARE", "VÉLOS"]
const BLUE := Color("183b59")
const TEAL := Color("258574")
const WHITE := StreetBlocks.IVORY
const IRON := StreetBlocks.IRON
const STEEL := Color("888e8a")


static func tyre() -> TorusMesh:
	var mesh := TorusMesh.new()
	mesh.rings = 24
	mesh.ring_segments = 6
	mesh.outer_radius = 0.34
	mesh.inner_radius = 0.294
	mesh.material = Materials.named("v_lacquer")
	return mesh


static func draw(b: StreetBlocks) -> void:
	var square := b.frame
	# Face the approaching driver and leave the passage behind the bus shelter open.
	b.frame = square.translated_local(Vector3(43.6, 0.18, 18.4)).rotated_local(Vector3.UP, 1.12)
	_marker(b)
	b.frame = square.translated_local(Vector3(36.8, 0.16, 8.5))
	_racks(b)
	for p: Vector3 in [Vector3(32, 0.11, 16.3), Vector3(-9, 0.19, 23.0), Vector3(-18, 0.25, 25.35)]:
		b.frame = square.translated_local(p)
		_planter(b)
	b.frame = square


static func _marker(b: StreetBlocks) -> void:
	b.box(0, 0.12, 0, 1.52, 0.39, 0.63, StreetBlocks.KERB, "coping")
	b.box(0, 2.37, 0, 1.34, 4.24, 0.35, BLUE, "coping")
	b.box(0, 4.4, 0, 1.36, 0.15, 0.37, TEAL)
	b.solid(Vector3(0, 2.16, 0), Vector3(1.34, 4.52, 0.36))
	for side in 2:
		# Train pictogram above the station name, readable from both ends of the street.
		b.box(0, 3.58, 0.18, 0.74, 0.76, 0.053, WHITE, "coping")
		b.box(0, 3.65, 0.208, 0.61, 0.32, 0.023, BLUE, "coping")
		for sign_x in [-1, 1]:
			b.box(sign_x * 0.23, 3.35, 0.21, 0.11, 0.088, 0.023, BLUE, "coping")
			var rail := Transform3D(Basis(Vector3.BACK, sign_x * 0.65), Vector3(sign_x * 0.22, 3.13, 0.2))
			b.place("trim", rail.scaled_local(Vector3(0.066, 0.23, 0.043)), WHITE.srgb_to_linear())
		b.sign("GARE", 0, 2.66, 0.19, 1.05, 0.35)
		b.sign("BRIANÇON", 0, 2.28, 0.19, 1.11, 0.18)
		b.box(0, 1.93, 0.18, 1.14, 0.031, 0.02, TEAL)
		b.frame = b.frame.rotated_local(Vector3.UP, PI)


static func _planter(b: StreetBlocks) -> void:
	b.box(0, 0.2, 0, 3.12, 0.7, 1.55, Color("aca28e"), "coping")
	b.box(0, 0.56, 0, 2.88, 0.045, 1.39, Color("604e3c"), "coping")
	b.solid(Vector3(0, 0.21, 0), Vector3(3.0, 0.75, 1.46))
	b.place("tree", Transform3D(Basis.IDENTITY.scaled(Vector3(4.5, 6.85, 4.5)), Vector3.UP * 0.34), Color(0.73, 0.78, 0.56, 0.61))
	for i in 8:
		var at := Vector3((i - 3.5) * 0.33, 0.44, 0.36 * cos(i * PI))
		var colour := Color(0.63, 0.69, 0.36, 0.35) if i % 3 else Color(0.91, 0.52, 0.39, 0.62)
		b.place("bush", Transform3D(Basis.IDENTITY.scaled(Vector3(0.81, 0.76, 0.76)), at), colour)


static func _racks(b: StreetBlocks) -> void:
	var row := b.frame
	b.solid(Vector3(0, 0.36, 0), Vector3(5.42, 0.78, 1.56))
	for i in 6:
		b.frame = row.translated_local(Vector3((i - 2.5) * 1.03, 0, 0))
		for z in [-0.44, 0.44]:
			b.post(0, 0.37, z, 0.052, 0.9, STEEL)
		b.box(0, 0.81, 0, 0.052, 0.055, 0.91, STEEL)
		if i in [0, 2, 3, 5]:
			b.frame = b.frame.translated_local(Vector3(0.12, 0, 0.14 * sin(i))).rotated_local(Vector3.UP, PI / 2)
			_bike(b, [Color("a63725"), IRON, Color("417d7f"), Color("d99130")][i % 4])
	b.frame = row
	b.post(3.15, 1.06, 0, 0.078, 2.36, STEEL)
	b.box(3.15, 2.13, 0, 0.88, 0.38, 0.07, BLUE)
	b.sign("VÉLOS", 3.15, 2.13, 0.039, 0.74, 0.2)


static func _bike(b: StreetBlocks, colour: Color) -> void:
	var tyre_frame := Basis(Vector3.RIGHT, PI / 2)
	for x in [-0.56, 0.56]:
		b.place("tyre", Transform3D(tyre_frame, Vector3(x, 0.34, 0)), IRON.srgb_to_linear())
		for j in 5:
			var spoke := Transform3D(Basis(Vector3.BACK, j * PI / 5), Vector3(x, 0.34, 0))
			b.place("trim", spoke.scaled_local(Vector3(0.006, 0.61, 0.006)), STEEL.srgb_to_linear())
	var hub := Vector2(-0.56, 0.34)
	var pedal := Vector2(-0.09, 0.31)
	var seat := Vector2(-0.21, 0.85)
	var neck := Vector2(0.36, 0.81)
	for pair in [[hub, pedal], [hub, seat], [pedal, seat], [seat, neck], [pedal, neck], [Vector2(0.56, 0.34), neck]]:
		var v: Vector2 = pair[1] - pair[0]
		var at: Vector2 = pair[0] + v / 2
		var tube := Transform3D(Basis(Vector3.BACK, v.angle()), Vector3(at.x, at.y, 0))
		b.place("trim", tube.scaled_local(Vector3(v.length(), 0.038, 0.041)), colour.srgb_to_linear())
	b.post(-0.21, 0.89, 0, 0.036, 0.15, STEEL)
	b.box(-0.21, 0.97, 0, 0.24, 0.055, 0.15, IRON, "coping")
	b.post(0.36, 0.93, 0, 0.035, 0.26, STEEL)
	b.box(0.36, 1.06, 0, 0.042, 0.04, 0.52, IRON)
