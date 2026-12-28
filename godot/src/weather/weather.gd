class_name Weather
extends Node
## The weather, which may change from one place of the route to the next. It closes the sky (day_cycle.gd), makes rain or
## snow fall (rainfall.gd), wets the ground (shaders/wet.gdshaderinc) and takes away some of the grip of the tyres.
##
## Everything is worked out from the kilometre: two players, their opponents and the traffic all have the same weather
## at the same place, whatever they did before.

## The weathers one can choose, in the order of Settings.WEATHERS.
enum {CLEAR, FAIR, OVERCAST, LIGHT_RAIN, HEAVY_RAIN, CHANGING}
## Clouds of a fine day, grey layer, rain, then wind (m/s).
const KINDS: Array[Array] = [
	[0.0, 0.0, 0.0, Vector2.ZERO], [1.0, 0.0, 0.0, Vector2.ZERO], [1.0, 1.0, 0.0, Vector2(1.0, 0.4)],
	[1.0, 1.0, 0.35, Vector2(1.2, 0.5)], [1.0, 1.0, 1.0, Vector2(2.6, 1.0)],
]
## "Varies on the way": the weather at these kilometres, and in between a bit of both. The rain comes from the west and
## stays on the Grenoble side of the passes; the sky clears towards Briançon, as it often does.
const ALONG_THE_ROAD: Array[Vector2i] = [
	Vector2i(0, FAIR), Vector2i(12, OVERCAST), Vector2i(20, LIGHT_RAIN), Vector2i(30, HEAVY_RAIN), Vector2i(42, HEAVY_RAIN), Vector2i(50, OVERCAST),
	Vector2i(62, LIGHT_RAIN), Vector2i(74, HEAVY_RAIN), Vector2i(84, LIGHT_RAIN), Vector2i(90, OVERCAST), Vector2i(97, FAIR), Vector2i(106, CLEAR),
]
const TURN := 5.0  ## time taken to go from one weather to its opposite (s)
const SOAKED := 0.22  ## from this much rain on, the road is fully wet
const GRIP := 0.74  ## what is left of the grip on a wet road
const AQUAPLANING := Vector2(20.0, 42.0)  ## in a downpour the tyres begin to float at the first speed, and float at the second (m/s)
const FLOATING := 0.72  ## what is then left of the grip of the wet road
const DIM := 0.6  ## in the rain, under a layer of clouds this thick, headlights are on by day
const CLOUD_HEIGHT := 1500.0  ## (m)
const VISIBLE_STEP := 0.004  ## a smaller change of weather does not show

var now := Conditions.new()  ## where the players are

var _world: World
var _rainfall := Rainfall.new()
var _spray := Spray.new()
var _shown := Conditions.new(-1.0)  ## what the light was last worked out for
var _last_km := 0.0
var _drift := Vector2.ZERO  ## of the clouds, in heights of the layer


func install(world: World) -> void:
	_world = world
	process_mode = Node.PROCESS_MODE_ALWAYS  # the scenery behind the menu shows the weather being chosen
	for part: Node in [_rainfall, _spray]:
		add_child(part)
		part.install(world)
	for player in world.players:
		player.car.weather = self
	now = at(_here())
	_show()


## The weather at this kilometre.
func at(km: float) -> Conditions:
	var chosen := int(Settings.value("weather"))
	if chosen != CHANGING:
		return _kind(chosen)
	var next := ALONG_THE_ROAD.find_custom(func(p: Vector2i) -> bool: return p.x > km)
	if next < 0:
		return _kind(ALONG_THE_ROAD[-1].y)
	if next == 0:
		return _kind(ALONG_THE_ROAD[0].y)
	var before := ALONG_THE_ROAD[next - 1]
	var after := ALONG_THE_ROAD[next]
	return _kind(before.y).blend(_kind(after.y), smoothstep(before.x, after.x, km))


static func _kind(index: int) -> Conditions:
	var k: Array = KINDS[index]
	return Conditions.new(k[0], k[1], k[2], k[3])


## With two players, never far apart: halfway between them.
func _here() -> float:
	return (_world.players[0].km() + _world.players[-1].km()) * 0.5


func _process(delta: float) -> void:
	var here := _here()
	var jumped := absf(here - _last_km) > 1.0  # to another village: its weather is already there
	_last_km = here
	var wanted := at(here)
	now = wanted if jumped else now.toward(wanted, delta / TURN)
	_drift += (now.wind + Vector2(1.0, 0.4)) * delta / CLOUD_HEIGHT * 4.0
	_world.day_cycle.move_clouds(_drift)
	if now.gap(_shown) > VISIBLE_STEP or now.gap(wanted) == 0.0 and now.gap(_shown) > 0.0:
		_show()


func _show() -> void:
	_shown = now
	RenderingServer.global_shader_parameter_set("wetness", Vector4(wetness(), now.rain, 0.0, 0.0))
	for player in _world.players:
		player.ambience.ssr_enabled = wetness() > 0.05  # the wet road reflects what stands beside it
	_world.day_cycle.update_state(true)


## How wet the ground is around the players, in the open.
func wetness() -> float:
	return smoothstep(0.0, SOAKED, now.rain)


## The sky is dark enough for headlights, even by day.
func is_dim() -> bool:
	return now.rain > 0.02 and now.deck > DIM


## How hard it rains around a player's camera (0 to 1): not at all in a tunnel, nor where it snows.
func rain_at(player: Player) -> float:
	return now.rain * (1.0 - player.tunnel) * (1.0 - _world.season.frozen(player.camera.global_position.y))


## Something keeps the rain off the player: a canopy, a bridge.
func is_covered(player: Player) -> bool:
	return _rainfall.is_covering(player)


## Water on the road at this place of the game (0 to 1): none in a tunnel, and none where it falls as snow. Same formula as
## in wet.gdshaderinc.
func road_water(p: Vector3) -> float:
	var water := wetness()
	return water * (1.0 - _world.season.frozen(p.y)) * (1.0 - _world.season.shelter(p)) if water > 0.0 else 0.0


## Share of the grip that is left there, wet or snowy, at this speed (m/s).
func grip(p: Vector3, speed: float) -> float:
	var on_snow := lerpf(1.0, Season.GRIP, _world.season.road_snow(p))
	return on_snow * on_water(road_water(p), speed)


## Share of the grip left by so much water (0 to 1) at this speed (m/s).
func on_water(water: float, speed: float) -> float:
	var afloat := water * now.rain * smoothstep(AQUAPLANING.x, AQUAPLANING.y, speed)
	return lerpf(1.0, GRIP, water) * lerpf(1.0, FLOATING, afloat)
