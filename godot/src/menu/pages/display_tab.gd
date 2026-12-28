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
	_choice(tr("Mirrors in the inside view"), "mirrors", [false, true], [tr("Sky reflection"), tr("Road behind")])
	_choice(tr("Speed and place in the inside view"), "on_screen_texts", [false, true], [tr("On the dashboard"), tr("Also on screen")])
	_choice(tr("Small round map on the screen"), "mini_map", [false, true], ChoiceRow.NO_YES)
	_choice(tr("Vertical sync"), "vsync", [false, true], ChoiceRow.NO_YES)
	_choice(tr("Frames per second"), "frame_counter", [false, true], [tr("Hidden"), tr("Shown")])
	_add_help(tr("Full screen: also with F11, Alt + Enter or Ctrl + Cmd + F. The game reopens the way you left it.\nIf the game stutters: lower the image sharpness, then the shadows and the grass."))
