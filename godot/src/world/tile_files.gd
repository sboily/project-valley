class_name TileFiles
extends RefCounted
## Where the files of a tile are. Those of the route are in res://assets; a side road (branches.gd) lays its own over
## them, in a folder with the same subfolders, and only brings the photos and the snowbanks that the route does not have.
## Never changes once made: the background tasks read it.

const ROUTE := "res://assets/"

var name: String  ## "1890_12584"
var signs: Material  ## the sheet of the signs of a side road; nothing on the route
var _folder: String


func _init(name_: String, folder := ROUTE, signs_: Material = null) -> void:
	name = name_
	_folder = folder
	signs = signs_


func model() -> String:
	return _folder + "tiles/%s.gltf" % name


func photo() -> String:
	return _own_or_of_route("textures/ground/%s.jpg" % name)


## picture: "relief" or "control".
func picture(kind: String) -> String:
	return _folder + "textures/%s/%s.png" % [kind, name]


## What stands on the tile: "trees", "gardens", "flowers", "bushes", "grass", "rocks", "objects" or "shapes". The file may not exist.
func things(kind: String) -> String:
	return _folder + "%s/%s.%s" % [kind, name, kind]


func snow() -> String:
	var file := "snow/%s.snow" % name
	return _folder + file if FileAccess.file_exists(_folder + file) else ROUTE + file


func _own_or_of_route(file: String) -> String:
	return _folder + file if ResourceLoader.exists(_folder + file) else ROUTE + file
