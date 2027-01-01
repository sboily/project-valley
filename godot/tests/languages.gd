extends "res://tests/support/game_test.gd"
## Every text of the game has a translation, and the language can be changed while playing.
## GAME_TEST=1 Godot --headless --audio-driver Dummy --path godot --script res://tests/languages.gd

## The texts given to tr(), tr_n(), L10n.text() and L10n.plural(): the text itself, then its context or its plural.
const CALLS := "(?:\\btr|\\btr_n|L10n\\.text|L10n\\.plural)\\(\"((?:[^\"\\\\]|\\\\.)*)\"(?:, \"((?:[^\"\\\\]|\\\\.)*)\")?"
const SAME_IN_FRENCH: Array[String] = ["Serre Chevalier", "Share", "PS", "Options", "L2", "R2", "L3", "R3", "Concept", "360°", "540°", "720°"]

var french: Translation


func run() -> void:
	french = load("res://locale/fr.po")
	_check_scripts()
	_check_tables()
	open_world(60.0)
	await wait_for_scenery()
	await _change_language_in_the_menu()
	await _check_the_road_in_french()
	_return_to_english()


# ------------------------------------------------------------------ the texts

func _check_scripts() -> void:
	var texts := _texts_in_scripts()
	var missing: Array[String] = []
	for text: String in texts:
		if not _is_translated(text, texts[text].context):
			missing.append("%s: %s" % [texts[text].script, text.left(60)])
	verify("%d texts in the scripts, all translated %s" % [texts.size(), missing], texts.size() > 200 and missing.is_empty())


func _is_translated(text: String, context: String) -> bool:
	return french.get_message(text) != "" or french.get_message(text, context) != "" or french.get_plural_message(text, context, 2) != ""


## Text -> where it is and its context, as they are once read by the engine.
func _texts_in_scripts() -> Dictionary:
	var found := {}
	var calls := RegEx.create_from_string(CALLS)
	for script in _scripts_in("res://src"):
		for use in calls.search_all(FileAccess.get_file_as_string(script)):
			found[use.get_string(1).c_unescape()] = {script = script, context = use.get_string(2).c_unescape()}
	return found


## Every script under a folder, however deep.
func _scripts_in(place: String) -> Array[String]:
	var found: Array[String] = []
	for file in DirAccess.get_files_at(place):
		if file.get_extension() == "gd":
			found.append(place.path_join(file))
	for inner in DirAccess.get_directories_at(place):
		found.append_array(_scripts_in(place.path_join(inner)))
	return found


func _check_tables() -> void:
	var names := _names_in_tables()
	var missing := names.filter(func(text: String) -> bool: return french.get_message(text) == "" and not text in SAME_IN_FRENCH)
	verify("%d names in the tables, all translated %s" % [names.size(), missing], missing.is_empty())


func _game_script(path: String) -> Variant:
	return load("res://src/%s.gd" % path)


## The names kept in constant tables, translated where they are shown.
func _names_in_tables() -> Array:
	var first := func(row: Variant) -> String: return row[0] if row is Array else row.name
	var second := func(row: Array) -> String: return row[1]
	var garage: Array = _game_script("car/garage").MODELS
	var wheel: Variant = _game_script("settings/steering_wheel")
	var choices: Variant = _game_script("menu/widgets/choice_row")
	var names: Array = settings.controls.ACTIONS.values().map(first)
	names.append_array(garage.map(func(model: Dictionary) -> String: return model.kind))
	var named_first: Array[Array] = [
		settings.DISTANCES, settings.GRASSES, settings.TRAFFICS, settings.TIME_RATES, settings.MOONS, settings.SEASONS, settings.SNOWS,
		settings.FUEL_RATES, settings.SHADOWS, settings.SMOOTHINGS, _game_script("race/opponents").LEVELS, _game_script("race/courses").RACES,
		_game_script("menu/pages/time_tab").MOMENTS, garage]
	for table in named_first:
		names.append_array(table.map(first))
	var named_second: Array[Array] = [_game_script("player/camera").VIEWS, wheel.STRENGTHS, wheel.AMPLITUDES]
	for table in named_second:
		names.append_array(table.map(second))
	for journey: Dictionary in _game_script("packs/journeys").LIST:
		names.append_array([journey.title, journey.about])
	names.append_array(_game_script("menu/pages/prepare_page").HOURS.map(first))
	names.append_array(_game_script("voyage/stages").LIST.slice(0, -1).map(func(stage: Dictionary) -> String: return stage.words))
	for stop: Dictionary in _game_script("voyage/photo_stops").LIST:
		names.append_array([stop.sight, stop.words])
	var lists: Array[Array] = [
		settings.SPLITS, settings.WEATHERS, _game_script("race/race_rules").NAMES, _game_script("flight/flight_views").NAMES,
		 wheel.NAMES, choices.NO_YES, choices.DRIVING, choices.GEARBOXES, _game_script("menu/map/start_choice").COMPASS,
		_game_script("menu/pages/settings_page").TABS]
	for list in lists:
		names.append_array(list)
	return names


# ------------------------------------------------------------------ the game

## What is written in front of the full screen setting.
func _title_of_setting() -> String:
	return world.menu.page.find_child("choice_full_screen", true, false).find_children("*", "Label", true, false)[0].text


func _change_language_in_the_menu() -> void:
	for page: String in ["pause", "two_players", "race", "standings"]:  # none of them may fail
		world.menu.open(page)
		await frames(1)
	world.menu.show_settings("Display")
	await frames(1)
	verify("settings in English: %s" % _title_of_setting(), _title_of_setting() == "Full screen")
	settings.adjust("language", "fr")
	await frames(2)
	verify("then in French, on the same page: %s" % _title_of_setting(),
		_title_of_setting() == "Plein écran" and root.gui_get_focus_owner().name == "choice_language")
	world.menu.close()


func _check_the_road_in_french() -> void:
	await seconds(0.5)
	var place: String = world.players[0].hud.get_node("Trip").text
	verify("dashboard in French: %s" % place.replace("\n", " / "), "m d'altitude" in place and " dans " in place)
	var time: String = world.day_cycle.text()
	verify("time %s, number %s, rank %s, player %s" % [time, L10n.number(2.5, 1), L10n.ordinal(1), L10n.player("Player 2")],
		" h " in time and L10n.number(2.5, 1) == "2,5" and L10n.ordinal(1) == "1er" and L10n.player("Player 2") == "Joueur 2")


func _return_to_english() -> void:
	settings.adjust("language", "en")
	var duration: String = L10n.duration(247.3)
	verify("back to English: %s, %s, %s, %s" % [world.day_cycle.text(), L10n.number(2.5, 1), L10n.ordinal(22), duration],
		L10n.number(2.5, 1) == "2.5" and L10n.ordinal(22) == "22nd" and L10n.ordinal(11) == "11th")
