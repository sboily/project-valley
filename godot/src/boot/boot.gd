extends Control
## First scene: goes straight to the game when the scenery is there, otherwise offers to download it.


func _ready() -> void:
	_tell_the_version()
	if Packs.playable():
		_drive.call_deferred()
		return
	add_child(Look.backdrop())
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
