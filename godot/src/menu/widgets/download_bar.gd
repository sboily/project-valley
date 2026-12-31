class_name DownloadBar
extends VBoxContainer
## How far the downloads are, in words and with a gauge. Before the first drive, it says how long there is to wait until then.

var _first := Look.label("", 18, Look.TEXT, true)
var _rest := Look.label("", 15, Look.MUTED)
var _gauge := Look.gauge()
var _whole := 0  ## what there was to wait for when it was longest (bytes)


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 4)
	_first.name = "wait"
	_rest.name = "rest"
	for part: Control in [_first, _gauge, _rest]:
		add_child(part)


func _process(_delta: float) -> void:
	if is_visible_in_tree() and Packs.job:
		show_state()


func show_state() -> void:
	var awaited := Packs.remaining(Packs.awaited())
	_whole = maxi(_whole, awaited)
	_gauge.value = 100.0 * (1.0 - float(awaited) / maxf(_whole, 1.0))
	_first.text = _what_to_expect(awaited)
	_rest.text = situation() if Packs.busy() or Packs.error != "" else ""


func _what_to_expect(awaited: int) -> String:
	if Packs.playable():
		return tr("The road is ready.") if not Packs.busy() else tr("The road is ready; the rest of the journey joins it while you drive.")
	if Packs.to_restart():
		return tr("The new version of the scenery is ready: the game has to restart to use it.")
	if Packs.error != "":
		return tr("The download has stopped.")
	if not Packs.busy():
		return tr("No journey has been chosen.")
	if awaited == 0:
		return tr("Installing the scenery…")
	var speed := Packs.job.speed if Packs.job else 0.0
	if speed < 1000.0:
		return tr("The scenery is on its way.")
	return tr("You can set off in about %s.") % time_for(awaited / speed)


## What is still to be downloaded, at what pace; or why it has stopped.
static func situation() -> String:
	if Packs.error != "":
		return L10n.text("Download stopped. %s") % Packs.error
	var remaining := Packs.remaining(Packs.queued())
	var speed := Packs.job.speed if Packs.job else 0.0
	var pace := L10n.text(", at %s per second, about %s") % [PackRow.bytes(int(speed)), time_for(remaining / speed)] if speed > 1000.0 else ""
	return L10n.text("Still to download: %s") % PackRow.bytes(remaining) + pace


static func time_for(s: float) -> String:
	return L10n.text("%d min") % ceili(s / 60.0) if s > 90.0 else L10n.text("%d s") % ceili(s)
