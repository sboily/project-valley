class_name SoundTab
extends SettingsTab
## Volume of the engine, of the radio and of everything else, and how the radio is heard.

const LEVELS: Array[float] = [0.0, 0.2, 0.4, 0.6, 0.8, 1.0]


func _init(menu: Menu) -> void:
	super(menu)
	var names := [tr("Muted"), tr("Very low"), tr("Low volume"), tr("Moderate"), tr("Normal"), tr("Loud")]
	_volume(tr("Engine"), "engine_volume", names)
	_volume(tr("Tyres, wind, impacts and traffic"), "ambience_volume", names)
	_volume(tr("Radio"), "radio_volume", names)
	add_child(Look.space(12))
	_choice(tr("Radio, seen from outside the car"), "radio_muffled", [false, true], [tr("As if inside"), tr("Muffled")])
	_choice(tr("Stations in the tunnels"), "radio_tunnels", [false, true], [tr("Clear"), tr("They crackle")])
	add_child(FolderRow.new(tr("My music"), "music_folder"))
	add_child(Look.space(12))
	var controls := Settings.controls
	_add_help(tr("Radio: %s shows the stations, %s and %s change station. On a gamepad, hold %s, then use the d-pad or the gear buttons.\nMy music plays the MP3, Ogg and WAV files of a folder of your computer, in a random order. They stay where they are.") % [
		controls.label("radio", Controls.KEY_1), controls.label("previous_station", Controls.KEY_1), controls.label("next_station", Controls.KEY_1),
		controls.label("radio", Controls.GAMEPAD)])
	_add_help(tr("Sound is off while paused and in the free camera."))
	if _world.radio.lacks_stations():
		_add_help(tr("The four stations are a download of their own: Menu > Scenery."))
	if _world.radio.credits != "":
		_add_help(tr("Music of the stations: %s") % _world.radio.credits, 13)


func _volume(title: String, key: String, names: Array) -> void:
	var volume := ChoiceRow.new(title, key, LEVELS, names, true)
	volume.custom_minimum_size.y = 56
	add_child(volume)
