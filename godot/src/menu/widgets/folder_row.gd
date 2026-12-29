class_name FolderRow
extends Button
## A row of settings whose value is a folder of the player's computer, chosen in the window of their system.

var _key: String
var _title: String
var _value := Look.label("", 18, Look.BLACK, true)


## key: name of the setting.
func _init(title: String, key: String) -> void:
	_title = title
	_key = key
	name = "folder_" + key
	custom_minimum_size.y = 41
	Look.style(self, 18, 10)
	var row := Look.fill_with_row(self, 18)
	var label := Look.label(title, 18, Look.BLACK)
	label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_value.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_value.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(label)
	row.add_child(_value)
	pressed.connect(_ask)
	Settings.change.connect(_show_value)
	_show_value()


func _show_value() -> void:
	var folder: String = Settings.value(_key)
	_value.text = tr("Choose a folder…") if folder == "" else folder.replace(OS.get_environment("HOME"), "~") if OS.has_environment("HOME") else folder


func _ask() -> void:
	var start: String = Settings.value(_key)
	if start == "":
		start = OS.get_system_dir(OS.SYSTEM_DIR_MUSIC)
	if DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		var answer := func(chosen: bool, paths: PackedStringArray, _filter: int) -> void:
			if chosen and not paths.is_empty():
				choose(paths[0])
		DisplayServer.file_dialog_show(_title, start, "", false, DisplayServer.FILE_DIALOG_MODE_OPEN_DIR, [], answer)
		return
	var window := FileDialog.new()
	window.access = FileDialog.ACCESS_FILESYSTEM
	window.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	window.current_dir = start
	window.dir_selected.connect(choose)
	window.visibility_changed.connect(func() -> void:
		if not window.visible:
			window.queue_free())
	add_child(window)
	window.popup_centered_ratio(0.7)


func choose(folder: String) -> void:
	Settings.adjust(_key, folder)
