extends Control
## First scene: goes straight to the game when the scenery is there, otherwise offers to download it.


func _ready() -> void:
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
	add_child(page)


func _drive() -> void:
	get_tree().change_scene_to_file("res://src/world/world.tscn")
