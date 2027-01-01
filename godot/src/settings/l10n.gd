class_name L10n
extends RefCounted
## Language of the game, and the formats that depend on it.
##
## Texts are written in English in the code and translated by locale/<language>.po. Labels and buttons translate what
## they are given; anything drawn or assembled by hand goes through tr(). Place names, road names and road signs stay
## as they are in the real world.
## To add a language: copy locale/fr.po, translate it, list it in LANGUAGES and in project.godot.

## Code, name in its own language. An empty code follows the system.
const LANGUAGES: Array[Array] = [["", "Automatic"], ["en", "English"], ["fr", "Français"]]


const MONTHS: Array[String] = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]


## Switches the whole game to this language; an empty code takes the system's, or English when the game does not speak
## it.
static func apply(code: String) -> void:
	TranslationServer.set_locale(code if code != "" else OS.get_locale())


static func is_french() -> bool:
	return TranslationServer.get_locale().begins_with("fr")


static func text(message: String, context := "") -> String:
	return TranslationServer.translate(message, context)


## One text or the other according to n, for the scripts that have no tr_n().
static func plural(one: String, many: String, n: int) -> String:
	return TranslationServer.translate_plural(one, many, n)


## A number with this many decimals and the decimal separator of the language.
static func number(x: float, decimals: int) -> String:
	return (("%." + str(decimals) + "f") % x).replace(".", text(".", "decimal separator"))


## What follows the number in "1st", "2nd", "3rd"…
static func ordinal_suffix(n: int) -> String:
	if is_french():
		return "er" if n == 1 else "e"
	return "th" if n % 100 in [11, 12, 13] else {1: "st", 2: "nd", 3: "rd"}.get(n % 10, "th")


static func ordinal(n: int) -> String:
	return str(n) + ordinal_suffix(n)


## A time in seconds: "4 min 07.3 s", or "4:07.3" in short.
static func duration(t: float, short := false) -> String:
	var tenths := roundi(t * 10.0)
	var h := tenths / 36000
	var m := tenths / 600 % 60
	var s := "%02d%s%d" % [tenths / 10 % 60, text(".", "decimal separator"), tenths % 10]
	if short:
		return "%d:%02d:%s" % [h, m, s] if h > 0 else "%d:%s" % [m, s]
	return text("%d h %02d min %s s") % [h, m, s] if h > 0 else text("%d min %s s") % [m, s]


## A time in seconds, without the seconds: "1 h 05 min", "27 min".
static func hours(t: float) -> String:
	var minutes := roundi(t / 60.0)
	return text("%d h %02d min") % [minutes / 60, minutes % 60] if minutes >= 60 else text("%d min") % minutes


## A whole number, its thousands apart: 12,345.
static func whole(x: float) -> String:
	var digits := str(roundi(x))
	for i in range(digits.length() - 3, 0, -3):
		digits = digits.insert(i, text(",", "thousands separator"))
	return digits


## A distance in metres: "850 m", "12.4 km", "1,250 km".
static func distance(m: float) -> String:
	if m < 1000.0:
		return "%d m" % roundi(m)
	return "%s km" % (number(m / 1000.0, 1) if m < 99950.0 else whole(m / 1000.0))


## A date and a time saved as 2026-12-30T17:45:00: "30 Dec, 17:45".
static func moment(saved: String) -> String:
	var d := Time.get_datetime_dict_from_datetime_string(saved, false)
	if d.is_empty() or d.month == 0:
		return ""
	return "%d %s, %s" % [d.day, text(MONTHS[d.month - 1], "month"), text("%d:%02d") % [d.hour, d.minute]]


## Players are saved as "Player 1" and "Player 2" in every language; opponents have a name of their own.
## A time of the day in the game: 15:04.
static func clock(hour: float) -> String:
	var minutes := floori(hour * 60.0 + 0.01) % 1440
	return text("%d:%02d") % [minutes / 60, minutes % 60]


static func player(id: String) -> String:
	return text("Player %d") % id.get_slice(" ", 1).to_int() if id.begins_with("Player ") else id
