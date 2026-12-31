class_name DirectionSigns
## Signs facing approaching drivers. Offsets are measured across each road at the support,
## including where the next exit is a separate mesh.

const LABELS := [
	"D 6", "D 1075", "SEYSSINS", "ÉCHIROLLES", "LE PONT-DE-CLAIX", "GAP   BRIANÇON",
	"ESPACE COMBOIRE", "COMBOIRE NORD", "COMBOIRE SUD", "CLAIX", "SORTIE  6", "SORTIE  7", "LE RONDEAU", "ROCADE SUD",
]
const BLUE := Color("144687")
const GREEN := Color("11644e")
const WHITE := Color("f5f3e7")
const SILVER := Color("949b9c")
const DARK := Color("4a5358")

var _b: StreetBlocks


func _init(blocks: StreetBlocks) -> void:
	_b = blocks


func draw(m: int) -> void:
	if m not in [3762, 4470, 5154, 5412, 6300, 6708, 6978, 7626, 7770]:
		return
	var road := _b.frame
	_b.frame *= Transform3D(Basis(Vector3.UP, -PI / 2), Vector3.ZERO)
	match m:
		3762:
			# The service lane opens on the right, so carry the beam from the median.
			_span(-5.3, 6.43, false)
			_panel(-1.72, 5.94, "D 1075", "ÉCHIROLLES", "LE PONT-DE-CLAIX", WHITE, 0)
			_panel(3.84, 4.86, "A 480", "SISTERON", "GAP   BRIANÇON", BLUE, 1)
		4470:
			_span(4.30, -4.42, false)
			_panel(-2.01, 4.54, "A 480", "SISTERON", "GAP   BRIANÇON", BLUE, -1)
			_panel(2.28, 3.76, "D 6", "SEYSSINS", "", WHITE, 0)
		5154, 6300:
			_span(-5.81, 6.35, true)
			_panel(-2.0, 6.28, "A 480", "SISTERON", "GAP   BRIANÇON", BLUE, 0)
			var branch := "COMBOIRE NORD" if m == 5154 else "COMBOIRE SUD"
			_panel(3.97, 5.1, "SORTIE  6", "ESPACE COMBOIRE", branch, WHITE, 1)
		5412, 6978:
			# On the grass between the diverging lanes. The route itself continues straight.
			var z := 8.86 if m == 5412 else 9.18
			for side in [-1, 1]:
				_b.post(z + side * 1.53, 1.36, 0, 0.145, 4.03, SILVER)
			_b.frame = _b.frame.translated_local(Vector3(0, -4.02, 0))
			var title := "ESPACE COMBOIRE" if m == 5412 else "LE PONT-DE-CLAIX"
			_panel(z, 5.56, "SORTIE  6" if m == 5412 else "SORTIE  7", title, "", WHITE, 1)
		6708:
			_span(-5.81, 6.51, true)
			_panel(-2.0, 6.25, "A 480", "SISTERON", "GAP   BRIANÇON", BLUE, 0)
			_panel(4.29, 5.78, "SORTIE  7", "LE PONT-DE-CLAIX", "ÉCHIROLLES", WHITE, 1)
		7626, 7770:
			_span(-5.81, 6.23, true)
			_panel(-1.96, 6.04, "A 480", "SISTERON", "CLAIX", BLUE, 0)
			_panel(3.72, 4.83, "N 85", "VIZILLE", "GAP   BRIANÇON", GREEN, 1)
	_b.frame = road


func _span(post: float, end: float, both: bool) -> void:
	for x: float in ([post, end] if both else [post]):
		_b.box(x, 0.13, 0, 0.62, 1.24, 0.77, Color("999487"), "stone")
		_b.box(x, 3.74, 0, 0.33, 6.70, 0.48, SILVER)
		_b.box(x, 0.81, 0, 0.50, 0.12, 0.65, DARK)
		_b.box(x, 3.84, 0.24, 0.19, 5.96, 0.018, DARK)
		_b.box(x, 6.75, 0, 0.52, 0.45, 0.55, SILVER)
	var span := absf(end - post) + 0.58
	var mid := (end + post) * 0.5
	_b.box(mid, 6.65, 0, span, 0.40, 0.36, SILVER)
	for y: float in [6.43, 6.87]:
		_b.box(mid, y, 0, span + 0.04, 0.075, 0.49, DARK)


func _panel(x: float, width: float, route: String, top: String, bottom: String, colour: Color, turn: int) -> void:
	var gantry := _b.frame
	_b.frame = gantry.translated_local(Vector3(x, 6.66, 0.41))
	var local := colour == WHITE
	var border := DARK if local else WHITE
	for side in [-1, 1]:
		_b.box(side * width * 0.33, 0.0, -0.15, 0.106, 2.05, 0.14, SILVER)
	_b.box(0, 0, 0, width, 2.22, 0.15, border)
	_b.box(0, 0, 0.075, width - 0.115, 2.105, 0.06, colour)
	_b.sign(top, 0, 0.59 if bottom else 0.32, 0.126, width - 0.43, 0.43, local)
	if bottom:
		_b.sign(bottom, 0, 0.045, 0.126, width - 0.47, 0.36, local)
	var district := route.begins_with("D")
	var exit := route.begins_with("SORTIE")
	var badge := 2.68 if exit else 1.93
	var enamel := WHITE if exit else (Color("f6c641") if district else Color("be3027"))
	_b.box(0, 1.445, 0, badge, 0.62, 0.12, WHITE)
	_b.box(0, 1.445, 0.06, badge - 0.075, 0.56, 0.06, enamel)
	_b.sign(route, 0, 1.445, 0.115, badge - 0.32, 0.336, district or exit)
	# Straight or diagonal arrow over the corresponding lane.
	_b.frame *= Transform3D(Basis(Vector3.BACK, -turn * PI * 0.25), Vector3(0, -0.59, 0.125))
	_b.box(0, -0.035, 0, 0.127, 0.625, 0.021, border)
	var stem := _b.frame
	for side in [-1, 1]:
		_b.frame = stem * Transform3D(Basis(Vector3.BACK, side * 0.77), Vector3(side * 0.13, 0.15, 0))
		_b.box(0, 0, 0.002, 0.122, 0.475, 0.022, border)
	_b.frame = gantry
