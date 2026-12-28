class_name DrivingTab
extends SettingsTab
## How the car drives, the view, the traffic, fuel, and what the gamepad does.


func _init(menu: Menu) -> void:
	super(menu)
	_choice(tr("Driving view"), "view", ChoiceRow.column(Camera.VIEWS, 0), ChoiceRow.column(Camera.VIEWS, 1))
	_choice(tr("Inside view angle"), "field_of_view", [50, 56, 62, 68, 74], [tr("Very narrow"), tr("Narrow"), tr("Normal"), tr("Wide"), tr("Very wide")])
	var paces := [tr("Very gentle"), tr("Gentle"), tr("Standard"), tr("Quick"), tr("Very quick")]
	_choice(tr("Steering sensitivity"), "steering_sensitivity", [0.6, 0.8, 1.0, 1.2, 1.4], paces)
	_choice(tr("Stability control"), "stability", [false, true], ChoiceRow.NO_YES)
	_choice(tr("Driving"), "assisted", [false, true], ChoiceRow.DRIVING)
	_choice(tr("Back on the road by itself"), "self_return", [false, true], [tr("No"), tr("After %d seconds") % int(Placement.OFF_ROAD)])
	_choice_from(tr("Traffic on the road"), "traffic", Settings.TRAFFICS)
	_choice_from(tr("Fuel consumption"), "fuel_use", Settings.FUEL_RATES)
	_choice(tr("Gearbox"), "gearbox", [0, 1], ChoiceRow.GEARBOXES)
	_choice(tr("Gamepad vibration"), "vibrations", [0.0, 0.35, 0.7, 1.0], [tr("Off"), tr("Mild"), tr("Medium"), tr("Intense")])
	_choice(tr("Stick dead zone"), "dead_zone", [0.05, 0.12, 0.2, 0.3], [tr("Very low"), tr("Normal"), tr("Wide"), tr("Very wide")])
	_add_help(tr("Stability control corrects skids. Without it, the car slides more easily.\nAssisted driving keeps the car on the road and brakes by itself before bends: you only have to accelerate."))
