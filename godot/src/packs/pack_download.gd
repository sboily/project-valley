class_name PackDownload
extends RefCounted
## Brings one pack from the network to the disk, in a thread: download, check, decompression.
##
## An interrupted download goes on from where it stopped, even after quitting the game. Nothing is unpacked before the
## fingerprint of the whole file (SHA-256, from the manifest) has been checked, and the pack only takes its final name
## once complete and found to hold nothing but scenery.

enum {DOWNLOADING, CHECKING, UNPACKING, DONE, FAILED, CANCELLED}

const TRIALS := 6  ## times the connection may drop in a row
const PATIENCE := 20000  ## silence after which the connection counts as dropped (ms)
const TIME_TO_RELEASE := 5000  ## for an antivirus that reads a large file just written (ms), see safe_file.gd
const MAX_BLOCK := 64 << 20  ## a block of a pack is never larger than this (bytes)

var state := DOWNLOADING
var received := 0  ## bytes on the disk
var speed := 0.0  ## bytes per second, on average over the last few seconds
var unpacked := 0
var error := ""  ## why it failed, in the language of the game
var size := 0
var unpacked_size := 0
var _address := ""
var _sha256 := ""
var _target := ""
var _thread := Thread.new()
var _stop := false


## Only encrypted connections, except to this very computer (tests).
static func safe(address: String) -> bool:
	return address.begins_with("https://") or RegEx.create_from_string("^http://(127\\.0\\.0\\.1|localhost)(:\\d+)?/").search(address) != null


func start(address: String, target: String, bytes: int, bytes_unpacked: int, sha256: String) -> void:
	_address = address
	_target = target
	size = bytes
	unpacked_size = bytes_unpacked
	_sha256 = sha256
	_thread.start(_run)


func finished() -> bool:
	return state >= DONE


## Waits for the end of the thread; with now = true, interrupts it first.
func close(now := false) -> void:
	_stop = _stop or now
	if _thread.is_started():
		_thread.wait_to_finish()


func _run() -> void:
	var part := _target + ".part"
	for trial in 2:  # a damaged file is fetched again once
		error = ""
		state = DOWNLOADING
		if not _fetch(part):
			break
		state = CHECKING
		if _fingerprint(part) == _sha256:
			state = UNPACKING
			if _unpack(part):
				SafeFile.remove(part, TIME_TO_RELEASE)
				state = DONE
				return
			break
		if _stop:
			break
		SafeFile.remove(part)
		received = 0
		error = L10n.text("The file received is damaged.")
	state = CANCELLED if _stop else FAILED


# ------------------------------------------------------------------ download

func _fetch(part: String) -> bool:
	var failures := 0
	while not _stop:
		received = size_of(part)
		if received > size:
			SafeFile.remove(part)
			received = 0
		if received == size:
			return true
		var before := received
		error = _receive(part)
		if error == "" and received == size:
			return true
		if error.begins_with("!"):  # no use trying again
			error = error.trim_prefix("!")
			return false
		failures = 1 if received > before else failures + 1
		if failures >= TRIALS:
			return false
		for i in 5 * (1 << failures):  # 1 s, 2 s, 4 s…
			if _stop:
				return false
			OS.delay_msec(100)
	return false


## One connection, following the redirections. Returns why it ended early, or an empty string.
func _receive(part: String) -> String:
	var address := _address
	var client := HTTPClient.new()
	client.read_chunk_size = 1 << 20
	for hop in 6:
		if not safe(address):
			return "!" + L10n.text("The address of the scenery is not a secure one.")
		var x := RegEx.create_from_string("^(https?://[^/:]+)(?::(\\d+))?(/.*)?$").search(address)
		if x == null:
			return "!" + L10n.text("The address of the scenery is not a secure one.")
		client.close()
		if not _connect_to(client, x.get_string(1), int(x.get_string(2)) if x.get_string(2) else -1):
			return L10n.text("No connection to the server.")
		var headers := PackedStringArray(["User-Agent: project-valley", "Accept: */*", "Accept-Encoding: identity"])
		if received > 0:
			headers.append("Range: bytes=%d-" % received)
		if not _ask_for(client, x.get_string(3) if x.get_string(3) else "/", headers):
			return L10n.text("The connection was interrupted.")
		var code := client.get_response_code()
		if code in [301, 302, 303, 307, 308]:
			var next := ""
			for h in client.get_response_headers():
				if h.to_lower().begins_with("location:"):
					next = h.substr(9).strip_edges()
			address = next if "://" in next else x.get_string(1) + (":" + x.get_string(2) if x.get_string(2) else "") + next
			continue
		if code == 200 and received > 0:  # the server starts again from the beginning
			SafeFile.remove(part)
			received = 0
		elif code != 200 and code != 206:
			return ("" if code in [429, 500, 502, 503, 504] else "!") + L10n.text("The server refuses the file.")
		return _write(client, part)
	return "!" + L10n.text("Too many redirections.")


func _connect_to(client: HTTPClient, host: String, port: int) -> bool:
	return client.connect_to_host(host, port) == OK and _wait(client, [HTTPClient.STATUS_RESOLVING, HTTPClient.STATUS_CONNECTING]) \
		and client.get_status() == HTTPClient.STATUS_CONNECTED


func _ask_for(client: HTTPClient, path: String, headers: PackedStringArray) -> bool:
	return client.request(HTTPClient.METHOD_GET, path, headers) == OK and _wait(client, [HTTPClient.STATUS_REQUESTING]) and client.has_response()


func _write(client: HTTPClient, part: String) -> String:
	var f := FileAccess.open(part, FileAccess.READ_WRITE if FileAccess.file_exists(part) else FileAccess.WRITE)
	if f == null:
		return "!" + L10n.text("The file cannot be written.")
	f.seek_end()
	var last := Time.get_ticks_msec()
	var since := last
	var count := 0
	while client.get_status() == HTTPClient.STATUS_BODY and not _stop:
		client.poll()
		if client.get_status() != HTTPClient.STATUS_BODY:  # the connection has just dropped
			break
		var data := client.read_response_body_chunk()
		var now := Time.get_ticks_msec()
		if data.is_empty():
			if now - last > PATIENCE:
				return L10n.text("The connection was interrupted.")
			OS.delay_usec(800)
		else:
			last = now
			if received + data.size() > size:
				return "!" + L10n.text("The file received is damaged.")
			if not f.store_buffer(data):
				return "!" + L10n.text("The disk is full.")
			received += data.size()
			count += data.size()
		if now - since > 1000:
			var instant := count * 1000.0 / (now - since)
			speed = instant if speed == 0.0 else lerpf(speed, instant, 0.3)
			since = now
			count = 0
	return "" if received == size else L10n.text("The connection was interrupted.")


## Lets the connection work as long as it is in one of these states; false when it takes too long.
func _wait(client: HTTPClient, states: Array) -> bool:
	var end := Time.get_ticks_msec() + PATIENCE
	while client.get_status() in states:
		client.poll()
		if _stop or Time.get_ticks_msec() > end:
			return false
		OS.delay_msec(2)
	return true


static func size_of(path: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	return f.get_length() if f else 0


# -------------------------------------------------------- check, decompression

func _fingerprint(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	while f and f.get_position() < f.get_length() and not _stop:
		h.update(f.get_buffer(4 << 20))
	return h.finish().hex_encode()


## See "workshop packs" for the format.
func _unpack(part: String) -> bool:
	var f := FileAccess.open(part, FileAccess.READ)
	var temporary := _target + ".tmp"
	var out := FileAccess.open(temporary, FileAccess.WRITE)
	error = L10n.text("The file cannot be written.")
	if f == null or out == null:
		return false
	var ok := f.get_buffer(4).get_string_from_ascii() == "PVP1"
	while ok and f.get_position() < f.get_length() and not _stop:
		var raw := f.get_32()
		var small := f.get_32()
		var data := f.get_buffer(small).decompress(raw, FileAccess.COMPRESSION_ZSTD) if raw <= MAX_BLOCK and small <= MAX_BLOCK else PackedByteArray()
		if data.size() != raw or raw == 0:
			error = L10n.text("The file received is damaged.")
			ok = false
		elif not out.store_buffer(data):
			error = L10n.text("The disk is full.")
			ok = false
		unpacked += raw
	out.close()
	if ok and not _stop and not PackListing.only_scenery(temporary):
		error = L10n.text("The file received is damaged.")
		ok = false
	if not ok or _stop or unpacked != unpacked_size or not SafeFile.move(temporary, _target, TIME_TO_RELEASE):
		SafeFile.remove(temporary)
		return false
	error = ""
	return true
