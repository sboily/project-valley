class_name OwnMusic
extends RadioStation
## The player's own music: the files of a folder of their computer, in a random order. They are only read, and stay where
## they are. Unlike a station, it waits when nobody listens.

const FORMATS: Array[String] = ["mp3", "ogg", "wav"]
const MOST_FILES := 5000
const DEEPEST := 6  ## folders within folders

var folder := ""
var searching := false
var _task := -1
var _found: Array[String] = []  ## written by the task, read once it is over
var _again := false  ## the folder changed during the search


func _init() -> void:
	key = "own"
	live = false


## Lists the files of this folder, in a thread: there may be thousands of them, on a slow disk.
func look_in(chosen: String) -> void:
	if chosen == folder:
		return
	folder = chosen
	tracks.clear()
	shuffle()
	if _task >= 0:
		_again = true
	elif folder != "":
		_start()


func _start() -> void:
	_again = false
	searching = true
	_task = WorkerThreadPool.add_task(_search.bind(folder), false, "own music")


## True once the search has just ended: there are new tracks.
func has_arrived() -> bool:
	if _task < 0 or not WorkerThreadPool.is_task_completed(_task):
		return false
	leave()
	if _again and folder != "":
		_start()
		return false
	if _again:
		return true
	for path in _found:
		tracks.append({file = path, seconds = 0.0}.merged(MusicTags.from_name(path)))
	shuffle()
	return true


## Waits for the search, if there is one: a thread must not outlive the game.
func leave() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	searching = false


func _search(start: String) -> void:
	_found = []
	_search_folder(start, 0)


func _search_folder(place: String, depth: int) -> void:
	for file in DirAccess.get_files_at(place):
		if file.get_extension().to_lower() in FORMATS and not file.begins_with(".") and _found.size() < MOST_FILES:
			_found.append(place.path_join(file))
	if depth < DEEPEST:
		for inner in DirAccess.get_directories_at(place):
			if not inner.begins_with("."):
				_search_folder(place.path_join(inner), depth + 1)
