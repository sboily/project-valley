class_name Weather
extends Node
## The weather, which may change from one place of the route to the next. It closes the sky (day_cycle.gd), makes rain or
## snow fall (rainfall.gd), wets the ground (shaders/wet.gdshaderinc) and takes away some of the grip of the tyres.
##
## Everything is worked out from the kilometre: two players, their opponents and the traffic all have the same weather
## at the same place, whatever they did before.

## The weathers one can choose, in the order of Settings.WEATHERS.
enum {CLEAR, FAIR, OVERCAST, LIGHT_RAIN, HEAVY_RAIN, STORM, SNOW, FOG, CHANGING, REAL, GREY_FOG}
## What each one is made of, see conditions.gd; what is not said is that of a clear day.
const KINDS: Dictionary[int, Dictionary] = {
	CLEAR: {},
	FAIR: {fair = 1.0},
	OVERCAST: {fair = 1.0, deck = 1.0, ceiling = 2500.0, wind = Vector2(1.0, 0.4)},
	LIGHT_RAIN: {fair = 1.0, deck = 1.0, rain = 0.35, ceiling = 2150.0, wind = Vector2(1.2, 0.5)},
	HEAVY_RAIN: {fair = 1.0, deck = 1.0, rain = 1.0, ceiling = 1750.0, wind = Vector2(2.6, 1.0)},
	STORM: {fair = 1.0, deck = 1.0, rain = 1.0, storm = 1.0, ceiling = 1700.0, wind = Vector2(3.4, 1.4)},
	SNOW: {fair = 1.0, deck = 1.0, rain = 0.8, ceiling = 1900.0, snow_line = -1000.0, wind = Vector2(1.4, 0.6)},
	FOG: {fog = 1.0},
	GREY_FOG: {fair = 1.0, deck = 1.0, fog = 0.9, ceiling = 2300.0},  # only on the way, between two showers
}
## "Varies on the way": the weather at these kilometres, and in between a bit of both. The rain comes from the west and
## stays on the Grenoble side of the passes; the sky clears towards Briançon, as it often does.
const ALONG_THE_ROAD: Array[Vector2i] = [
	Vector2i(0, FAIR), Vector2i(12, OVERCAST), Vector2i(20, LIGHT_RAIN), Vector2i(30, HEAVY_RAIN), Vector2i(38, HEAVY_RAIN), Vector2i(45, GREY_FOG),
	Vector2i(52, GREY_FOG), Vector2i(62, LIGHT_RAIN), Vector2i(72, HEAVY_RAIN), Vector2i(77, STORM),
	Vector2i(82, HEAVY_RAIN), Vector2i(89, OVERCAST), Vector2i(97, FAIR), Vector2i(106, CLEAR),
]
## Altitude of the top of the fog, by kilometre: the road comes out of it above Le Bourg-d'Oisans, and dives into it again
## when it reaches Le Monêtier-les-Bains.
const FOG_TOPS: Array[Vector2] = [Vector2(0.0, 860.0), Vector2(78.0, 860.0), Vector2(90.0, 1530.0)]
const SNOWLESS := 2700.0  ## out of winter, it only snows higher than the road goes (m)
const TURN := 5.0  ## time taken to go from one weather to its opposite (s)
const SOAKED := 0.22  ## from this much rain on, the road is fully wet
const GRIP := 0.74  ## what is left of the grip on a wet road
const AQUAPLANING := Vector2(20.0, 42.0)  ## in a downpour the tyres begin to float at the first speed, and float at the second (m/s)
const FLOATING := 0.72  ## what is then left of the grip of the wet road
const DIM := 0.6  ## in the rain, under a layer of clouds this thick, headlights are on by day
const SHORT_SIGHT := 900.0  ## so are they when one sees no further (m)
const SOAKING := 15.0  ## time for the rain to wet a dry road (s)
const DRYING := 100.0  ## for the road to dry (s)
const FILLING := 60.0  ## for the puddles to fill in a downpour (s)
const EMPTYING := 260.0  ## for the puddles to dry (s)
const SNOW_DROP := 900.0  ## a long snowfall brings the snow line down by so much (m)
const SNOWING := 90.0  ## the time that it takes (s)
const MELTING := 900.0  ## the time for this snow to melt (s)
const VISIBLE_STEP := 0.004  ## a smaller change of weather does not show

var now := Conditions.new()  ## where the players are
var film := 0.0  ## water on the road in the open (0 to 1)
var puddles := 0.0  ## how full they are (0 to 1)
var fresh_snow := 0.0  ## how much lower the snow that has just fallen has brought the snow line (m)
var air := Air.new()
var live := LiveWeather.new()
var storm := Storm.new()

var _world: World
var _rainfall := Rainfall.new()
var _spray := Spray.new()
var _shown := Conditions.from({fair = -1.0})  ## what the light was last worked out for
var _shown_snow := -1.0
var _last_km := 0.0
var _was_real := false
var _drift := Vector2.ZERO  ## how far the wind has carried the fog (m)


func install(world: World) -> void:
	_world = world
	process_mode = Node.PROCESS_MODE_ALWAYS  # the scenery behind the menu shows the weather being chosen
	for part: Node in [_rainfall, _spray, storm]:
		add_child(part)
		part.install(world)
	add_child(live)
	live.change.connect(_follow_reality)
	Settings.change.connect(_follow_reality)
	_follow_reality()
	for player in world.players:
		player.car.weather = self
	now = at(_here())
	settle()
	_show()


## The weather at this kilometre.
func at(km: float) -> Conditions:
	var chosen := int(Settings.value("weather"))
	if is_real():
		return live.at(km)
	if chosen != CHANGING and chosen != REAL:  # the real one is not known: like the one that varies
		return _kind(chosen, km)
	var next := ALONG_THE_ROAD.find_custom(func(p: Vector2i) -> bool: return p.x > km)
	if next < 0:
		return _kind(ALONG_THE_ROAD[-1].y, km)
	if next == 0:
		return _kind(ALONG_THE_ROAD[0].y, km)
	var before := ALONG_THE_ROAD[next - 1]
	var after := ALONG_THE_ROAD[next]
	var between := _kind(before.y, km).blend(_kind(after.y, km), smoothstep(before.x, after.x, km))
	between.storm *= 0.0 if _world.season.winter else 1.0
	return between


## The weather shown is the one that is measured in the valley at this moment.
func is_real() -> bool:
	return int(Settings.value("weather")) == REAL and live.known()


## The real weather was chosen, or left, or has just come. It brings its own snow line.
func _follow_reality() -> void:
	if is_real() != _was_real:
		_was_real = is_real()
		_last_km = INF  # the ground is already what this weather has made of it
	_world.season.measure(live.snow_limit if is_real() else INF)


func _kind(index: int, km: float) -> Conditions:
	var made := Conditions.from(KINDS[index])
	if not KINDS[index].has("snow_line"):
		made.snow_line = _world.season.snow_line() if _world.season.winter else SNOWLESS
	made.fog *= 0.80 + 0.20 * sin(km * 1.9) * sin(km * 0.8 + 1.0)  # thicker in places
	made.fog_top = _fog_top(km)
	return made


static func _fog_top(km: float) -> float:
	for i in range(1, FOG_TOPS.size()):
		if km < FOG_TOPS[i].x:
			return lerpf(FOG_TOPS[i - 1].y, FOG_TOPS[i].y, inverse_lerp(FOG_TOPS[i - 1].x, FOG_TOPS[i].x, km))
	return FOG_TOPS[-1].y


## With two players, never far apart: halfway between them.
func _here() -> float:
	return (_world.players[0].route_km() + _world.players[-1].route_km()) * 0.5


func _process(delta: float) -> void:
	if int(Settings.value("weather")) == REAL:
		live.follow(delta)
	var here := _here()
	var jumped := absf(here - _last_km) > 1.0  # to another village, for instance: its weather is already there
	_last_km = here
	var wanted := at(here)
	if jumped:
		now = wanted
		settle()
	else:
		now = now.toward(wanted, delta / TURN)
		_change_ground(delta)
	_drift += (now.wind + Vector2(1.0, 0.4)) * delta
	air.follow(_drift, _world.players, _world.day_cycle.lamps_on)
	if now.gap(_shown) > VISIBLE_STEP or now.gap(wanted) == 0.0 and now.gap(_shown) > 0.0:
		_show()
	_show_ground()


func _show() -> void:
	_shown = now
	_world.day_cycle.update_state(true)


# ------------------------------------------------------------- the ground

## Brings the ground at once to what this weather makes of it in the long run.
func settle() -> void:
	film = _wetting()
	puddles = _filling()
	fresh_snow = SNOW_DROP if _is_snowing() else 0.0


## Water and snow take their time to come, and still more to go.
func _change_ground(delta: float) -> void:
	film = move_toward(film, _wetting(), delta / (SOAKING if film < _wetting() else DRYING))
	puddles = move_toward(puddles, _filling(), delta / FILLING * now.rain if puddles < _filling() else delta / EMPTYING)
	fresh_snow = move_toward(fresh_snow, SNOW_DROP, delta * SNOW_DROP / SNOWING) if _is_snowing() else move_toward(fresh_snow, 0.0, delta * SNOW_DROP / MELTING)


func _wetting() -> float:
	return smoothstep(0.0, SOAKED, now.rain)


func _filling() -> float:
	return smoothstep(0.0, 1.0, now.rain * 1.3)


## Snow only stays on the ground in winter.
func _is_snowing() -> bool:
	return _world.season.winter and now.rain > 0.1 and _world.world_position().y > now.snow_line


func _show_ground() -> void:
	RenderingServer.global_shader_parameter_set("wetness", Vector4(film, now.rain, puddles, 0.0))
	for player in _world.players:
		player.ambience.ssr_enabled = film > 0.05  # the wet road reflects what stands beside it
	var laid := snappedf(fresh_snow, 10.0)
	_world.season.lay(laid, now.snow_line)
	if laid != _shown_snow:
		_shown_snow = laid
		_world.day_cycle.update_state(true)


## The sky is dark enough for headlights, even by day.
func is_dim() -> bool:
	return now.rain > 0.02 and now.deck > DIM or air.sight(_world.world_position().y) < SHORT_SIGHT


## How hard it rains around a player's camera (0 to 1): not at all in a tunnel, nor where it snows.
func rain_at(player: Player) -> float:
	return now.rain * (1.0 - player.tunnel) * (1.0 - _world.season.frozen(player.camera.global_position.y))


## Something keeps the rain off the player: a canopy, a bridge.
func is_covered(player: Player) -> bool:
	return _rainfall.is_covering(player)


## Water on the road at this place of the game (0 to 1): none in a tunnel, and none under the snow. Same formula as in
## wet.gdshaderinc.
func road_water(p: Vector3) -> float:
	return film * (1.0 - smoothstep(0.0, 0.5, _world.season.road_snow(p))) * (1.0 - _world.season.shelter(p)) if film > 0.0 else 0.0


## Share of the grip that is left there, wet or snowy, at this speed (m/s).
func grip(p: Vector3, speed: float) -> float:
	var on_snow := lerpf(1.0, Season.GRIP, _world.season.road_snow(p))
	return on_snow * on_water(road_water(p), speed)


## Share of the grip left by so much water (0 to 1) at this speed (m/s).
func on_water(water: float, speed: float) -> float:
	var afloat := water * minf(now.rain, puddles) * smoothstep(AQUAPLANING.x, AQUAPLANING.y, speed)
	return lerpf(1.0, GRIP, water) * lerpf(1.0, FLOATING, afloat)
