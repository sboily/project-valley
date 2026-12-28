class_name WheelTab
extends SettingsTab
## The steering wheel: what it sends, live, its settings and its buttons.


func _init(menu: Menu) -> void:
	super(menu)
	var state := Look.label("", 16, Look.BLACK)
	state.name = "wheel_state"
	state.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	state.custom_minimum_size = Vector2(840, 0)
	add_child(state)
	var row := _add_row(18)
	row.add_child(WheelView.new(state))
	var choices := VBoxContainer.new()
	choices.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choices.add_theme_constant_override("separation", 6)
	row.add_child(choices)
	var strengths := SteeringWheel.STRENGTHS
	var ranges := SteeringWheel.AMPLITUDES
	choices.add_child(ChoiceRow.new(tr("Force feedback"), "wheel_force", ChoiceRow.column(strengths, 0), ChoiceRow.column(strengths, 1)))
	choices.add_child(ChoiceRow.new(tr("Lock to lock"), "wheel_range", ChoiceRow.column(ranges, 0), ChoiceRow.column(ranges, 1)))
	choices.add_child(ChoiceRow.new(tr("Gearbox"), "gearbox", [0, 1], ChoiceRow.GEARBOXES))
	_add_buttons()
	_add_help(tr("In the menus: D-pad or red dial to move, × or Enter to confirm, Circle to go back.\nManual gearbox: the paddles change gear; at a standstill, the left one engages reverse."), 14)


func _add_buttons() -> void:
	var grid := _add_grid(4, 18, 2)
	for action: String in Controls.ACTIONS:
		if action in Devices.DRIVING_ACTIONS:
			continue  # the wheel and the pedals themselves
		var label := Look.label(Controls.short_name(action), 16, Look.BLACK)
		label.custom_minimum_size.x = 226
		grid.add_child(label)
		var b := BindingButton.new(action, Controls.WHEEL, 15, 3)
		b.custom_minimum_size = Vector2(190, 26)
		grid.add_child(b)
