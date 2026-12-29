class_name RadioStation
extends RefCounted
## One tile of the radio, and where its programme is. A station plays on while nobody listens; the player's own music
## waits for them.

const LONGEST_FRAME := 2.0  ## a programme never jumps by more than this (s)

var key := ""
var title := ""  ## its name
var style := ""  ## of its music; empty for the player's own
var cover: Texture2D  ## its tile; none for the player's own music
var live := true  ## goes on by itself, like a radio
var tracks: Array[Dictionary] = []  ## file, title, artist, seconds (0 as long as nobody knows)
var position := 0.0  ## in the track being played (s)
var _order: Array[int] = []
var _rank := 0


## A station as described by stations.json, already on the air: nobody knows what is playing nor since when.
static func read(from: Dictionary, folder: String) -> RadioStation:
	var station := RadioStation.new()
	station.key = str(from.get("key", ""))
	station.title = str(from.get("name", ""))
	station.style = str(from.get("style", ""))
	for track: Dictionary in from.get("tracks", []):
		station.tracks.append({
			file = folder + str(track.get("file", "")), title = str(track.get("title", "")),
			artist = str(track.get("artist", "")), seconds = float(track.get("seconds", 0.0)),
		})
	var picture := Image.load_from_file(folder + station.key + ".png")
	if picture:
		picture.generate_mipmaps()
		station.cover = ImageTexture.create_from_image(picture)
	station.shuffle()
	station.position = randf() * 0.8 * float(station.now().get("seconds", 0.0))
	return station


## A new order, which does not start with the track that has just been played.
func shuffle() -> void:
	var last := _order[-1] if not _order.is_empty() else -1
	_order.assign(range(tracks.size()))
	_order.shuffle()
	if _order.size() > 1 and _order[0] == last:
		_order[0] = _order[-1]
		_order[-1] = last
	_rank = 0
	position = 0.0


## The track being played; empty if there is none.
func now() -> Dictionary:
	return tracks[_order[_rank]] if _rank < _order.size() else {}


## The one that will follow, to have it ready in time.
func coming() -> Dictionary:
	return tracks[_order[_rank + 1]] if _rank + 1 < _order.size() else {}


func next_track() -> void:
	position = 0.0
	_rank += 1
	if _rank >= _order.size():
		shuffle()


## Leaves out a track that cannot be played.
func give_up(track: Dictionary) -> void:
	var index := tracks.find(track)
	if index < 0:
		return
	var current := now()
	tracks.remove_at(index)
	_order.erase(index)
	for i in _order.size():
		_order[i] -= int(_order[i] > index)
	if current == track:
		position = 0.0
	if _rank >= _order.size():
		shuffle()


## Time passes. listened_to: the end of the track is then heard, and next_track() called by whoever plays it.
func advance(delta: float, listened_to: bool) -> void:
	if not (live or listened_to) or tracks.is_empty():
		return
	position += minf(delta, LONGEST_FRAME)
	if not listened_to and position >= float(now().seconds):
		next_track()
