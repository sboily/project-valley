extends Control
## First scene: goes straight to the game when the scenery is there, otherwise offers to download it.


func _ready() -> void:
	_tell_the_version()
	if Packs.playable():
		_drive.call_deferred()
		return
	var picture := TextureRect.new()
	picture.texture = load("res://src/menu/backdrop.jpg")
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(picture)
	var page := SceneryPage.new(true)
	page.left.connect(_drive)
	page.restart.connect(func() -> void:
		OS.set_restart_on_exit(true)
		get_tree().quit())
	add_child(page)


## In the title of the window, and at the head of the messages that players join to a report.
func _tell_the_version() -> void:
	get_window().title = "%s %s" % [ProjectSettings.get_setting("application/config/name"), ProgramVersion.current()]
	print("Project Valley %s, scenery %s" % [ProgramVersion.current(), "of this project" if Packs.local else str(Packs.release_in_use())])


func _drive() -> void:
	get_tree().change_scene_to_file("res://src/world/world.tscn")
