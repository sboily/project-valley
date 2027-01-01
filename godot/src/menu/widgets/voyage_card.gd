class_name VoyageCard
extends Button
## On the home screen and during a pause: how far the journey to the chalet has got. Opens its page.


func _init(world: World) -> void:
	name = "voyage"
	var journey := world.voyage.journey
	if journey == null:
		Look.summary(self, MenuIcons.ROAD, tr("The journey"), tr("Leave for the chalet"))
		return
	var count := journey.count()
	var next: String = Stages.LIST[journey.next].name
	Look.summary(self, MenuIcons.ROAD, tr("The journey, stage %d of %d") % [count.x, count.y], tr("%s in %s km") % [next, L10n.number(journey.left_to_next(), 0)])
	var row: Control = get_child(get_child_count() - 1)
	var strip := StageStrip.new(journey)
	strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	strip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(strip)
