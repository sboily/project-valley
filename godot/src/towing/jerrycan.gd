class_name Jerrycan
extends RefCounted
## Ten litres in a metal can. Its origin is the middle of its handle, its mouth looks towards +z.

const HEIGHT := 0.36  ## of the can itself (m)
const LENGTH := 0.28
const WIDTH := 0.13
const HANDLE := 0.035  ## above the can (m)
const MOUTH := Vector3(0, -0.032, 0.142)
const OUT := Vector3(0, 0.5, 0.87)  ## which way the mouth looks
const GREEN := Color(0.075, 0.105, 0.035)  ## linear
const LYING := Basis(Vector3.DOWN, Vector3.RIGHT, Vector3.BACK)  ## from an outline seen from above to one seen from the side


static func mesh() -> ArrayMesh:
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://shaders/lift.gdshader")
	var shapes := PaintedShapes.new()
	var centre := Vector3(0, -HANDLE - HEIGHT / 2.0, 0)
	shapes.use(GREEN, 0.0, 0.42)
	var outlines: Array[PackedVector3Array] = []
	for ring: Array in [[-0.5, 0.022], [-0.34, 0.0], [0.34, 0.0], [0.5, 0.022]]:  # across the can: place, then how much smaller
		var outline := PaintedShapes.rounded(HEIGHT - ring[1] * 2.0, LENGTH - ring[1] * 2.0, ring[0] * WIDTH, 0.04)
		for k in outline.size():
			outline[k] = LYING * outline[k] + centre
		outlines.append(outline)
	for k in outlines.size() - 1:
		shapes.skin(outlines[k], outlines[k + 1])
	shapes.polygon(outlines[-1])
	outlines[0].reverse()
	shapes.polygon(outlines[0])
	for side: float in [1.0, -1.0]:  # the cross pressed into both sides
		for lean: float in [1.0, -1.0]:
			shapes.box(centre + Vector3(side * WIDTH * 0.5, 0, 0), Vector3(0.008, 0.33, 0.026), Basis(Vector3.RIGHT, lean * 0.62))
	shapes.box(centre, Vector3(0.008, HEIGHT + 0.01, LENGTH - 0.07))  # the seam
	for x: float in [-0.036, 0.0, 0.036]:
		shapes.rod([Vector3(x, -HANDLE - 0.004, -0.095), Vector3(x, 0, -0.08), Vector3(x, 0, 0.065), Vector3(x, -HANDLE - 0.004, 0.08)], 0.0065, 6)
	shapes.tube(MOUTH - OUT * 0.045, MOUTH, 0.026, 0.026, 12)
	shapes.steel().tube(MOUTH - OUT * 0.012, MOUTH + OUT * 0.004, 0.03, 0.03, 12)
	return shapes.mesh(paint)
