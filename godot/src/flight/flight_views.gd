class_name FlightViews
extends RefCounted
## The views from the microlight: behind it, in the pilot's seat, and from the tip of its wing, facing the pilot.

enum {BEHIND, SEAT, WING}

const NAMES: Array[String] = ["behind the microlight", "in the pilot's seat", "from the wing"]
const EYES := Vector3(0.0, 1.62, 0.02)  ## of the pilot (m)
const WING_TIP := Vector3(4.3, 2.75, 1.9)
const PILOT := Vector3(0.0, 1.4, 0.0)
const SETBACK := 11.0  ## behind it (m)
const ABOVE := 2.6
const HORIZON := 0.7  ## share of the bank that the pilot's head follows

var view := BEHIND
var _flight: Microlight
var _world: World
var _heading := 0.0  ## of the camera behind, smoothed (rad)
var _pitch := 0.0
var _settled := false  ## the camera behind has caught up with the heading of the flight


func _init(flight: Microlight, world: World) -> void:
	_flight = flight
	_world = world


func start() -> void:
	_settled = false


func change() -> void:
	view = (view + 1) % NAMES.size()
	_settled = false
	_world.camera.caption.announce(L10n.text("View: ") + L10n.text(NAMES[view]))


## look: where the player looks around: yaw and pitch (rad).
func film(camera: Camera, look: Vector2, zoom: float, delta: float) -> void:
	var craft := _flight.get_global_transform_interpolated()
	_flight.show_pilot(view != SEAT)
	match view:
		SEAT:
			_sit(camera, craft, look)
		WING:
			camera.fov = 70.0
			camera.near = 0.1
			var eye := craft * WING_TIP
			camera.look_at_from_position(eye, craft * PILOT, craft.basis.y.lerp(Vector3.UP, 0.5))
			camera.global_basis = camera.global_basis * Basis(Vector3.UP, look.x) * Basis(Vector3.RIGHT, look.y)
		_:
			_follow(camera, craft, look, zoom, delta)


func _sit(camera: Camera, craft: Transform3D, look: Vector2) -> void:
	camera.fov = float(Settings.value("field_of_view")) + 6.0
	camera.near = 0.05
	var model := _flight.model
	var straight := Basis(Vector3.UP, model.heading) * Basis(Vector3.RIGHT, -model.pitch * 0.8) * Basis(Vector3.BACK, model.bank * HORIZON)
	camera.global_transform = Transform3D(straight * Basis(Vector3.UP, PI + look.x) * Basis(Vector3.RIGHT, look.y - 0.1), craft * EYES)


func _follow(camera: Camera, craft: Transform3D, look: Vector2, zoom: float, delta: float) -> void:
	var model := _flight.model
	if not _settled:
		_settled = true
		_heading = model.heading
		_pitch = model.pitch
	_heading = lerp_angle(_heading, model.heading, 1.0 - exp(-2.6 * delta))
	_pitch = lerpf(_pitch, model.pitch, 1.0 - exp(-2.0 * delta))
	camera.fov = lerpf(62.0, 74.0, smoothstep(FlightModel.CRUISE, FlightModel.FASTEST, model.speed))
	camera.near = 0.1
	var direction := Basis(Vector3.UP, _heading + look.x) * Basis(Vector3.RIGHT, clampf(-_pitch * 0.6 - look.y + 0.05, -1.35, 1.35)) * Vector3.BACK
	var aim := craft.origin + Vector3.UP * 1.9
	var goal := aim - direction * SETBACK * zoom + Vector3.UP * ABOVE * minf(zoom, 1.6) * cos(look.y)
	camera.look_at_from_position(camera.clear_way(aim, goal), aim + direction * 6.0)
