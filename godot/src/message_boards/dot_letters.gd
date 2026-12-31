class_name DotLetters
## The letters of the electronic boards along the roads, made of 5 x 7 lamps.

const WIDTH := 5  ## of a letter, in lamps
const HEIGHT := 7
## Each letter from top to bottom: two hexadecimal digits for one row of lamps.
const LETTERS: Dictionary[String, String] = {
	"A": "0e11111f111111", "B": "1e11111e11111e", "C": "0e11101010110e", "D": "1e11111111111e", "E": "1f10101e10101f",
	"F": "1f10101e101010", "G": "0e11101711110f", "H": "1111111f111111", "I": "0e04040404040e", "J": "0702020202120c",
	"K": "11121418141211", "L": "1010101010101f", "M": "111b1515111111", "N": "11191515131111", "O": "0e11111111110e",
	"P": "1e11111e101010", "Q": "0e11111115120d", "R": "1e11111e141211", "S": "0f10100e01011e", "T": "1f040404040404",
	"U": "1111111111110e", "V": "11111111110a04", "W": "11111115151b11", "X": "11110a040a1111", "Y": "11110a04040404",
	"Z": "1f01020408101f", "0": "0e11131519110e", "1": "040c040404040e", "2": "0e11010204081f", "3": "1f02040201110e",
	"4": "02060a121f0202", "5": "1f101e0101110e", "6": "0608101e11110e", "7": "1f010204080808", "8": "0e11110e11110e",
	"9": "0e11110f01020c", "-": "0000001f000000", ":": "00040400040400", "'": "04040800000000", ".": "00000000000c0c",
	"!": "04040404040004",
}


## Which lamps of a board are lit: white pixels. The lines are centred, and spread over its height.
static func write(lines: PackedStringArray, lamps: Vector2i) -> Image:
	var picture := Image.create_empty(lamps.x, lamps.y, false, Image.FORMAT_L8)
	var gap := (lamps.y - lines.size() * HEIGHT) / float(lines.size() + 1)
	for n in lines.size():
		var corner := Vector2i((lamps.x - width_of(lines[n])) / 2, roundi(gap + n * (HEIGHT + gap)))
		for k in lines[n].length():
			_put(picture, lines[n][k], corner + Vector2i(k * (WIDTH + 1), 0))
	return picture


## In lamps.
static func width_of(line: String) -> int:
	return line.length() * (WIDTH + 1) - 1


static func _put(picture: Image, letter: String, corner: Vector2i) -> void:
	var rows: String = LETTERS.get(letter, "")
	for y in rows.length() / 2:
		var row := rows.substr(y * 2, 2).hex_to_int()
		for x in WIDTH:
			var lamp := corner + Vector2i(x, y)
			if row & (1 << (WIDTH - 1 - x)) and Rect2i(Vector2i.ZERO, picture.get_size()).has_point(lamp):
				picture.set_pixelv(lamp, Color.WHITE)
