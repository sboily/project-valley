class_name WindscreenShape
extends RefCounted
## The windscreen of a car as a curved surface between its pillars, and the wipers that sweep it. A point of the glass is
## told by u, from one pillar (-1) to the other (1), and v, from the foot (0) to the roof (1).
##
## Wipers turn on a flat drawing of it: x to the left of the car, then the distance up along the glass from the middle of
## its foot (m). lay() brings the drawing onto the glass, as shaders/windscreen.gdshaderinc does.

## Main lines, from the drawings of the workshop (tools/workshop/cockpit/drawings/):
## - pillar: left pillar at its foot, halfway and at the roof; foot: base of the glass in the middle, then further left;
## crown: how much higher, and further forward, the roof is in its middle; dome: how much the middle of the glass swells;
## - wipers: where each one turns, at rest and at the end of its sweep (degrees), beginning and end of its blade (m).
const SHAPES := {
	"concept": {
		pillar = [Vector3(0.875, 0.875, 1.1), Vector3(0.8, 1.0, 0.72), Vector3(0.715, 1.1, 0.25)],
		foot = [Vector3(0.0, 0.82, 1.68), Vector3(0.55, 0.84, 1.54)], crown = Vector2(0.02, 0.0), dome = 0.085,
		wipers = [[Vector2(0.0, 0.02), 156.0, 24.0, Vector2(0.16, 0.78)]],
	},
	"v12": {
		pillar = [Vector3(0.675, 0.755, 0.9), Vector3(0.605, 0.942, 0.61), Vector3(0.538, 1.098, 0.275)],
		foot = [Vector3(0.0, 0.79, 0.985), Vector3(0.4, 0.785, 0.94)], crown = Vector2(0.02, 0.05), dome = 0.055,
		wipers = [[Vector2(0.10, -0.03), 172.0, 38.0, Vector2(0.10, 0.62)]],
	},
	"coupe": {
		pillar = [Vector3(0.715, 0.875, 0.8), Vector3(0.65, 1.045, 0.56), Vector3(0.58, 1.21, 0.295)],
		foot = [Vector3(0.0, 0.915, 1.02), Vector3(0.45, 0.912, 0.95)], crown = Vector2(0.028, 0.06), dome = 0.04,
		wipers = [[Vector2(0.50, 0.03), 178.0, 84.0, Vector2(0.08, 0.60)], [Vector2(-0.04, -0.03), 167.0, 75.0, Vector2(0.08, 0.56)]],
	},
	"hatchback": {
		pillar = [Vector3(0.735, 0.945, 0.8), Vector3(0.675, 1.17, 0.53), Vector3(0.59, 1.392, 0.255)],
		foot = [Vector3(0.0, 0.98, 0.965), Vector3(0.45, 0.978, 0.9)], crown = Vector2(0.028, 0.05), dome = 0.02,
		wipers = [[Vector2(0.52, 0.03), 178.0, 84.0, Vector2(0.08, 0.62)], [Vector2(-0.02, -0.03), 167.0, 75.0, Vector2(0.08, 0.56)]],
	},
	"offroad": {
		pillar = [Vector3(0.755, 1.095, 0.88), Vector3(0.69, 1.32, 0.6), Vector3(0.61, 1.538, 0.335)],
		foot = [Vector3(0.0, 1.135, 1.03), Vector3(0.45, 1.133, 0.97)], crown = Vector2(0.03, 0.05), dome = 0.0,
		wipers = [[Vector2(0.52, 0.03), 178.0, 84.0, Vector2(0.08, 0.60)], [Vector2(-0.02, -0.03), 168.0, 76.0, Vector2(0.08, 0.56)]],
	},
	"truck": {
		pillar = [Vector3(0.735, 1.575, 0.7), Vector3(0.715, 1.83, 0.63), Vector3(0.655, 2.055, 0.48)],
		foot = [Vector3(0.0, 1.645, 0.69), Vector3(0.45, 1.63, 0.69)], crown = Vector2(0.035, 0.0), dome = 0.0,
		wipers = [[Vector2(0.44, -0.02), 176.0, 66.0, Vector2(0.08, 0.40)], [Vector2(-0.18, -0.02), 176.0, 66.0, Vector2(0.08, 0.40)]],
	},
}
const COLUMNS := 32  ## of the mesh
const ROWS := 20
const UNDER := 0.06  ## the glass goes so much lower than its foot, and higher than the roof, as a share of its height
const OUTWARDS := Vector3(0.0, 0.012, 0.018)  ## the lines are those of the middle of the pillars; the glass is in front of them (m)

var wipers: Array
var pillar: Array[Vector3] = []  ## p = pillar[0] + pillar[1] · v + pillar[2] · v²
var bulge: Vector4  ## how far the foot goes up and forward in front of the pillars: (1 - u²) · (xy + zw · u²)
var crown: Vector3  ## and the dome
var origin: Vector3  ## of the drawing
var up: Vector3
var height: float  ## of the glass in the middle (m)


func _init(car: String) -> void:
	var lines: Dictionary = SHAPES[car]
	wipers = lines.wipers
	crown = Vector3(lines.crown.x, lines.crown.y, lines.dome)
	pillar.assign(_through(lines.pillar))
	var at_foot: Vector3 = pillar[0]
	var middle := _seen_from_the_side(lines.foot[0] - at_foot)
	var u: float = lines.foot[1].x / at_foot.x
	var further := (_seen_from_the_side(lines.foot[1] - at_foot) / (1.0 - u * u) - middle) / (u * u)
	bulge = Vector4(middle.x, middle.y, further.x, further.y)
	pillar[0] += OUTWARDS
	origin = point(0.0, 0.0)
	up = point(0.0, 1.0) - origin
	height = up.length()
	up /= height


static func _seen_from_the_side(p: Vector3) -> Vector2:
	return Vector2(p.y, p.z)


## The parabola through three points, the first at v = 0 and the last at v = 1.
static func _through(points: Array) -> Array[Vector3]:
	var a: Vector3 = points[0]
	var b: Vector3 = points[1]
	var c: Vector3 = points[2]
	var v := a.distance_to(b) / (a.distance_to(b) + b.distance_to(c))
	var bend := ((b - a) / v - (c - a)) / (v - 1.0)
	return [a, c - a - bend, bend]


## A point of the glass, in the axes of the car. Same formula as in windscreen.gdshaderinc.
func point(u: float, v: float) -> Vector3:
	var edge := pillar[0] + pillar[1] * v + pillar[2] * v * v
	var share := 1.0 - u * u
	var low := Vector2(bulge.x, bulge.y) + Vector2(bulge.z, bulge.w) * u * u
	var rise := (low * (1.0 - v) + Vector2(crown.x + crown.z * 4.0 * (1.0 - v), crown.y) * v) * share
	return Vector3(edge.x * u, edge.y + rise.x, edge.z + rise.y)


## Where a point of the glass is on the drawing.
func drawn(p: Vector3) -> Vector2:
	return Vector2(p.x, (p - origin).dot(up))


## The glass itself. UV: place on the drawing; UV2: distances along the glass (m), for drops that stay round everywhere.
func mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in ROWS + 1:
		var v := lerpf(-UNDER, 1.0 + UNDER, float(row) / ROWS)
		var across := 0.0
		for column in COLUMNS + 1:
			var u := lerpf(-1.0, 1.0, float(column) / COLUMNS)
			var p := point(u, v)
			if column > 0:
				across += p.distance_to(point(u - 2.0 / COLUMNS, v))
			tool.set_uv(drawn(p))
			tool.set_uv2(Vector2(across - 0.8, point(u, 0.0).distance_to(point(u, 1.0)) * v))
			tool.set_normal((point(u + 0.01, v) - p).cross(point(u, v + 0.01) - p).normalized())
			tool.add_vertex(p)
	for row in ROWS:
		for column in COLUMNS:
			var i := row * (COLUMNS + 1) + column
			for k: int in [i, i + 1, i + COLUMNS + 1, i + 1, i + COLUMNS + 2, i + COLUMNS + 1]:
				tool.add_index(k)
	return tool.commit()


## Gives the surface to a shader that includes windscreen.gdshaderinc.
func describe_to(material: ShaderMaterial) -> void:
	material.set_shader_parameter("glass_pillar", PackedVector3Array(pillar))
	material.set_shader_parameter("glass_bulge", bulge)
	material.set_shader_parameter("glass_crown", crown)
	material.set_shader_parameter("glass_origin", origin)
	material.set_shader_parameter("glass_up", up)
	material.set_shader_parameter("glass_height", height)


## The mesh of a wiper: x along it from where it turns, y across, z above the glass (m).
static func wiper_mesh(blade: Vector2) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var holds := (blade.x + blade.y) * 0.5
	_rod(tool, [blade.x, blade.y], Vector2(0.0032, 0.0025), Vector2(0.001, 0.009), 14)  # rubber
	_rod(tool, [blade.x + 0.01, blade.y - 0.01], Vector2(0.0055, 0.0045), Vector2(0.009, 0.014), 14)  # its spine
	_rod(tool, [-0.01, holds], Vector2(0.010, 0.0055), Vector2(0.014, 0.024), 8)  # the arm
	_rod(tool, [holds - 0.028, holds + 0.028], Vector2(0.010, 0.010), Vector2(0.010, 0.021), 2)  # and what joins them
	return tool.commit()


## A straight bar. half_widths: at its beginning and at its end; levels: underside and top.
static func _rod(tool: SurfaceTool, ends: Array, half_widths: Vector2, levels: Vector2, pieces: int) -> void:
	var corners: Array[Vector2] = [Vector2(-1, 0), Vector2(1, 0), Vector2(1, 1), Vector2(-1, 1)]
	for k in pieces:
		for side in 4:
			var a := corners[side]
			var b := corners[(side + 1) % 4]
			tool.set_normal(Vector3(0.0, b.y - a.y, a.x - b.x).normalized())
			var quad: Array[Vector3] = []
			for step: Array in [[k, a], [k + 1, a], [k + 1, b], [k, b]]:
				var share := float(step[0]) / pieces
				quad.append(Vector3(lerpf(ends[0], ends[1], share), step[1].x * lerpf(half_widths.x, half_widths.y, share), lerpf(levels.x, levels.y, step[1].y)))
			for i: int in [0, 1, 2, 0, 2, 3]:
				tool.add_vertex(quad[i])
