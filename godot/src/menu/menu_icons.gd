class_name MenuIcons
extends RefCounted
## Line icons on a 24-unit grid. Rasterise each drawing once at double size, then let the buttons tint it.

const MAP := "M2 5l7-3 6 3 7-3v17l-7 3-6-3-7 3z M9 2v17 M15 5v17"
const FLAG := "M4 22V3 M4 4c6-5 10 4 17-1v11c-7 5-11-4-17 1 M4 9.5c6-5 10 4 17-1 M10 3v11 M15.5 4.5v11"
const TROPHY := "M6 3h12v5a6 6 0 0 1-12 0z M6 5H2v1q0 5 5 5 M18 5h4v1q0 5-5 5 M12 14v4q0 3-5 3h10q-5 0-5-3"
const PEOPLE := "M2 21v-2a6 5 0 0 1 13 0v2 M12.5 7a4 4 0 1 1-8 0 4 4 0 1 1 8 0 M16 3.5a3.7 3.7 0 0 1 0 7.2 M17.5 14q4.5 1 4.5 6v1"
const SLIDERS := "M3 5h3m5 0h10 M3 12h10m5 0h3 M3 19h4m5 0h9 M6 3h5v4H6z M13 10h5v4h-5z M7 17h5v4H7z"
const POWER := "M12 2v9 M6.5 5a9 9 0 1 0 11 0"
const CAR := "M3 18v-6l2-2 2-6h10l2 6 2 2v6H3z M5 10h14 M3 18v2h3v-2 M18 18v2h3v-2 M6 14h2 M16 14h2 M2 9h2 M20 9h2"
const SKY := "M5 15a5 5 0 1 1 9-5 M9 2v1 M1 10h1 M3 4l1 1 M15 4l-1 1 M10 21a3.5 3.5 0 0 1 0-7 5 5 0 0 1 9.7 1A3 3 0 0 1 19 21z"
const BOOK := "M12 6Q8 3 2 4v15q6-1 10 2 4-3 10-2V4q-6-1-10 2v15 M5 8l4 1 M5 12l4 1"
const SCREEN := "M3 9V3h6 M15 3h6v6 M21 15v6h-6 M9 21H3v-6"
const WINDOW := "M3 9h6V3 M15 3v6h6 M21 15h-6v6 M9 21v-6H3"
const BACK := "M21 12H3m7-7-7 7 7 7"
const START := "M7 21V3l13 6-13 6"
const CAMERA := "M2 7h5l2-3h6l2 3h5v13H2z M16 13a4 4 0 1 1-8 0 4 4 0 1 1 8 0"
const WING := "M12 3L1 12q6-2 11-2t11 2z M12 10v5 M9 15h6l1 4H8z M8 21h.2 M16 21h.2"
const RESET := "M3 4v6h6 M3 10a9 9 0 1 1 1 7"
const REPAIR := "M21 5l-4 4-3-3 4-4a6 6 0 0 0-8 8l-7 7a2.8 2.8 0 0 0 4 4l7-7a6 6 0 0 0 7-9Z"
const DOWNLOAD := "M3 16v5h18v-5 M12 2v14m-5-5 5 5 5-5"
const GAMEPAD := "M8 6h8q4 0 5 6l1 5q0 5-6-1H8q-6 6-6 1l1-5q1-6 5-6z M6 11h4m-2-2v4 M15 12h.2 M17 10h.2"
const WHEEL := "M22 12a10 10 0 1 1-20 0 10 10 0 1 1 20 0 M2 11Q12 8 22 11 M12 22q0-9-10-10 M12 22q0-9 10-10"
const ROAD := "M7 3L2 21 M17 3l5 18 M12 3v3 M12 10v3 M12 17v4"
const DISPLAY := "M2 4h20v13H2z M12 17v4 M7 21h10"
const SOUND := "M3 9h4l6-5v16l-6-5H3z M16 9a5 5 0 0 1 0 6 M19 6a9 9 0 0 1 0 12"
const ABOUT := "M22 12a10 10 0 1 1-20 0 10 10 0 1 1 20 0 M12 11v6 M12 7v.25"

static var _icons := {}


static func icon(path: String) -> Texture2D:
	if not _icons.has(path):
		var image := Image.new()
		var drawing := '<path d="%s" stroke="white" fill="none" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"/>' % path
		image.load_svg_from_string('<svg width="24" height="24" xmlns="http://www.w3.org/2000/svg">%s</svg>' % drawing, 2.0)
		var texture := ImageTexture.create_from_image(image)
		texture.set_size_override(Vector2i(22, 22))
		_icons[path] = texture
	return _icons[path]
