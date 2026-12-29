class_name TimeTab
extends SettingsTab
## Time, weather and season. The time is set on a strip that shows the colour of the sky, or with a button; the scenery changes
## behind it.

enum {SUNRISE, SUNSET, DAY, CLOCK, PRESENT}  ## what a moment is counted from
## Moments offered: name, reference, then hours after it — or share of the day between sunrise and sunset.
const MOMENTS: Array[Array] = [
	["Now", PRESENT, 0.0], ["Dawn", SUNRISE, -0.35], ["Morning", SUNRISE, 2.6], ["Noon", DAY, 0.5], ["Afternoon", DAY, 0.7],
	["Golden hour", SUNSET, -1.1], ["Sunset", SUNSET, -0.1], ["Dusk", SUNSET, 0.6], ["Starry night", CLOCK, 23.5],
]

var _clock := Look.label("", 30, Look.BLACK, true)
var _band: SkyBand
var _source := Look.label("", 14, Look.GREY)  ## where the real weather comes from
var _day_cycle: DayCycle


func _init(menu: Menu) -> void:
	super(menu)
	_day_cycle = _world.day_cycle
	var top := _add_row(14)
	_clock.custom_minimum_size.x = 120
	top.add_child(_clock)
	_band = SkyBand.new(_day_cycle)
	_band.name = "sky_band"
	_band.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_band.chosen.connect(_set_time)
	top.add_child(_band)
	var row := _add_row(6)
	for moment in MOMENTS:
		var b := Look.button(moment[0], _go_to_moment.bind(moment[1], moment[2]), 15, 7)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	_choice(tr("Weather"), "weather", range(Settings.WEATHERS.size()), Settings.WEATHERS)
	add_child(_source)
	_world.weather.live.change.connect(refresh)
	_choice_from(tr("Season"), "season", Settings.SEASONS)
	_choice_from(tr("Snow on the landscape"), "snow", Settings.SNOWS)
	_choice_from(tr("Passage of time"), "time_rate", Settings.TIME_RATES)
	_choice_from(tr("Moon"), "moon", Settings.MOONS)
	var keys := [Settings.controls.label("time_forward", Controls.KEY_1), Settings.controls.label("time_back", Controls.KEY_1)]
	_add_help(tr("On the road, %s and %s move the time forward or back. Clouds clear in the evening: nights are starry, above all without a moon. In winter, the rain turns to snow higher up.") % keys, 14)
	refresh()


## The altitude of the snow only matters in winter, and the real weather brings its own.
func refresh() -> void:
	find_child("choice_snow", true, false).visible = int(Settings.value("season")) == Season.WINTER and not _world.weather.is_real()
	_source.visible = int(Settings.value("weather")) == Weather.REAL
	_source.text = _world.weather.live.text()
	_show_time()


func _show_time() -> void:
	_clock.text = _day_cycle.text()
	_band.hour = _day_cycle.hour


func _set_time(hour: float) -> void:
	_day_cycle.adjust(hour)
	_show_time()


func _go_to_moment(reference: int, amount: float) -> void:
	var sun := _day_cycle.markers()  # sunrise and sunset depend on the season
	match reference:
		SUNRISE:
			_set_time(sun.x + amount)
		SUNSET:
			_set_time(sun.y + amount)
		DAY:
			_set_time(lerpf(sun.x, sun.y, amount))
		CLOCK:
			_set_time(amount)
		PRESENT:
			_day_cycle.go_live()
