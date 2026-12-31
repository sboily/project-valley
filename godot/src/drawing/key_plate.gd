class_name KeyPlate
## What the driver is asked to do, at the bottom of their picture: a white plate with a black border, and the key to press on a
## yellow background.

const TEXT_SIZE := 19
const BLACK := Color("15171a")
const YELLOW := Color("ffc800")
const FROM_BOTTOM := 176.0  ## (px)
const HIGHER := 26.0  ## in a narrow picture, to stay above what is written about the fuel (px)
const LINE := 25.0  ## between two lines, when the text does not fit in the width of the picture (px)

static var _font := Look.bold(700)
static var _plate := Look.plate(Color("f3f3ee"), BLACK, 0)
static var _key := Look.plate(YELLOW, BLACK, 0)


## on: covers the whole picture; key: may be empty.
static func draw(on: Control, key: String, text: String) -> void:
	var frame := place(on.size, key, text)
	on.draw_style_box(_plate, frame)
	if key != "":
		var badge := Rect2(frame.position + Vector2(8, (frame.size.y - 28.0) / 2.0), Vector2(_key_width(key), 28))
		on.draw_style_box(_key, badge)
		Lettering.write(on, key, badge.position + Vector2(9, 21), TEXT_SIZE, BLACK, 0.0, _font)
	var lines := _lines(on.size, key, text)
	for i in lines.size():
		Lettering.write(on, lines[i], frame.position + Vector2(_text_x(key), 29 + LINE * i), TEXT_SIZE, BLACK, 0.0, _font)


## Where the plate goes in a picture of this size: beside the small map, and upwards if it takes several lines.
static func place(picture: Vector2, key: String, text: String) -> Rect2:
	var width := 0.0
	var lines := _lines(picture, key, text)
	for line in lines:
		width = maxf(width, Lettering.width(line, TEXT_SIZE, _font) + 14.0 + _text_x(key))
	var high := 44.0 + LINE * (lines.size() - 1)
	var room := MiniMap.room_beside(picture)
	var bottom := picture.y - FROM_BOTTOM + 44.0 - (HIGHER if picture.x < MiniMap.NARROW else 0.0)
	return Rect2((room.x + room.y - width) / 2.0, bottom - high, width, high)


static func _lines(picture: Vector2, key: String, text: String) -> PackedStringArray:
	var room := MiniMap.room_beside(picture)
	return Lettering.folded(text, TEXT_SIZE, room.y - room.x - 14.0 - _text_x(key), _font)


static func _key_width(key: String) -> float:
	return Lettering.width(key, TEXT_SIZE, _font) + 18.0 if key != "" else 0.0


static func _text_x(key: String) -> float:
	return 14.0 + (_key_width(key) + 8.0 if key != "" else 0.0)
