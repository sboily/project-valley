extends SceneTree
## Writes one Godot pack from a list made by writing.py: [[path in the game, file on the disk], ...]
## Godot --headless --path godot --script "$PWD/tools/workshop/packs/write_pack.gd" -- LIST.json PACK.pck


func _initialize() -> void:
	var arguments := OS.get_cmdline_user_args()
	var list_file := arguments[0]
	var pack_file := arguments[1]
	var packer := PCKPacker.new()
	var state := packer.pck_start(pack_file)
	for entry: Array in JSON.parse_string(FileAccess.get_file_as_string(list_file)):
		if state == OK:
			state = packer.add_file(entry[0], entry[1])
	if state == OK:
		state = packer.flush()
	if state != OK:
		printerr("%s: %s" % [pack_file, error_string(state)])
	quit(state)
