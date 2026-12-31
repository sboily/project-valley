class_name FirstStart
extends Control
## What comes before the very first drive: where to go, then the car, the season and the time while the scenery is downloaded. There is no
## landscape behind these pages yet, nor a menu.

signal over  ## time to drive

var page: MenuPage


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	if Settings.value("first_drive") or Packs.busy():
		prepare()  # closed while the scenery was coming
	else:
		choose()


## Where to go.
func choose() -> void:
	var journeys := JourneyPage.new()
	journeys.chosen.connect(_take)
	journeys.by_stretch.connect(_choose_stretches)
	_show(journeys)


## Only what this journey needs is downloaded; what had already been received of another one is kept.
func _take(journey: Dictionary) -> void:
	Packs.cancel(Packs.queued())
	Packs.fetch(Journeys.packs_of(journey))
	prepare()


func _choose_stretches() -> void:
	var scenery := SceneryPage.new(true)
	scenery.left.connect(prepare)
	scenery.back.connect(choose)
	scenery.restart.connect(_start_again)
	_show(scenery)


## The car, the season and the time.
func prepare() -> void:
	Settings.note("first_drive", true)
	var preparation := PreparePage.new()
	preparation.ready_to_go.connect(func() -> void:
		Settings.note("first_drive", false)
		over.emit())
	preparation.other_journey.connect(choose)
	preparation.restart.connect(_start_again)
	_show(preparation)


func _show(next: MenuPage) -> void:
	if page:
		page.queue_free()
		remove_child(page)
	page = next
	add_child(page)
	page.first.grab_focus.call_deferred()


func _start_again() -> void:
	OS.set_restart_on_exit(true)
	get_tree().quit()


## Esc or the B button: back to the choice of the journey.
func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel") and not page is JourneyPage:
		get_viewport().set_input_as_handled()
		choose()
