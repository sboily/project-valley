class_name SettingsPage
extends MenuPage
## One navigation bar across the settings. Keep the sky visible above the time controls.

const TABS: Array[String] = ["Car", "Time", "Controls", "Wheel", "Driving", "Display", "Sound", "About"]
const ICONS := {
	"Car": MenuIcons.CAR, "Time": MenuIcons.SKY, "Controls": MenuIcons.GAMEPAD, "Wheel": MenuIcons.WHEEL,
	"Driving": MenuIcons.ROAD, "Display": MenuIcons.DISPLAY, "Sound": MenuIcons.SOUND, "About": MenuIcons.ABOUT,
}

var _tab: SettingsTab


func _init(menu: Menu, tab_name: String) -> void:
	super(menu)
	var sees_scenery := tab_name == "Time"  # the time is chosen while looking at the landscape
	_darken(0.0 if sees_scenery else 0.56)
	var column := _add_panel(1096, 20, 14)
	var panel: PanelContainer = column.get_parent()
	if sees_scenery:
		panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
		panel.offset_top = -24
		panel.offset_bottom = -24
	else:
		panel.custom_minimum_size.y = 648
	_add_tab_buttons(column, tab_name)
	_tab = _create_tab(tab_name, menu)
	column.add_child(_tab)
	if tab_name != "About":
		_add_version()


func _ready() -> void:
	_tab.create_tween().tween_property(_tab, "modulate:a", 1.0, 0.12).from(0.55)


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
		"About":
			return AboutTab.new(menu)
	return GarageTab.new(menu)


func refresh() -> void:
	_tab.refresh()


func _add_tab_buttons(column: VBoxContainer, current: String) -> void:
	var row := _add_row(column, 4)
	for tab_name in TABS:
		var title := tr("Time and weather") if tab_name == "Time" else tr(tab_name)
		var b := Look.button(title, _menu.show_settings.bind(tab_name), 17, 7)
		b.icon = MenuIcons.icon(ICONS[tab_name])
		b.name = "tab_" + tab_name.to_lower()
		b.custom_minimum_size.y = 48
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_constant_override("h_separation", 6)
		if tab_name == current:
			Look.mark(b, Look.ACCENT, 7)
			first = b
		else:
			b.add_theme_stylebox_override("normal", Look.surface(Color.TRANSPARENT, 7))
			b.add_theme_color_override("icon_normal_color", Look.MUTED)
		row.add_child(b)
	var back := Look.button(tr("Back"), _menu.come_back, 17, 7)
	back.icon = MenuIcons.icon(MenuIcons.BACK)
	row.add_child(back)
