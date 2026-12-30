class_name KeyPlate
## What the driver is asked to do, at the bottom of their picture: a white plate with a black border, and the key to press on a
## yellow background.

const TEXT_SIZE := 19
const BLACK := Color("15171a")
const YELLOW := Color("ffc800")
const FROM_BOTTOM := 176.0  ## (px)

static var _font := Look.bold(700)
static var _plate := Look.plate(Color("f3f3ee"), BLACK, 0)
static var _key := Look.plate(YELLOW, BLACK, 0)


## on: covers the whole picture; key: may be empty.
static func draw(on: Control, key: String, text: String) -> void:
	var key_width := Lettering.width(key, TEXT_SIZE, _font) + 18.0 if key != "" else 0.0
	var text_x := 14.0 + (key_width + 8.0 if key != "" else 0.0)
	var width := Lettering.width(text, TEXT_SIZE, _font) + 14.0 + text_x
	var frame := Rect2((on.size.x - width) / 2.0, on.size.y - FROM_BOTTOM, width, 44.0)
	on.draw_style_box(_plate, frame)
	if key != "":
		var badge := Rect2(frame.position + Vector2(8, 8), Vector2(key_width, 28))
		on.draw_style_box(_key, badge)
		Lettering.write(on, key, badge.position + Vector2(9, 21), TEXT_SIZE, BLACK, 0.0, _font)
	Lettering.write(on, text, frame.position + Vector2(text_x, 29), TEXT_SIZE, BLACK, 0.0, _font)
