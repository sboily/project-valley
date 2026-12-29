class_name Cockpit
extends Node3D
## The interior seen from the driver's seat: dashboard, steering wheel, gauges, navigation screen and mirrors showing
## the road behind.
## Shapes and light come from the workshop (blender/cockpits.py). It is loaded for players only, and shown only in the inside view.

const GAUGES_PERIOD := 0.03  ## time between two pictures of the screens (s)
const NAVIGATION_PERIOD := 0.08

var steering_wheel: Node3D
var wheel_rest: Basis
var windscreen: Windscreen
var _car: Car
var _gauges: Gauges
var _navigation: Navigation
var _mirror_glass: ShaderMaterial
var _mirrors: RearMirrors


static func exists(key: String) -> bool:
	return ResourceLoader.exists(CockpitSurfaces.FOLDER + key + ".glb")


## Colour of the stitching and lighting: that of the paint, but brighter.
static func accent_of(paint: Color) -> Color:
	return Color.from_hsv(paint.h, minf(paint.s, 0.85), maxf(paint.v, 0.9))


func assemble(car: Car, layer: int, paint: Paint) -> void:
	_car = car
	var model: Node3D = (load(CockpitSurfaces.FOLDER + car.spec.key + ".glb") as PackedScene).instantiate()
	add_child(model)
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		part.layers = layer
		part.lod_bias = 8.0
		if part.name == "mirror_glasses" or part.name == "outside":
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if part.name == "outside":
			part.mesh = Windscreen.without_wipers(part.mesh, car.spec.key)
		for i in part.mesh.get_surface_count():
			part.set_surface_override_material(i, _surface(part.mesh.surface_get_material(i).resource_name, paint))
	steering_wheel = model.find_child("steering", true, false)
	wheel_rest = steering_wheel.basis
	windscreen = Windscreen.new(car, layer)
	add_child(windscreen)
	hide()


func _surface(surface: String, paint: Paint) -> Material:
	match surface:
		"mirror":
			if _mirror_glass == null:
				_mirror_glass = ShaderMaterial.new()
				_mirror_glass.shader = preload("res://shaders/mirror.gdshader")
			return _mirror_glass
		"cluster_screen", "dial":
			_gauges = Gauges.create(_car.spec.style)
			_gauges.car = _car
			_gauges.accent = accent_of(paint.color)
			return _screen(_gauges, _car.spec.cluster, _car.spec.get("paper", 0.0))
		"center_screen":
			_navigation = Navigation.new()
			_navigation.car = _car
			return _screen(_navigation, Navigation.SIZE)
	return CockpitSurfaces.material(surface, paint, accent_of(paint.color))


## A drawing shown on the dashboard. paper: 1 when it is lit like paper instead of giving light.
func _screen(drawing: Control, size: Vector2i, paper := 0.0) -> ShaderMaterial:
	var view := SubViewport.new()
	view.disable_3d = true
	view.size = size
	view.msaa_2d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	drawing.size = size
	view.add_child(drawing)
	add_child(view)
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/screen.gdshader")
	material.set_shader_parameter("image", view.get_texture())
	material.set_shader_parameter("paper", paper)
	return material


## Shows or hides the cockpit; once hidden, it computes nothing.
func set_active(yes: bool) -> void:
	visible = yes
	set_process(yes)
	windscreen.set_process(yes)
	if yes:
		windscreen.settle()
	_switch_mirrors(yes and bool(Settings.value("mirrors")))


func _switch_mirrors(yes: bool) -> void:
	if _mirror_glass == null or yes == (_mirrors != null):
		return
	_mirror_glass.set_shader_parameter("active", float(yes))
	if yes:
		_mirrors = RearMirrors.new(_car, _mirror_glass)
		add_child(_mirrors)
	else:
		_mirrors.queue_free()
		_mirrors = null


func _process(delta: float) -> void:
	if _gauges and _gauges.advance(delta, GAUGES_PERIOD):
		_refresh(_gauges)
	if _navigation and _navigation.advance(delta, NAVIGATION_PERIOD):
		_refresh(_navigation)


static func _refresh(drawing: Control) -> void:
	(drawing.get_parent() as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE
