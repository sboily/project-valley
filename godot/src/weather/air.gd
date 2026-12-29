class_name Air
extends RefCounted
## What the air hides: haze, fog at the bottom of the valleys, clouds that come down on the mountains. Gives their values to
## the shaders, which do the rest (shaders/air.gdshaderinc). Made with a texture, so that fog and clouds have a shape.

const FOG := 0.030  ## density of the thickest fog (per metre): one sees 130 m ahead
const FOG_FRINGE := 45.0  ## thickness over which it thins out at the top (m)
const FOG_WAVES := 70.0  ## (m)
const CLOUD := 0.024  ## density inside the clouds (per metre)
const CLOUD_FRINGE := 90.0  ## (m)
const CLOUD_RAGS := 260.0  ## (m)
const CLOUD_HEIGHT := 1500.0  ## of the grey layer above the road, for its movement (m)
const BEAM := 0.16  ## light of the headlights that the fog sends back
const SEEN := 3.912  ## density times distance beyond which nothing shows
const PICTURE := 256  ## side of the texture (pixels)

var haze := 3.2e-5  ## density of the haze (per metre)
var _lights: Dictionary[String, Vector3] = {}  ## what the haze, the fog and the clouds send on, see show()
var _now := Conditions.new()


func _init() -> void:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	noise.frequency = 0.022
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 4
	noise.fractal_gain = 0.45
	noise.domain_warp_enabled = true
	noise.domain_warp_amplitude = 14.0
	noise.domain_warp_frequency = 0.02
	var picture := noise.get_seamless_image(PICTURE, PICTURE, true)
	picture.generate_mipmaps()
	RenderingServer.global_shader_parameter_set("billows", ImageTexture.create_from_image(picture))


## haze_color, glare: light sent on by the haze, everywhere and around the sun; sunlight and skylight: what falls on the
## fog; under_clouds: colour of the grey layer.
func show(now: Conditions, haze_color: Vector3, glare: Vector3, sunlight: Vector3, skylight: Vector3, under_clouds: Vector3) -> void:
	_now = now
	_lights = {air_haze = haze_color, fog_sky = skylight, cloud_light = under_clouds}
	_give("air_glare", glare)
	_give("fog_sun", sunlight)
	flash(Vector3.ZERO)
	RenderingServer.global_shader_parameter_set("fog_bank", Vector4(FOG * now.fog * now.fog, now.fog_top, FOG_FRINGE, FOG_WAVES))
	RenderingServer.global_shader_parameter_set("cloud_bank", Vector4(CLOUD * smoothstep(0.3, 1.0, now.deck), now.ceiling, CLOUD_FRINGE, CLOUD_RAGS))


## Lightning lights up the air as well.
func flash(light: Vector3) -> void:
	_give("air_haze", _lights.air_haze + light * 0.7, haze)
	_give("fog_sky", _lights.fog_sky + light)
	_give("cloud_light", _lights.cloud_light + light)


## drift: how far the wind has carried the fog (m), slower than the clouds. dark: whether headlights light it up (0 to 1).
func follow(drift: Vector2, players: Array[Player], dark: float) -> void:
	var clouds := drift * 4.0 / CLOUD_HEIGHT
	RenderingServer.global_shader_parameter_set("air_drift", Vector4(drift.x, drift.y, clouds.x, clouds.y))
	var eyes := [players[0].camera.global_position, players[-1].camera.global_position]
	RenderingServer.global_shader_parameter_set("air_eyes", Vector4(eyes[0].x, eyes[0].z, eyes[1].x, eyes[1].z))
	for i in 2:
		var player := players[mini(i, players.size() - 1)]
		var lamps := player.car.headlights
		var beam := player.car.global_basis.z.normalized() * BEAM * dark * (1.8 if lamps.full_beam else 1.0) if lamps.lit else Vector3.ZERO
		RenderingServer.global_shader_parameter_set("air_player_%d" % (i + 1), Vector4(beam.x, beam.y, beam.z, player.indoors))


static func _give(parameter: String, color: Vector3, more := 0.0) -> void:
	RenderingServer.global_shader_parameter_set(parameter, Vector4(color.x, color.y, color.z, more))


## Density of what hides the view at this altitude (per metre).
func density(altitude: float) -> float:
	var fog := FOG * _now.fog * _now.fog * smoothstep(0.0, -FOG_FRINGE, altitude - _now.fog_top)
	var cloud := CLOUD * smoothstep(0.3, 1.0, _now.deck) * smoothstep(0.0, CLOUD_FRINGE, altitude - _now.ceiling)
	return haze + fog + cloud


## How far one sees at this altitude (m).
func sight(altitude: float) -> float:
	return SEEN / density(altitude)


## Share of the sky that the fog hides at this altitude.
func overhead(altitude: float) -> float:
	return 1.0 - exp(-FOG * _now.fog * _now.fog * maxf(_now.fog_top - FOG_FRINGE * 0.5 - altitude, 0.0))
