class_name ChaletLanterns
extends Node3D
## The lanterns of the chalet: on posts at both sides of the court, by the door, and low ones along the lane. They come on at dusk.

static var _glass: ShaderMaterial

var _posts := PaintedShapes.new()
var _panes := PaintedShapes.new()
var _lamps: Array[OmniLight3D] = []
var _strengths: Array[float] = []


## place: middle of the lantern; light: where its light comes from, from there; reach (m).
func add(place: Vector3, light := Vector3(0, 0.3, 0), strength := 1.5, reach := 9.0) -> void:
	_posts.use(PaintedShapes.DARK, 0.4, 0.5).box(place + Vector3(0, 0.16, 0), Vector3(0.24, 0.05, 0.24))
	_posts.box(place + Vector3(0, -0.15, 0), Vector3(0.2, 0.03, 0.2))
	for x: float in [-0.08, 0.08]:
		for z: float in [-0.08, 0.08]:
			_posts.box(place + Vector3(x, 0, z), Vector3(0.02, 0.3, 0.02))
	_panes.use(Color.WHITE).box(place, Vector3(0.12, 0.24, 0.12))
	var lamp := OmniLight3D.new()
	lamp.position = place + light
	lamp.light_color = Color(1.0, 0.72, 0.42)
	lamp.omni_range = reach
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = ChaletSite.SMALL if strength > 1.0 else 120.0
	add_child(lamp)
	_lamps.append(lamp)
	_strengths.append(strength)


## On a post of this height (m).
func add_on_post(foot: Vector3, height: float, strength := 1.5, reach := 9.0) -> void:
	_posts.use(ChaletHouse.BROWN, 0.0, 0.7).box(foot + Vector3(0, height / 2.0 - 0.1, 0), Vector3(0.14, height + 0.2, 0.14))
	add(foot + Vector3(0, height + 0.17, 0), Vector3(0, 0.3, 0), strength, reach)


## Once they have all been added.
func build() -> void:
	if _glass == null:
		var white := StandardMaterial3D.new()
		white.albedo_color = Color(0.9, 0.8, 0.6)
		white.emission_enabled = true
		white.emission = Color(1.0, 0.68, 0.34)
		_glass = Materials.relight(white)
	for mesh: Mesh in [_posts.mesh(ChaletRooms.paint()), _panes.mesh(_glass)]:
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.visibility_range_end = ChaletSite.SEEN
		add_child(node)


func light_up(share: float) -> void:
	_glass.set_shader_parameter("lamp_strength", 3.0 * share)
	for k in _lamps.size():
		_lamps[k].light_energy = _strengths[k] * share
		_lamps[k].visible = share > 0.01
