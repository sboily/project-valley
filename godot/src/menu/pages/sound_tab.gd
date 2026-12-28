class_name SoundTab
extends SettingsTab
## Volume of the engine and of everything else.

const LEVELS: Array[float] = [0.0, 0.2, 0.4, 0.6, 0.8, 1.0]


func _init(menu: Menu) -> void:
	super(menu)
	var names := [tr("Muted"), tr("Very low"), tr("Low volume"), tr("Moderate"), tr("Normal"), tr("Loud")]
	_choice(tr("Engine"), "engine_volume", LEVELS, names)
	_choice(tr("Tyres, wind, impacts and traffic"), "ambience_volume", LEVELS, names)
	_add_help(tr("Sound is off while paused and in the free camera."))
