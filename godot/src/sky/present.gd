class_name Present
## The present moment in the valley: its clock, its date and its season, wherever the player lives.

const HOUR := 3600.0
const DAY := 86400
const AUTUMN_BEGINS := 922  ## month and day: 22 September
const WINTER_BEGINS := 1201
const WINTER_ENDS := 415


## Seconds since 1970, in universal time. NOW: for the tests.
static func seconds() -> float:
	return float(OS.get_environment("NOW")) if OS.has_environment("NOW") else Time.get_unix_time_from_system()


## How far French clocks are ahead of universal time (hours): summer time goes from the last Sunday of March to that of
## October, at one o'clock universal time.
static func clock_offset() -> float:
	var year: int = Time.get_datetime_dict_from_unix_time(int(seconds())).year
	return 2.0 if seconds() >= _last_sunday(year, 3) and seconds() < _last_sunday(year, 10) else 1.0


static func _last_sunday(year: int, month: int) -> int:
	var last := Time.get_unix_time_from_datetime_dict({year = year, month = month, day = 31, hour = 1, minute = 0, second = 0})
	return last - int(Time.get_datetime_dict_from_unix_time(last).weekday) * DAY


## The time on the clocks, as in DayCycle.hour.
static func hour() -> float:
	return fposmod(seconds() / HOUR + clock_offset(), 24.0)


static func day_of_year() -> int:
	var today := _date()
	var new_year := Time.get_unix_time_from_datetime_dict({year = today.year, month = 1, day = 1, hour = 0, minute = 0, second = 0})
	return int(seconds() + clock_offset() * HOUR - new_year) / DAY + 1


## The season of the landscape, as an index in Settings.SEASONS; it has no spring: the meadows are green as soon as the
## winter is over.
static func season() -> int:
	var today := _date()
	var day: int = today.month * 100 + today.day
	if day >= WINTER_BEGINS or day < WINTER_ENDS:
		return Season.WINTER
	return Season.AUTUMN if day >= AUTUMN_BEGINS else 0


static func _date() -> Dictionary:
	return Time.get_datetime_dict_from_unix_time(int(seconds() + clock_offset() * HOUR))
