class_name MusicLoader
extends RefCounted
## Opens the music files in a thread, one at a time: the game does not wait for the disk.

const KEPT := 3  ## files kept open: the one being played, the next one, the last one of another station

var _task := -1
var _file := ""  ## the one being opened
var _opened: AudioStream  ## written by the task, read once it is over
var _tags := {}
var _ready := {}  ## file -> its sound, null if it cannot be read, and what it says of itself


## Asks for a track; asking again changes nothing. named: title and artist are already known.
func want(track: Dictionary, named: bool) -> void:
	collect()
	if track.is_empty() or _task >= 0 or _ready.has(track.file):
		return
	_file = track.file
	_task = WorkerThreadPool.add_task(_open.bind(_file, named), true, "music")


func is_ready(track: Dictionary) -> bool:
	collect()
	return _ready.has(track.file)


## The sound of a track that is ready; null if the file cannot be read.
func sound_of(track: Dictionary) -> AudioStream:
	return _ready[track.file][0]


## What the file says of itself.
func tags_of(track: Dictionary) -> Dictionary:
	return _ready[track.file][1]


func collect() -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		leave()
		while _ready.size() >= KEPT:
			_ready.erase(_ready.keys()[0])
		_ready[_file] = [_opened, _tags]
		_opened = null


## Waits for the file being opened: a thread must not outlive the game.
func leave() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1


func _open(file: String, named: bool) -> void:
	_opened = null
	_tags = {} if named else MusicTags.read(file)
	if not FileAccess.file_exists(file):
		return
	var sound: AudioStream
	match file.get_extension().to_lower():
		"mp3":
			sound = AudioStreamMP3.load_from_file(file)
		"ogg":
			sound = AudioStreamOggVorbis.load_from_file(file)
		"wav":
			sound = AudioStreamWAV.load_from_file(file)
	if sound and sound.get_length() > 0.5:
		_opened = sound
