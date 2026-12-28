class_name SettingsPage
extends MenuPage
## The settings, in tabs.

const TABS: Array[String] = ["Car", "Time", "Controls", "Wheel", "Driving", "Display", "Sound"]

var _tab: SettingsTab


func _init(menu: Menu, tab_name: String) -> void:
	super(menu)
	var sees_scenery := tab_name == "Time"  # the time is chosen while looking at the landscape
	_darken(0.0 if sees_scenery else 0.55)
	var column := _add_panel(900, 26, 8)
	var panel: PanelContainer = column.get_parent()
	if sees_scenery:
		panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
		panel.offset_top = -24
		panel.offset_bottom = -24
	else:
		panel.custom_minimum_size.y = 640
	_add_tab_buttons(column, tab_name)
	column.add_child(Look.space(4))
	_tab = _create_tab(tab_name, menu)
	column.add_child(_tab)
	_add_version()


static func _create_tab(tab_name: String, menu: Menu) -> SettingsTab:
	match tab_name:
		"Time":
			return TimeTab.new(menu)
		"Controls":
			return ControlsTab.new(menu)
		"Wheel":
			return WheelTab.new(menu)
		"Driving":
			return DrivingTab.new(menu)
		"Display":
			return DisplayTab.new(menu)
		"Sound":
			return SoundTab.new(menu)
	return GarageTab.new(menu)


func refresh() -> void:
	_tab.refresh()


func _add_tab_buttons(column: VBoxContainer, current: String) -> void:
	var row := _add_row(column, 8)
	for tab_name: String in TABS:
		var b := Look.button(tr("Time and weather") if tab_name == "Time" else tab_name, _menu.show_settings.bind(tab_name), 19)
		if tab_name == current:
			Look.mark(b, Look.GREEN, Look.WHITE)
			first = b
		row.add_child(b)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	row.add_child(Look.button(tr("Back"), _menu.come_back))
