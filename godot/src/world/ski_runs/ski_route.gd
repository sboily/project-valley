class_name SkiRoute
extends Node3D
## One way down a mountain, or around a cross-country trail, between two borders; with those who ski on it, and the
## poles along its edges.

const NORDIC := "nordic"
const LEVELS := 4  ## green, blue, red and black runs
const LOOK_EVERY := 8  ## points
const NEARBY := Skiers.DETAILED + 150.0  ## with what a car covers until the next look, and the space between these points (m)

var kind := ""
var pace := 6.0  ## between two points (m)
var left: PackedVector3Array  ## borders, seen by someone who goes down, from the origin of the route
var right: PackedVector3Array
var levels: PackedByteArray  ## of the run, at each point
var groomed: PackedByteArray  ## 0: the snow is left as it falls; 1: it is groomed; 2: it is, and another route already goes there
var first := 0  ## its rank among the points of all the routes
var skiers: Node3D
var poles: MultiMeshInstance3D

var _humps: PackedFloat32Array  ## how much higher the ground is halfway between the borders than a straight line (m)


func build(described: Dictionary, numbers: PackedFloat32Array, between: float, looks: Array[ShaderMaterial], rank: int) -> void:
	name = "Route%d" % rank
	kind = described.kind
	pace = between
	first = described.first
	position = _vector(described.origin)
	for k in range(first * SkiRuns.NUMBERS, (first + int(described.points)) * SkiRuns.NUMBERS, SkiRuns.NUMBERS):
		left.append(Vector3(numbers[k], numbers[k + 1], numbers[k + 2]))
		levels.append(int(numbers[k + 3]) % LEVELS)
		groomed.append(int(numbers[k + 3]) / LEVELS)
		right.append(Vector3(numbers[k + 4], numbers[k + 5], numbers[k + 6]))
		_humps.append(numbers[k + 7])
	var bounds := AABB(_vector(described.lowest), Vector3.ZERO).expand(_vector(described.highest))
	skiers = Skiers.crowd(self, looks, bounds, rank)
	add_child(skiers)
	poles = RunPoles.along(self, bounds)
	add_child(poles)


func length() -> float:
	return (left.size() - 1) * pace


func middle(k: int) -> Vector3:
	return (left[k] + right[k]) / 2.0 + Vector3.UP * _humps[k]


## Place at this distance from the start (m), from the origin of the route; share: 0 on the left border, 1 on the right.
func place(along: float, share := 0.5) -> Vector3:
	var at := clampf(along / pace, 0.0, left.size() - 1.001)
	var k := int(at)
	var straight := left[k].lerp(left[k + 1], at - k).lerp(right[k].lerp(right[k + 1], at - k), share)
	return straight + Vector3.UP * lerpf(_humps[k], _humps[k + 1], at - k) * 4.0 * share * (1.0 - share)


## Eyes of the players, in the frame of the scenery: one looks at skiers differently from close up.
func review(eyes: PackedVector3Array) -> void:
	var near := false
	for eye in eyes:
		for k in range(0, left.size(), LOOK_EVERY):
			near = near or (position + left[k]).distance_squared_to(eye) < NEARBY * NEARBY
	Skiers.bring_near(skiers, near)


## The level that most of it has.
func usual_level() -> int:
	var counts: Array[int] = []
	for level in LEVELS:
		counts.append(levels.count(level))
	return counts.find(counts.max())


static func _vector(numbers: Array) -> Vector3:
	return Vector3(numbers[0], numbers[1], numbers[2])
