extends RefCounted
## A small web server for the test of the downloads: files kept in memory, resumed downloads, a redirection, and
## connections that drop when asked to. Only this computer can reach it.

const GRACE := 200  ## between the last bytes and the end of a connection that drops, so that they arrive (ms)
const MOVED := "/moved/"  ## what is asked under this path is redirected to the same file at the root

var port := 0
var files := {}  ## path -> content
var asked: Array[String] = []  ## requests received: "path first_byte"
var cut_after := {}  ## path -> bytes sent before hanging up, once
var _server := TCPServer.new()
var _clients: Array[StreamPeerTCP] = []
var _to_drop := {}  ## client -> when to hang up (ms)


func start(on_port: int) -> bool:
	port = on_port
	return _server.listen(port, "127.0.0.1") == OK


func stop() -> void:
	_server.stop()


func address(path: String) -> String:
	return "http://127.0.0.1:%d%s" % [port, path]


## To be called at every frame.
func serve() -> void:
	while _server.is_connection_available():
		_clients.append(_server.take_connection())
	for client: StreamPeerTCP in _clients.duplicate():
		client.poll()
		if client.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			_clients.erase(client)
		elif client.get_available_bytes() > 0:
			_answer(client, client.get_utf8_string(client.get_available_bytes()))
		if Time.get_ticks_msec() > _to_drop.get(client, INF):
			client.disconnect_from_host()
			_to_drop.erase(client)


func _answer(client: StreamPeerTCP, request: String) -> void:
	var path := request.get_slice(" ", 1)
	var from := _first_byte(request)
	asked.append("%s %d" % [path, from])
	if path.begins_with(MOVED):
		_send_head(client, "302 Found", 0, "Location: %s\r\n" % address("/" + path.trim_prefix(MOVED)))
	elif not files.has(path.get_slice("?", 0)):
		_send_head(client, "404 Not Found", 0)
	else:
		_send_file(client, path.get_slice("?", 0), from)


## Where the download is asked to resume.
func _first_byte(request: String) -> int:
	for line in request.split("\r\n"):
		if line.to_lower().begins_with("range: bytes="):
			return line.substr(13).to_int()
	return 0


func _send_head(client: StreamPeerTCP, status: String, length: int, more := "") -> void:
	client.put_data(("HTTP/1.1 %s\r\n%sContent-Length: %d\r\n\r\n" % [status, more, length]).to_utf8_buffer())


func _send_file(client: StreamPeerTCP, path: String, from: int) -> void:
	var body: PackedByteArray = files[path].slice(from)
	_send_head(client, "206 Partial Content" if from else "200 OK", body.size())
	if not cut_after.has(path):
		client.put_data(body)
		return
	client.put_data(body.slice(0, cut_after[path]))
	cut_after.erase(path)
	_to_drop[client] = Time.get_ticks_msec() + GRACE
