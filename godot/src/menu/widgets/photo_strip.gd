class_name PhotoStrip
extends HBoxContainer
## The pictures of a journey side by side, small.

const GAP := 10


func _init(journey: VoyageLog, width: float) -> void:
	name = "photos"
	mouse_filter = MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", GAP)
	var each := minf((width - GAP * (PhotoStops.LIST.size() - 1)) / PhotoStops.LIST.size(), 190.0)
	for photo in journey.photos:
		var card := Polaroid.new(photo, PhotoAlbum.picture(photo.file, roundi(each * 2.0)), each)
		card.size_flags_vertical = SIZE_SHRINK_CENTER
		add_child(card)
