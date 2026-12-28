class_name TunnelLights
extends Node3D
## Real tunnel lights, placed under the lamps drawn by the workshop (road/tunnels/equipment.py, same spacings).
## They only exist in the tunnels near the camera.

const REACH := 1250.0  ## distance at which a tunnel lights up (m)
## Height of the side walls, then of the top of the vault (m), as in road/tunnels/shape.py of the workshop.
const WALL_HEIGHT := 2.6
const HEIGHT := 5.6
const SIDE_WALL := 0.9  ## from the edge of the road to the wall (m)
## Look -> spacing (m), colour, energy, range (m).
const LAMPS := {
	"modern": [8.0, Color(0.93, 0.97, 1.0), 1.5, 8.5], "concrete": [8.0, Color(1.0, 0.90, 0.74), 2.2, 10.0],
	"sprayed": [8.0, Color(1.0, 0.86, 0.66), 2.2, 10.0], "rock": [16.0, Color(1.0, 0.70, 0.40), 3.2, 13.0],
}

## Not the terrain above the tunnel, which world.gd puts in another layer.
const LIT := 1 | Car.CARS_VISUAL_LAYER | Car.PLAYER_LAYERS[0] | Car.PLAYER_LAYERS[1] | Car.INSIDE_LAYERS[0] | Car.INSIDE_LAYERS[1]

var _world: World
var _lit_ones := {}  ## number of the tunnel -> node that holds its lights


func install(world: World) -> void:
	_world = world


## places: where the players are, in the world.
func follow(places: Array) -> void:
	for k in _world.route.tunnels.size():
		var t: Array = _world.route.tunnels[k]
		if not LAMPS.has(t[2]):
			continue
		var near := false
		for q: float in [t[0], (t[0] + t[1]) / 2.0, t[1]]:
			for p: Vector3 in places:
				near = near or _axis(q * 1000.0).origin.distance_to(p) < REACH + (0.0 if not _lit_ones.has(k) else 200.0)
		if near and not _lit_ones.has(k):
			_lit_ones[k] = _switch_on(t)
		elif not near and _lit_ones.has(k):
			_lit_ones[k].queue_free()
			_lit_ones.erase(k)


## Axes of the road at s metres from the start: x to the right, y up, -z forwards.
func _axis(s: float) -> Transform3D:
	var spacing := float(_world.route.step)
	var i := clampi(floori(s / spacing), 0, _world.points.size() - 2)
	var a := _world.points[i]
	var b := _world.points[i + 1]
	var d := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
	return Transform3D(Basis.looking_at(d), a.lerp(b, s / spacing - i))


func _switch_on(t: Array) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	var l: Array = LAMPS[t[2]]
	var spacing: float = l[0]
	for k in range(ceili((t[0] * 1000.0 + 2.0) / spacing), floori((t[1] * 1000.0 - 2.0) / spacing) + 1):
		var r := _axis(k * spacing)
		var e: float = float(_world.route.width[int(k * spacing / float(_world.route.step))]) / 2.0 + SIDE_WALL
		var lamps: Array[Vector2] = []
		if t[2] == "modern":
			var h := WALL_HEIGHT + (HEIGHT - WALL_HEIGHT) * sqrt(1.0 - 0.46 * 0.46) - 0.75
			lamps = [Vector2(-0.46 * e, h), Vector2(0.46 * e, h)]
		elif t[2] == "rock":
			lamps = [Vector2((-1.0 if k % 2 else 1.0) * (e - 1.15), 3.35)]
		else:
			lamps = [Vector2(0.0, HEIGHT - 0.85)]
		for q in lamps:
			var o := OmniLight3D.new()
			o.light_color = l[1]
			o.light_energy = l[2]
			o.omni_range = l[3]
			o.omni_attenuation = 1.1
			o.light_specular = 0.6
			o.light_cull_mask = LIT
			o.position = r * Vector3(q.x, q.y, 0.0)
			n.add_child(o)
	return n
