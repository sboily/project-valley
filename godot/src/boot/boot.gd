extends Control
## First scene: goes straight to the game when the scenery is there; otherwise the first start chooses a journey and downloads it.


func _ready() -> void:
	_tell_the_version()
	if Packs.local or Packs.playable() and not Settings.value("first_drive"):
		_drive.call_deferred()
		return
	add_child(Look.backdrop())
	var start := FirstStart.new()
	start.over.connect(func() -> void:
		Menu.leaves_at_once = true
		_drive())
	add_child(start)


## In the title of the window, and at the head of the messages that players join to a report.
func _tell_the_version() -> void:
	var title := "%s %s" % [ProjectSettings.get_setting("application/config/name"), ProgramVersion.current()]
	get_window().title = title
	print("%s, scenery %s" % [title, "of this project" if Packs.local else str(Packs.release_in_use())])


func _drive() -> void:
	get_tree().change_scene_to_file("res://src/world/world.tscn")
