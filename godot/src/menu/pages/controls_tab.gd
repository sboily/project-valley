class_name ControlsTab
extends SettingsTab
## The keys and gamepad buttons of each action.


func _init(menu: Menu) -> void:
	super(menu)
	var grid := _add_grid(4, 8, 1)
	for title: String in ["", tr("Keyboard"), tr("Keyboard (2nd choice)"), tr("Gamepad")]:
		grid.add_child(Look.label(title, 14, Look.GREY))
	for action: String in Controls.ACTIONS:
		var label := Look.label(Controls.ACTIONS[action][0], 14, Look.BLACK)
		label.custom_minimum_size.x = 270
		grid.add_child(label)
		for slot: int in [Controls.KEY_1, Controls.KEY_2, Controls.GAMEPAD]:
			var b := BindingButton.new(action, slot, 13, 1)
			b.custom_minimum_size = Vector2(176, 20)
			grid.add_child(b)
	add_child(Look.space(2))
	var row := _add_row(16)
	var gamepads := Input.get_connected_joypads()
	var found := tr("Gamepad connected: %s.") % Input.get_joy_name(gamepads[0]) if not gamepads.is_empty() else tr("No gamepad connected.")
	var help := Look.label(found + tr(" Esc cancels a choice, Delete clears it. D-pad left or right: a short press sets the turn signal, a long press changes village. The right stick, or the mouse with its button held, turns the camera; the wheel moves it away."), 14, Look.GREY)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(help)
	row.add_child(Look.button(tr("Default controls"), Settings.reset_controls, 15, 8))
