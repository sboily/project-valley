class_name Menu
extends CanvasLayer
## Home screen, pause, map and settings: opens and closes the pages, and pauses the game meanwhile. Everything works with
## the mouse, the keyboard or a gamepad. Each page has its own file in pages/.

static var leaves_at_once := false  ## the first start has just ended: no home screen, the journey begins (boot.gd)

var is_open := false
var at_home := false  ## first screen (true) or pause during a drive (false)
var page_name := ""  ## empty while driving
var page: MenuPage  ## the page shown, if any
var map: RoadMap  ## kept once built: it holds many pictures
var loading: LoadingScreen
var departure: DepartureFilm
var _tab := "Controls"  ## of the settings
var _logbook_tab := LogbookPage.TRIPS
var _trip: Trip  ## the one of the logbook that is shown, if any
var _pages := Control.new()  ## parent of the pages
var _language := TranslationServer.get_locale()
var _before_standings := "pause"  ## the page to return to when leaving the standings

@onready var world: World = get_parent()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	loading = LoadingScreen.new(world)
	loading.over.connect(_resume)
	add_child(loading)
	_pages.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pages.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pages.theme = Look.theme()
	add_child(_pages)
	world.race.completed.connect(open.bind("results"))
	world.branches.joined.connect(_forget_map)
	Input.joy_connection_changed.connect(_on_gamepad_changed)
	Settings.devices.steering_wheel.connection.connect(func(yes: bool) -> void: _on_gamepad_changed(SteeringWheel.DEVICE, yes))
	Settings.change.connect(_refresh, CONNECT_DEFERRED)
	if world.home:
		get_tree().auto_accept_quit = false  # closing the window also goes through quit()
		_show_home.call_deferred()
	else:
		loading.hide()


func _show_home() -> void:
	at_home = true
	open("" if leaves_at_once else "pause")
	loading.cover(true)
	if leaves_at_once:
		leaves_at_once = false
		loading.trial = PictureTrial.new(world)
		leave_for_the_chalet()


## Pauses when the gamepad being used is unplugged.
func _on_gamepad_changed(_device: int, plugged_in: bool) -> void:
	var devices := Settings.devices
	if not plugged_in and (devices.gamepad_active or devices.two_players) and not is_open and world.home:
		open("pause")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and world:
		quit()


# ---------------------------------------------------------------------- opening, closing, jumps

func open(which: String) -> void:
	world.camera.drone.land()
	if not is_open:
		is_open = true
		loading.text_shown = false
		get_tree().paused = true
		for j in world.players:
			j.hud.visible = false
		Settings.pointer.grab(false)
	world.camera.home = at_home
	world.logbook.save_under_way()
	if world.voyage.driving():
		world.voyage.save()
	show_page(which)


## The journey to the chalet begins, from the first place whose scenery is there. Its film is seen from the home screen's camera.
func leave_for_the_chalet() -> void:
	at_home = true
	world.camera.home = true
	world.voyage.forget()
	depart(world.placement.departure_km())
	world.voyage.begin()


## Where it stopped.
func resume_voyage() -> void:
	close()
	if world.voyage.is_here():
		world.voyage.resume()
	else:
		skip(world.voyage.resume)


## A departure begins with a film. Continue, the map and races go straight to driving.
func depart(km: float) -> void:
	show_page("")
	loading.text_shown = true
	if not Settings.last_position.is_empty() or absf(world.players[0].km() - km) > 0.004:
		world.placement.go_to(km)
		loading.cover(true)
	departure = DepartureFilm.new(self)
	_pages.add_child(departure)


func close() -> void:
	if departure:
		departure.stop()
		departure = null
	if at_home:
		world.camera.reposition()
	at_home = false
	is_open = false
	loading.text_shown = true
	show_page("")
	world.camera.home = false
	for j in world.players:
		j.hud.visible = true
	_resume()


func _resume() -> void:
	if not is_open and not loading.active:
		get_tree().paused = false


## Moves the car, then hides the screen until the new scenery is there.
func skip(movement: Callable) -> void:
	movement.call()
	loading.cover()


## Starts a race; the scenery loads first.
func start_race(key: String, again := false) -> void:
	close()
	skip(world.race.start.bind(key, again))


## The race is over, or given up: driving goes on from where you are.
func quit_race() -> void:
	world.race.put_away()
	close()


## Starts or leaves split screen, and goes back to driving.
func play_together(yes: bool) -> void:
	close()
	world.play_together(yes)


## Looks for the settings of the picture that suit this computer, from the usual ones, then shows them.
func adjust_picture() -> void:
	for key: String in PictureTrial.STEPS[-1]:
		Settings.adjust(key, Settings.VALUES[key])
	loading.trial = PictureTrial.new(world)
	show_page("")
	loading.text_shown = true
	loading.over.connect(func() -> void:
		loading.text_shown = false
		show_settings("Display"), CONNECT_ONE_SHOT)
	loading.cover()


func launch_drone() -> void:
	close()
	if not loading.active:
		world.camera.drone.launch()


func launch_microlight() -> void:
	close()
	if not loading.active:
		world.microlight.take_off()


func _remember_position() -> void:
	var r := world.network.nearest(world.microlight.parked_at(), 60.0, true, world.microlight.parked_facing())
	Settings.note_time(world.day_cycle.hour)
	if not r.is_empty():
		Settings.save_position([r.position, r.heading, r.half_width, world.place_name_at(r.position)])


## By the menu, the window or the keyboard. The sounds stop first: the mixer lets go of them a little later.
## again: the game then starts anew by itself.
func quit(again := false) -> void:
	if not at_home:
		_remember_position()
	world.logbook.close()
	if world.voyage.driving():
		world.voyage.save()
	get_tree().paused = true
	var root := get_tree().root
	for player: Node in root.find_children("*", "AudioStreamPlayer", true, false) + root.find_children("*", "AudioStreamPlayer3D", true, false):
		player.stop()
	await get_tree().create_timer(0.1).timeout
	OS.set_restart_on_exit(again)
	get_tree().quit()


# ------------------------------------------------------------------- keys and buttons

func _input(e: InputEvent) -> void:
	if departure:
		if e.is_action_pressed("ui_accept") or e.is_action_pressed("ui_cancel") or e.is_action_pressed("pause"):
			get_viewport().set_input_as_handled()
			close()
		return
	if BindingButton.listening or PlateEditor.typing or e.is_echo() or world.camera.drone.flying \
			or not is_open and (loading.active or world.towing.busy()):
		return
	if is_open:
		var closes_map := page_name == "map" and e.is_action_pressed("map")
		if e.is_action_pressed("ui_cancel") or (e.is_action_pressed("pause") and not e.is_action_pressed("ui_accept")) or closes_map:
			get_viewport().set_input_as_handled()
			come_back()
	elif e.is_action_pressed("pause"):
		_remember_position()
		open("pause")
		get_viewport().set_input_as_handled()
	elif e.is_action_pressed("map") and not world.race.active():
		open("map")
		get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ pages

func show_page(which: String) -> void:
	if which == "standings" and page_name != which:
		_before_standings = page_name
	page_name = which
	Settings.pointer.useful = which != ""
	if page:
		page.hide()
		if page != map:
			page.queue_free()
	page = null
	if which == "":
		return
	page = _build_page(which)
	if page == map:
		map.show()
		map.open()
	else:
		_pages.add_child(page)
		page.first.grab_focus.call_deferred()


func show_settings(tab: String) -> void:
	_tab = tab
	show_page("settings")


## A tab of the logbook, or one of its trips.
func show_logbook(tab: String, trip: Trip = null) -> void:
	_logbook_tab = tab
	_trip = trip
	show_page("logbook")


func _build_page(which: String) -> MenuPage:
	match which:
		"pause":
			return MainPage.new(self)
		"settings":
			return SettingsPage.new(self, _tab)
		"two_players":
			return TwoPlayersPage.new(self)
		"race":
			return RacePage.new(self)
		"results":
			return ResultsPage.new(self)
		"standings":
			return StandingsPage.new(self)
		"voyage":
			return VoyagePage.new(self)
		"notebook":
			return NotebookPage.new(self)
		"logbook":
			return LogbookPage.new(self, _logbook_tab, _trip)
		"scenery":
			var scenery := SceneryPage.new(false)
			scenery.left.connect(come_back)
			scenery.restart.connect(quit.bind(true))
			return scenery
	if map == null:
		map = RoadMap.new(self)
		_pages.add_child(map)
	return map


## A side road has just been added: the map will be drawn again with it.
func _forget_map(_stretch: Stretch) -> void:
	if map and page != map:
		map.queue_free()
		map = null


## Esc, the B button or "Back": to the page before, or to the road.
func come_back() -> void:
	if page_name == "pause":
		if not at_home:
			close()
	elif page_name == "results":
		quit_race()
	elif page_name == "standings":
		show_page(_before_standings)
	elif page_name == "notebook":
		if not (page as NotebookPage).put_back():
			show_page("voyage")
	elif page_name == "logbook" and _trip:
		show_logbook(LogbookPage.TRIPS)
	elif page_name == "race" and world.race.state == Race.OVER:
		show_page("results")
	else:
		show_page("pause")


## A setting changed.
func _refresh() -> void:
	if _language != TranslationServer.get_locale():
		_change_language()
	if page:
		page.refresh()


## The page and the map are rebuilt in the new language.
func _change_language() -> void:
	_language = TranslationServer.get_locale()
	if map and page != map:
		map.queue_free()
		map = null
	if is_open and page != map:
		show_page(page_name)
		var row := page.find_child("choice_language", true, false) as Control
		if row:
			row.grab_focus.call_deferred()
