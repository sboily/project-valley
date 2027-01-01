class_name Polaroid
extends Control
## An instant picture: a white card with the photo, the name of the place, and when it was taken.

const LARGE := 620.0  ## width of the card on the road (px)
const PAPER := Color("f7f5ee")
const INK := Color("24313f")
const FAINT := Color("6d7883")
const EMPTY := Color("c9d1d8")  ## when the file of the picture is gone
const EDGE := 0.035  ## of the paper around the picture, share of the width of the card
const FOOT := 0.15  ## under it
const SMALL := 215.0  ## below this width, only the name is legible (px)

var photo := {}  ## of voyage_log.gd
var tilt := -0.035  ## (rad)
var _picture: Texture2D
var _paper := StyleBoxFlat.new()


func _init(of: Dictionary, picture: Texture2D, width: float) -> void:
	photo = of
	_picture = picture
	_paper.bg_color = PAPER
	_paper.set_corner_radius_all(2)
	_paper.shadow_color = Color(0, 0, 0, 0.28)
	_paper.shadow_size = roundi(width * 0.02) + 2
	_paper.shadow_offset = Vector2(0, width * 0.006)
	mouse_filter = MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(width, height_of(width))
	size = custom_minimum_size
	pivot_offset = size / 2.0


static func height_of(width: float) -> float:
	return width * (EDGE + (1.0 - 2.0 * EDGE) / PhotoAlbum.ASPECT + FOOT)


## On the road: comes up from below. risen, opacity: 0 to 1.
func place(screen: Vector2, risen: float, opacity: float) -> void:
	scale = Vector2.ONE * minf(1.0, (screen.y - 70.0) / size.y)
	position = Vector2((screen.x - size.x) / 2.0, lerpf(screen.y + size.y * 0.3, (screen.y - size.y) / 2.0, risen))
	rotation = tilt * (1.0 + 2.0 * (1.0 - risen))
	modulate.a = opacity


func _draw() -> void:
	var w := size.x
	draw_style_box(_paper, Rect2(Vector2.ZERO, size))
	var inside := Rect2(Vector2.ONE * w * EDGE, Vector2(w * (1.0 - 2.0 * EDGE), w * (1.0 - 2.0 * EDGE) / PhotoAlbum.ASPECT))
	if _picture:
		draw_texture_rect(_picture, inside, false)
	else:
		draw_rect(inside, EMPTY)
		Pictograms.camera(self, inside.get_center(), inside.size.y * 0.3, PAPER)
	if w < SMALL:
		Lettering.write(self, photo.place, Vector2(w * EDGE, inside.end.y + w * 0.1), roundi(w * 0.08), INK, 0.0, Look.bold(700))
		return
	var title := maxi(roundi(w * 0.052), 16)
	var line := inside.end.y + w * FOOT * 0.5
	Lettering.write(self, photo.place, Vector2(w * EDGE, line), title, INK, 0.0, Look.bold(700))
	var car := tr(Garage.MODELS[Garage.index_of(photo.car)].name) if Garage.has(photo.car) else ""
	var parts: Array[String] = [L10n.clock(photo.hour), L10n.distance(photo.distance), car]
	Lettering.write(self, "  ·  ".join(parts), Vector2(w * EDGE, line + maxf(w * 0.047, 15.0)), maxi(roundi(w * 0.03), 12), FAINT, 0.0, Look.bold(500))
