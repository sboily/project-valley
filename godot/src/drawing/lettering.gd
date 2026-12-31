class_name Lettering
## Text drawn by hand on the screens of the cars and over the picture.

const FONT := preload("res://fonts/Overpass.ttf")


static func width(text: String, font_size: int, font: Font = FONT) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


## The text, or its beginning if it is wider than this (px).
static func shortened(text: String, font_size: int, widest: float, font: Font = FONT) -> String:
	if width(text, font_size, font) <= widest:
		return text
	var kept := text
	while kept != "" and width(kept + "…", font_size, font) > widest:
		kept = kept.left(-1)
	return kept.strip_edges() + "…"


## The size at which the text is no wider than this (px), without going below the smallest one: beyond that, see folded().
static func fitting(text: String, font_size: int, smallest: int, widest: float, font: Font = FONT) -> int:
	return clampi(floori(font_size * widest / maxf(width(text, font_size, font), 1.0)), smallest, font_size)


## The text in as many lines as it takes to be no wider than this (px). A word alone may be wider.
static func folded(text: String, font_size: int, widest: float, font: Font = FONT) -> PackedStringArray:
	var lines := PackedStringArray()
	for part in text.split("\n"):
		var line := ""
		for word in part.split(" "):
			var longer := word if line == "" else line + " " + word
			if line != "" and width(longer, font_size, font) > widest:
				lines.append(line)
				longer = word
			line = longer
		lines.append(line)
	return lines


## At the height of its baseline. alignment: 0 starts at this place, 0.5 centred on it, 1 ends there.
static func write(on: CanvasItem, text: String, place: Vector2, font_size: int, color: Color, alignment := 0.0, font: Font = FONT) -> void:
	var start := place - Vector2(width(text, font_size, font) * alignment, 0.0) if alignment != 0.0 else place
	on.draw_string(font, start, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


## The same, but the place is the middle of the letters: for figures on a dial or a screen.
static func write_centered(on: CanvasItem, text: String, place: Vector2, font_size: int, color: Color, alignment := 0.5) -> void:
	write(on, text, place + Vector2(0.0, font_size * 0.36), font_size, color, alignment)


## White or coloured letters with a dark edge, readable over any picture.
static func write_outlined(on: CanvasItem, text: String, place: Vector2, font_size: int, color: Color, edge: Color, thickness := 7,
		alignment := 0.0, font: Font = FONT) -> void:
	var start := place - Vector2(width(text, font_size, font) * alignment, 0.0) if alignment != 0.0 else place
	on.draw_string_outline(font, start, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, thickness, edge)
	on.draw_string(font, start, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
