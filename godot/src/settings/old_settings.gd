class_name OldSettings
## Reads the settings file that the game wrote while its code was still in French.
## The old file is only read, never changed: the game writes the new one beside it.

const FILE_PATH := "user://reglages.cfg"

const KEYS := {
	langue = "language", plein_ecran = "full_screen", synchro = "vsync", distance = "distance", ombres = "shadows", herbe = "grass",
	finesse = "sharpness", compteur = "frame_counter", direction = "steering_sensitivity", vibrations = "vibrations", aide = "stability",
	zone_morte = "dead_zone", trafic = "traffic", voiture = "car", volume_moteur = "engine_volume", volume_ambiance = "ambience_volume",
	heure = "hour", course = "time_rate", lune = "moon", nuages = "weather", saison = "season", neige = "snow", vue = "view",
	essence = "fuel_use", voiture2 = "car2", vue2 = "view2", partage = "split", echange = "swapped", boite = "gearbox", boite2 = "gearbox2",
	volant_amplitude = "wheel_range", volant_force = "wheel_force", retroviseurs = "mirrors", champ = "field_of_view",
	textes = "on_screen_texts", guide = "assisted", guide2 = "assisted2", epreuve = "race_id", adversaires = "opponents", niveau = "level",
	attente = "opponents_wait", course_trafic = "race_traffic", mesure_de = "custom_from", mesure_a = "custom_to",
}
const ACTIONS := {
	accelerer = "accelerate", freiner = "brake", gauche = "steer_left", droite = "steer_right", frein_main = "handbrake",
	rapport_plus = "gear_up", rapport_moins = "gear_down", vue = "view", camera_libre = "free_camera", phares = "headlights",
	heure_plus = "time_forward", heure_moins = "time_back", klaxon = "horn", cligno_gauche = "left_signal", cligno_droit = "right_signal",
	detresse = "hazard", plein = "refuel", recentrer = "recenter", carte = "map", suivant = "next_village", precedent = "previous_village",
}
const CARS := {compacte = "hatchback", toutterrain = "offroad", camion = "truck"}


## The old settings under their new names, or null when there is no old file.
static func read() -> ConfigFile:
	var old := ConfigFile.new()
	if old.load(FILE_PATH) != OK:
		return null
	var c := ConfigFile.new()
	_copy(old, "touches", c, "keys", ACTIONS)
	_copy(old, "reglages", c, "settings", KEYS)
	c.set_value("settings", "race_id", _race(c.get_value("settings", "race_id", "monetier")))
	for k: String in ["car", "car2"]:
		if c.has_section_key("settings", k):
			c.set_value("settings", k, _car(c.get_value("settings", k)))
	c.set_value("game", "position", old.get_value("partie", "position", []))
	var tanks := {}
	var old_tanks: Dictionary = old.get_value("partie", "reservoirs", {})
	for k: String in old_tanks:
		tanks[_car(k)] = old_tanks[k]
	c.set_value("game", "tanks", tanks)
	c.set_value("races", "points", _players(old.get_value("courses", "points", {})))
	var records := {}
	var old_records: Dictionary = old.get_value("courses", "records", {})
	for r: String in old_records:
		var times := _players(old_records[r])
		for who: String in times:
			times[who] = [times[who][0], _car(times[who][1])]
		records[_race(r)] = times
	c.set_value("races", "records", records)
	return c


static func _copy(old: ConfigFile, old_section: String, c: ConfigFile, section: String, names: Dictionary) -> void:
	if not old.has_section(old_section):
		return
	for k: String in old.get_section_keys(old_section):
		c.set_value(section, names.get(k, k), old.get_value(old_section, k))


static func _race(id: String) -> String:
	return "whole" if id == "grande" else "custom" + id.trim_prefix("mesure") if id == "mesure" or id.begins_with("mesure_") else id


## Name of a car, or of its tank: player 2's ends in "_2".
static func _car(key: String) -> String:
	var name := key.trim_suffix("_2")
	return CARS.get(name, name) + key.trim_prefix(name)


## The two players were "Joueur 1" and "Joueur 2" before the game was translated.
static func _players(d: Dictionary) -> Dictionary:
	var out := {}
	for n: String in d:
		out[n.replace("Joueur ", "Player ")] = d[n]
	return out
