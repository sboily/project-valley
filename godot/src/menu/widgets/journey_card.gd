class_name JourneyCard
extends Button
## A journey of the first start: its picture, where it goes, and what it asks of the connection and of the disk.

const WIDTH := 344.0
const PICTURE := 194.0  ## its height (pixels)

var journey: Dictionary  ## an entry of Journeys.LIST
var _size := Look.label("", 17, Look.ACCENT, true)
var _disk := Look.label("", 14, Look.MUTED)


func _init(journey_: Dictionary) -> void:
	journey = journey_
	name = "journey_" + journey.key
	custom_minimum_size = Vector2(WIDTH, PICTURE + 196.0)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Look.style(self, 18, 3)
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 4)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 0)
	add_child(column)
	var picture := TextureRect.new()
	picture.texture = load("res://images/journeys/%s.jpg" % journey.key)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.custom_minimum_size.y = PICTURE
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(picture)
	var margins := MarginContainer.new()
	margins.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margins.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "right"]:
		margins.add_theme_constant_override("margin_" + side, 14)
	margins.add_theme_constant_override("margin_top", 10)
	margins.add_theme_constant_override("margin_bottom", 8)
	column.add_child(margins)
	_add_words(margins)


func _add_words(parent: Control) -> void:
	var words := VBoxContainer.new()
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_theme_constant_override("separation", 1)
	parent.add_child(words)
	words.add_child(Look.label(journey.title, 23, Look.TEXT, true))
	words.add_child(Look.label(journey.road, 15, Look.TEXT))
	var about := Look.label(journey.about, 15, Look.MUTED)
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	about.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	about.size_flags_vertical = Control.SIZE_EXPAND_FILL
	words.add_child(about)
	words.add_child(_size)
	words.add_child(_disk)


## Once the list of the packs is known. A journey that does not fit on the disk cannot be chosen.
func show_state() -> void:
	var keys := Journeys.packs_of(journey)
	var known := not Packs.list.is_empty()
	var fits := Packs.room_for(keys) <= Packs.free_space()
	disabled = not known or not fits
	modulate.a = 0.55 if known and not fits else 1.0
	_size.text = ""
	_disk.text = ""
	if not known:
		return
	if Packs.remaining(keys) == 0:
		_size.text = tr("Already there")
		return
	_size.text = tr("Download: %s") % PackRow.bytes(Packs.remaining(keys))
	if fits:
		_disk.text = tr("%s on the disk") % PackRow.bytes(Packs.size_unpacked(keys))
	else:
		_disk.text = tr("Not enough room: %s needed on the disk") % PackRow.bytes(Packs.room_for(keys))
	_disk.add_theme_color_override("font_color", Look.MUTED if fits else Look.ACCENT)
