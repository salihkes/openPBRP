# HTTP requests and the game socket, both to the chosen server of the site the page came from.
extends Node

signal socket_opened
signal socket_closed(code: int, reason: String)

const SOCKET_BUFFER := 1 << 20
const SERVER_ARGUMENT := "--server="
const UNREACHABLE := {"code": 0, "data": {}, "retry_after": 0}
const RETRY_HEADER := "retry-after:"
const DOWNLOAD_CHUNK := 4 << 20
const PAGE_DOWNLOADS := "pageDownloads"

# Every server the site offers, as GET /api/servers lists them.
var servers := []
# What starts the addresses of the chosen server; empty for the site's main one.
var path := ""

var _origin := ""
var _cookies := {}
var _socket: WebSocketPeer
var _socket_open := false
var _handlers := {}
# What fetches whole files for the game in a browser; null elsewhere.
var _page: JavaScriptObject


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.has_feature("web"):
		_page = JavaScriptBridge.get_interface(PAGE_DOWNLOADS)


func _process(_delta: float) -> void:
	if _socket == null:
		return
	_socket.poll()
	match _socket.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			_mark_open()
			_read_packets()
		WebSocketPeer.STATE_CLOSED:
			_finish_socket()


func origin() -> String:
	if _origin != "":
		return _origin
	if OS.has_feature("web"):
		_origin = str(JavaScriptBridge.get_interface("window").location.origin)
		return _origin
	_origin = Identity.value("dev_server")
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(SERVER_ARGUMENT):
			_origin = argument.trim_prefix(SERVER_ARGUMENT)
	return _origin


func _address(target: String) -> String:
	return origin() + path + target


# Posts body as JSON when given, otherwise gets. Returns {code, data, retry_after}; code 0 means
# unreachable, and retry_after is the seconds the server asked us to wait, or 0.
func api(target: String, body: Variant = null) -> Dictionary:
	var method := HTTPClient.METHOD_GET if body == null else HTTPClient.METHOD_POST
	var text := "" if body == null else JSON.stringify(body)
	var http := _new_request()
	if http.request(_address(target), _headers(body != null), method, text) != OK:
		http.queue_free()
		return UNREACHABLE
	var result: Array = await http.request_completed
	http.queue_free()
	if result[0] != HTTPRequest.RESULT_SUCCESS:
		return UNREACHABLE
	_keep_cookies(result[2])
	var data: Variant = JSON.parse_string((result[3] as PackedByteArray).get_string_from_utf8())
	return {
		"code": result[1],
		"data": data if data is Dictionary else {},
		"retry_after": _retry_after(result[2]),
	}


# Returns the file's bytes, or nothing if it could not be fetched. progress gets the count so far.
func download(target: String, progress := Callable()) -> PackedByteArray:
	if _page != null:
		return await _download_by_page(target, progress)
	return await _download_by_request(target, progress)


func _download_by_page(target: String, progress: Callable) -> PackedByteArray:
	var file: JavaScriptObject = _page.begin(_address(target))
	while not file.settled:
		await get_tree().process_frame
		if progress.is_valid():
			progress.call(int(file.received))
	var bytes: JavaScriptObject = file.bytes
	if bytes == null:
		return PackedByteArray()
	return JavaScriptBridge.js_buffer_to_packed_byte_array(bytes)


func _download_by_request(target: String, progress: Callable) -> PackedByteArray:
	var http := _new_request()
	if http.request(_address(target), _headers(false)) != OK:
		http.queue_free()
		return PackedByteArray()
	var outcome := []
	var keep := func(result, code, _headers, body): outcome.append([result, code, body])
	http.request_completed.connect(keep)
	while outcome.is_empty():
		await get_tree().process_frame
		if progress.is_valid():
			progress.call(http.get_downloaded_bytes())
	http.queue_free()
	var ok: bool = outcome[0][0] == HTTPRequest.RESULT_SUCCESS and outcome[0][1] == 200
	return outcome[0][2] if ok else PackedByteArray()


# Browsers and proxies already unpack compressed replies; unpacking them again would fail. A
# request takes one chunk a frame, so the chunk is large enough not to hold a ready file back.
func _new_request() -> HTTPRequest:
	var http := HTTPRequest.new()
	http.accept_gzip = false
	http.download_chunk_size = DOWNLOAD_CHUNK
	add_child(http)
	return http


func on(type: String, handler: Callable) -> void:
	_handlers[type] = handler


# The message names that have a handler.
func handled() -> Array:
	return _handlers.keys()


func open_socket(target: String) -> void:
	close_socket()
	_socket = WebSocketPeer.new()
	_socket.inbound_buffer_size = SOCKET_BUFFER
	_socket.handshake_headers = _identity_headers()
	if _socket.connect_to_url("ws" + _address(target).trim_prefix("http")) != OK:
		_socket = null
		socket_closed.emit(0, "")


func close_socket() -> void:
	if _socket != null:
		_socket.close()


func send(type: String, fields: Dictionary = {}) -> void:
	if not _socket_open:
		return
	var frame := fields.duplicate()
	frame["t"] = type
	_socket.send_text(JSON.stringify(frame))


func _mark_open() -> void:
	if _socket_open:
		return
	_socket_open = true
	socket_opened.emit()


func _read_packets() -> void:
	while _socket.get_available_packet_count() > 0:
		var frame: Variant = JSON.parse_string(_socket.get_packet().get_string_from_utf8())
		if frame is Dictionary and _handlers.has(frame.get("t")):
			_handlers[frame["t"]].call(frame)


func _finish_socket() -> void:
	var code := _socket.get_close_code()
	var reason := _socket.get_close_reason()
	_socket = null
	_socket_open = false
	socket_closed.emit(code, reason)


func _headers(has_body: bool) -> PackedStringArray:
	var headers := _identity_headers()
	if has_body:
		headers.append("Content-Type: application/json")
	return headers


# Browsers send the origin and keep the session cookie themselves, hidden from the game.
func _identity_headers() -> PackedStringArray:
	if OS.has_feature("web"):
		return PackedStringArray()
	var headers := PackedStringArray(["Origin: " + origin()])
	if _cookies.is_empty():
		return headers
	var pairs := PackedStringArray()
	for name in _cookies:
		pairs.append("%s=%s" % [name, _cookies[name]])
	headers.append("Cookie: " + "; ".join(pairs))
	return headers


func _retry_after(headers: PackedStringArray) -> int:
	for header in headers:
		if header.to_lower().begins_with(RETRY_HEADER):
			return maxi(0, int(header.substr(RETRY_HEADER.length()).strip_edges()))
	return 0


func _keep_cookies(headers: PackedStringArray) -> void:
	for header in headers:
		if not header.to_lower().begins_with("set-cookie:"):
			continue
		var pair := header.substr(11).get_slice(";", 0).strip_edges()
		var name := pair.get_slice("=", 0)
		var content := pair.substr(name.length() + 1)
		if content == "":
			_cookies.erase(name)
		else:
			_cookies[name] = content
