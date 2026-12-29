class_name MusicTags
extends RefCounted
## Title and artist written in a music file: ID3 (MP3), or the comments of an Ogg Vorbis file. Failing that, the name of
## the file, which is often "Artist - Title". The files are the player's: nothing they hold is taken for granted.

const LONGEST := 1 << 12  ## a title takes less than this (bytes)
const MOST_FRAMES := 200
const START_OF_OGG := 1 << 16  ## the comments are near the start, unless a large picture comes first
## Names of the two fields: ID3v2.2, then the later versions.
const ID3_FIELDS := {"TT2": "title", "TP1": "artist", "TIT2": "title", "TPE1": "artist"}


## {title, artist}, the artist possibly empty.
static func read(path: String) -> Dictionary:
	var found := {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file:
		if file.get_buffer(3).get_string_from_ascii() == "ID3":
			found = _read_id3(file)
		elif path.get_extension().to_lower() == "ogg":
			file.seek(0)
			found = _read_vorbis(file.get_buffer(START_OF_OGG))
		if found.get("title", "") == "" and file.get_length() > 128:
			found = _read_old_id3(file)
	if found.get("title", "") == "":
		return from_name(path)
	return {title = found.title, artist = found.get("artist", "")}


## A number in front, as in "03 - Title" or "03. Artist - Title", is that of the track.
static func from_name(path: String) -> Dictionary:
	var words := path.get_file().get_basename().replace("_", " ")
	var unnumbered := words.lstrip("0123456789").trim_prefix(".").trim_prefix(" -").strip_edges()
	var numbered := words.length() - words.lstrip("0123456789").length() in [1, 2, 3] and unnumbered != ""
	var parts := (unnumbered if numbered else words).split(" - ", true, 1)
	if parts.size() == 2:
		return {artist = _tidy(parts[0]), title = _tidy(parts[1])}
	return {artist = "", title = _tidy(parts[0])}


static func _read_id3(file: FileAccess) -> Dictionary:
	var found := {}
	var version := file.get_8()
	file.get_16()  # revision, options
	var end := 10 + _seven_bits(file.get_buffer(4))
	var name_size := 3 if version == 2 else 4
	for i in MOST_FRAMES:
		if file.get_position() + 10 > mini(end, file.get_length()):
			break
		var field: String = file.get_buffer(name_size).get_string_from_ascii()
		var size := _size_of(file.get_buffer(name_size), version)
		if version > 2:
			file.get_16()
		if field == "" or size <= 0:
			break
		var next := file.get_position() + size
		if ID3_FIELDS.has(field) and size < LONGEST:
			found[ID3_FIELDS[field]] = _tidy(_text(file.get_buffer(size)))
			if found.size() == 2:
				break
		file.seek(mini(next, file.get_length()))
	return found


static func _size_of(bytes: PackedByteArray, version: int) -> int:
	if version > 3:
		return _seven_bits(bytes)
	var size := 0
	for byte in bytes:
		size = size << 8 | byte
	return size


static func _seven_bits(bytes: PackedByteArray) -> int:
	var size := 0
	for byte in bytes:
		size = size << 7 | byte & 127
	return size


## The first byte tells how the rest is written: Latin letters, UTF-16 (with or without a mark of the order), UTF-8.
static func _text(bytes: PackedByteArray) -> String:
	if bytes.size() < 2:
		return ""
	var letters := bytes.slice(1)
	match bytes[0]:
		1:
			return _until_zero(letters, 2).get_string_from_utf16()
		2:
			letters = _until_zero(letters, 2)
			for i in range(0, letters.size() - 1, 2):
				var high := letters[i]
				letters[i] = letters[i + 1]
				letters[i + 1] = high
			return letters.get_string_from_utf16()
		3:
			return _until_zero(letters, 1).get_string_from_utf8()
	return _latin(letters)


## Only what comes before the first null character. width: of a character (bytes).
static func _until_zero(bytes: PackedByteArray, width: int) -> PackedByteArray:
	for i in range(0, bytes.size() - width + 1, width):
		if bytes[i] == 0 and bytes[i + width - 1] == 0:
			return bytes.slice(0, i)
	return bytes


static func _latin(bytes: PackedByteArray) -> String:
	var text := ""
	for byte in _until_zero(bytes, 1):
		text += char(byte)
	return text


## The first version of ID3: the last 128 bytes.
static func _read_old_id3(file: FileAccess) -> Dictionary:
	file.seek(file.get_length() - 128)
	var bytes := file.get_buffer(128)
	if bytes.size() < 128 or bytes.slice(0, 3).get_string_from_ascii() != "TAG":
		return {}
	return {title = _tidy(_latin(bytes.slice(3, 33))), artist = _tidy(_latin(bytes.slice(33, 63)))}


## The comments of Vorbis: a number of "NAME=text", each preceded by its length.
static func _read_vorbis(bytes: PackedByteArray) -> Dictionary:
	var found := {}
	var start := 0
	while start >= 0 and start + 7 < bytes.size() and bytes.slice(start, start + 7) != PackedByteArray([3, 118, 111, 114, 98, 105, 115]):
		start = bytes.find(3, start + 1)
	if start < 0 or start + 15 > bytes.size():
		return found
	var place := start + 7
	place += 4 + bytes.decode_u32(place)  # who wrote the file
	if place + 4 > bytes.size():
		return found
	var count := mini(bytes.decode_u32(place), MOST_FRAMES)
	place += 4
	for i in count:
		if place + 4 > bytes.size():
			break
		var size := bytes.decode_u32(place)
		place += 4
		if place + size > bytes.size():
			break
		if size < LONGEST:
			var comment := bytes.slice(place, place + size).get_string_from_utf8()
			var field := comment.get_slice("=", 0).to_lower()
			if field in ["title", "artist"]:
				found[field] = _tidy(comment.substr(field.length() + 1))
		place += size
	return found


static func _tidy(text: String) -> String:
	return text.replace("\n", " ").replace("\r", " ").replace("\t", " ").strip_edges().left(120)
