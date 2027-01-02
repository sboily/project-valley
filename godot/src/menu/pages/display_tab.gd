class_name DisplayTab
extends SettingsTab
## Language, window, distance and quality of the picture, what is written on the screen.


func _init(menu: Menu) -> void:
	super(menu)
	_choice(tr("Language"), "language", ChoiceRow.column(L10n.LANGUAGES, 0), ChoiceRow.column(L10n.LANGUAGES, 1))
	_choice(tr("Full screen"), "full_screen", [false, true], ChoiceRow.NO_YES)
	_choice_from(tr("View distance"), "distance", Settings.DISTANCES)
	_choice_from(tr("Grass"), "grass", Settings.GRASSES)
	_choice_from(tr("Shadows"), "shadows", Settings.SHADOWS)
	_choice(tr("Image sharpness"), "sharpness", [0.6, 0.75, 1.0], [tr("Reduced"), tr("Balanced"), tr("Full")])
	_choice_from(tr("Smooth edges"), "smoothing", Settings.SMOOTHINGS)
	_choice(tr("Mirrors in the inside view"), "mirrors", [false, true], [tr("Sky reflection"), tr("Road behind")])
	_choice(tr("Speed and place in the inside view"), "on_screen_texts", [false, true], [tr("On the dashboard"), tr("Also on screen")])
	_choice(tr("Small round map on the screen"), "mini_map", [false, true], ChoiceRow.NO_YES)
	var last := _add_row(6)
	for choice: ChoiceRow in [
		ChoiceRow.new(tr("Vertical sync"), "vsync", [false, true], ChoiceRow.NO_YES),
		ChoiceRow.new(tr("Frames per second"), "frame_counter", [false, true], [tr("Hidden"), tr("Shown")]),
	]:
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		last.add_child(choice)
	var adjust := Look.button(tr("Adjust the picture to this computer"), menu.adjust_picture, 18, 8)
	adjust.name = "adjust"
	add_child(adjust)
	_add_help(tr("Full screen: also with F11 or Alt + Enter, and Ctrl + Cmd + F on a Mac. The game reopens the way you left it.\nIf the game stutters, let it adjust the picture by itself, or lower the smoothing of the edges, the shadows, then the sharpness."))
