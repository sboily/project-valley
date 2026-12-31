extends "res://tests/support/game_test.gd"
## What is written over the picture of a player fits in it, when two of them share the screen: the longest news of the races,
## the messages, the names, in every language and in both layouts.
## GAME_TEST=1 Godot --headless --audio-driver Dummy --path godot --script res://tests/half_screen_texts.gd

var overlay: Control


func run() -> void:
	open_world(98.0)
	await wait_for_scenery()
	world.play_together(true)
	await frames(3)
	overlay = world.players[1].hud.find_children("*", "RaceOverlay", true, false)[0]
	for layout in 2:
		settings.adjust("split", layout)
		await frames(3)
		for language: String in ["en", "fr"]:
			L10n.apply(language)
			var size: Vector2 = overlay.size
			print("    %s, %s: %.0f x %.0f" % [settings.SPLITS[layout], language, size.x, size.y])
			_check_the_news(size.x)
			await _check_the_messages(size)
			_check_the_plates(size)
			await _check_the_alerts(size.x)
	_check_the_folding()


## The longest things that a race can say, big and small.
func _check_the_news(widest: float) -> void:
	var big: Array[String] = [L10n.text("Checkpoint %d of %d") % [12, 15], L10n.text("You are out"), L10n.text("Time's up"), tr("Finished!"),
		tr("%s!") % L10n.ordinal(23)]
	var small: Array[String] = [L10n.text("%s of %d: checkpoint %d has closed") % [L10n.ordinal(22), 24, 5], L10n.text("%s, just in time") % L10n.ordinal(20),
		L10n.text("the next checkpoint was %s away") % L10n.distance(12400.0), tr("%s is still racing: %s km") % [L10n.player("Player 1"), "112.4"]]
	for text in big + small:
		var laid: Array = overlay.lay_out(text, 76 if text in big else 24)
		var width := 0.0
		for line: String in laid[1]:
			width = maxf(width, Lettering.width(line, laid[0], Look.bold()))
		if width > widest - 2.0 * overlay.MARGIN + 0.5 or laid[1].size() > 2 or laid[0] < 15:
			verify("%s: %.0f px in %d line(s), size %d" % [text, width, laid[1].size(), laid[0]], false)
	verify("%d pieces of news fit in %.0f px" % [big.size() + small.size(), widest], true)


## The messages at the bottom: beside the small map or above it, and never over the name of the road.
func _check_the_messages(size: Vector2) -> void:
	var caption: Node = world.players[1].camera.caption
	var label: Label = caption.get_child(0)
	var trip: Label = world.players[1].hud.get_node("Trip")
	var room: Vector2 = load("res://src/player/mini_map.gd").room_beside(size)
	for text: String in [tr("Closer to player %d, still behind %s") % [1, "Bouquetin"], tr("The road is closed: the scenery further on has not been downloaded."),
			tr("%d litres of %s, and off you go (breakdown service: €%s)") % [20, "SP95-E10", "120"]]:
		caption.announce(text)
		await frames(4)
		var here := label.get_global_rect()
		var covers := here.position.x < room.x - 0.5 and here.end.y > trip.get_global_rect().position.y
		var outside := here.position.x < 0.0 or here.end.x > size.x
		if covers or outside or label.get_line_count() > 2 or here.size.y > 60.0:
			verify("%s: %s, %d lines, the road at %s" % [text, here, label.get_line_count(), trip.get_global_rect()], false)
	caption.clear()
	verify("the messages fit and cover nothing", true)


## What the driver is asked to do.
func _check_the_plates(size: Vector2) -> void:
	var plate: GDScript = load("res://src/drawing/key_plate.gd")
	var room: Vector2 = load("res://src/player/mini_map.gd").room_beside(size)
	for text: String in [tr("Road closed in %s. Download what follows: %s") % ["1,900 m", "700 MB"],
			tr("Road closed in %s. The download has stopped: try again") % "900 m",
			tr("Out of fuel: call the breakdown lorry (%d litres)") % 20]:
		var frame: Rect2 = plate.place(size, tr("Down on the D-pad"), text)
		if frame.position.x < room.x - 0.5 or frame.end.x > room.y + 0.5:
			verify("%s: %s, between %s" % [text, frame, room], false)
	verify("the plates fit too", true)


func _check_the_alerts(widest: float) -> void:
	var alert: Control = world.players[1].hud.get_node("Alert")
	var message: Label = alert.get_node("Message")
	for text: String in [tr("You are too far from player %d\nBack to them in %d s") % [2, 10],
			tr("Player %d is too far away\nThey come back to you in %d s") % [2, 10],
			tr("You are off the road\nBack on it in %d s") % 3, tr("You have left the race\n%s: rejoin it") % tr("Down on the D-pad"),
			tr("Turn around!\nThe finish is the other way")]:
		message.text = text
		await frames(1)
		if alert.get_combined_minimum_size().x > widest - 24.0:
			verify("%s: %.0f px" % [text.get_slice("\n", 0), alert.get_combined_minimum_size().x], false)
	message.text = ""
	verify("the alerts fit in %.0f px" % widest, true)


func _check_the_folding() -> void:
	var text := "one two three four"
	var wide: float = Lettering.width("one two", 20) + 1.0
	verify("a text is folded between its words", Lettering.folded(text, 20, wide) == PackedStringArray(["one two", "three", "four"]))
	verify("one that fits is not", Lettering.folded(text, 20, 1000.0) == PackedStringArray([text]))
	verify("a line break is kept", Lettering.folded("one\ntwo", 20, 1000.0).size() == 2)
	verify("a long one is made smaller, but not too small",
		Lettering.fitting(text, 40, 10, wide) in range(10, 40) and Lettering.fitting(text, 40, 30, 20.0) == 30 and Lettering.fitting(text, 20, 10, 1000.0) == 20)
