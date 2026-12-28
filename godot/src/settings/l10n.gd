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


## Switches the whole game to this language; an empty code takes the system's, or English when the game does not speak
## it.
static func apply(code: String) -> void:
	TranslationServer.set_locale(code if code != "" else OS.get_locale())


static func is_french() -> bool:
	return TranslationServer.get_locale().begins_with("fr")


static func text(message: String, context := "") -> String:
	return TranslationServer.translate(message, context)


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


## Players are saved as "Player 1" and "Player 2" in every language; opponents have a name of their own.
static func player(id: String) -> String:
	return text("Player %d") % id.get_slice(" ", 1).to_int() if id.begins_with("Player ") else id
