class_name ControlsTab
extends SettingsTab
## What the gamepad does, and the keys and gamepad buttons of each action. The list is longer than the page: it follows the row being chosen.

const NAME_WIDTH := 319.0
const BUTTON_WIDTH := 228.0
const LIST_HEIGHT := 372.0

func _init(menu: Menu) -> void:
	super(menu)
	_choice(tr("Gamepad vibration"), "vibrations", [0.0, 0.35, 0.7, 1.0], [tr("Off"), tr("Mild"), tr("Medium"), tr("Intense")])
	_choice(tr("Stick dead zone"), "dead_zone", [0.05, 0.12, 0.2, 0.3], [tr("Very low"), tr("Normal"), tr("Wide"), tr("Very wide")])
	add_child(Look.space(4))
	var titles := _add_row(8)
	for title: String in ["", tr("Keyboard"), tr("Keyboard (2nd choice)"), tr("Gamepad")]:
		var label := Look.label(title, 14, Look.MUTED)
		label.custom_minimum_size.x = NAME_WIDTH if title == "" else BUTTON_WIDTH
		if title != "":
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		titles.add_child(label)
	var list := ScrollContainer.new()
	list.custom_minimum_size.y = LIST_HEIGHT
	list.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list.follow_focus = true
	add_child(list)
	var grid := _add_grid(4, 8, 3)
	grid.reparent(list, false)
	for action: String in Controls.ACTIONS:
		var label := Look.label(Controls.ACTIONS[action][0], 16, Look.TEXT)
		label.custom_minimum_size.x = NAME_WIDTH
		grid.add_child(label)
		for slot: int in [Controls.KEY_1, Controls.KEY_2, Controls.GAMEPAD]:
			var b := BindingButton.new(action, slot, 15, 3)
			b.custom_minimum_size = Vector2(BUTTON_WIDTH, 26)
			grid.add_child(b)
	add_child(Look.space(2))
	var row := _add_row(16)
	var gamepads := Input.get_connected_joypads()
	var found := tr("Gamepad connected: %s.") % Input.get_joy_name(gamepads[0]) if not gamepads.is_empty() else tr("No gamepad connected.")
	var help := Look.label(found + tr(" Esc cancels a choice, Delete clears it. D-pad left or right: a short press sets the turn signal, a long press changes village. The right stick, or the mouse with its button held, turns the camera; the wheel moves it away."), 14, Look.MUTED)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(help)
	row.add_child(Look.button(tr("Default controls"), Settings.reset_controls, 15, 8))
