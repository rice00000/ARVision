class_name StaffServer
extends Node
## A very small web server inside the headset: any phone, tablet or laptop on the same Wi-Fi opens the staff
## page from it. No computer, cloud or cable; if nobody connects, or they leave, play goes on.
##
##   GET  /             the page (page.html)
##   GET  /state        what is happening now, polled by the page
##   GET  /more         everything behind "More" (looks, children, results...)
##   GET  /results      what the logs hold, read again
##   GET  /graph?...    one results graph, a PNG
##   GET  /export?...   packs research data ([DataExport]), then says how far it is
##   GET  /file?id=     what was packed, a ZIP
##   POST /cast         request/stop sharing or read one frame from an approved session
##   POST /do           {"do": "pause", ...}: one action; answers like /state
##
## Everything but the page needs the code shown in the headset (the "X-Code" header), so nobody else on the
## network can read a child's name or steer their play.

const PORT := 8080
const PAGE := "res://modules/facilitator/page.html"
const LARGEST := 16384
const TIMEOUT_MS := 4000
## A download may wait this long for a phone that has walked out of the Wi-Fi's reach.
const DOWNLOAD_TIMEOUT_MS := 30000
## Read from a download's file at a time, and the most sent in one frame.
const PIECE := 1 << 18
const MOST := 12
## Wrong codes from one device before it has to wait this long.
const TRIES := 5
const LOCKED_MS := 60000

## Answers a request: (route, query or body as a Dictionary) -> Dictionary, PackedByteArray (a PNG),
## FileAccess (a file to download, deleted once it has gone out) or null.
var answer: Callable
## Made once and kept on the device: a bookmark with it in opens the page for good.
var code := ""
## The address a phone last connected to.
var reached_at := ""
var save_path := "user://staff_page.cfg"
## Ticks (ms) of the last request with the right code; 0 = never.
var last_seen := 0

var _server := TCPServer.new()
var _open: Array[Request] = []
var _wrong: Dictionary[String, Array] = {}   # device address -> [wrong codes, ticks of the last]


class Request:
	var peer: StreamPeerTCP
	## Ticks (ms) of the last byte in or out.
	var since := Time.get_ticks_msec()
	var bytes := PackedByteArray()
	var answering := false
	## The answer, as far as it has not gone out yet.
	var out := PackedByteArray()
	## What follows [member out]: a file being downloaded, or null.
	var file: FileAccess


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var saved := ConfigFile.new()
	saved.load(save_path)
	reached_at = saved.get_value("page", "reached_at", "")
	code = saved.get_value("page", "code", "")
	if code.is_empty():
		code = "%04d" % randi_range(0, 9999)
		_keep()


func _keep() -> void:
	var saved := ConfigFile.new()
	saved.set_value("page", "code", code)
	saved.set_value("page", "reached_at", reached_at)
	saved.save(save_path)


func start(port := PORT, on := "*") -> Error:
	var error := _server.listen(port, on)
	if error == OK:
		print("STAFF PAGE http://%s  code %s" % [address(), code])
	else:
		push_warning("Staff page: port %d: %s" % [port, error_string(error)])
	return error


func _exit_tree() -> void:
	_server.stop()


func connected() -> bool:
	return last_seen > 0 and Time.get_ticks_msec() - last_seen < 5000


## Where the page is: "192.168.1.20:8080", or "" with no network.
func address() -> String:
	var best := ""
	var rank := 9
	for network: Dictionary in IP.get_local_interfaces():
		for ip: String in network.addresses:
			if not ip.is_valid_ip_address() or ip.contains(":") or ip.begins_with("127.") or ip.begins_with("169.254."):
				continue
			var wifi := String(network.name).begins_with("wlan") or String(network.friendly).to_lower().contains("wi-fi")
			var here := 0 if wifi else (1 if ip.begins_with("192.168.") else (2 if ip.begins_with("10.") else 3))
			if here < rank:
				rank = here
				best = ip
	return "" if best.is_empty() else "%s:%d" % [best, _server.get_local_port() if _server.is_listening() else PORT]


func _process(_delta: float) -> void:
	while _server.is_connection_available():
		var request := Request.new()
		request.peer = _server.take_connection()
		if _open.size() < MOST:
			_open.append(request)
	for request: Request in _open.duplicate():
		if not request.answering and _read(request):
			_serve(request)
		if not request.out.is_empty():
			_write(request)
		var patience := DOWNLOAD_TIMEOUT_MS if request.file else TIMEOUT_MS
		if request in _open and (request.peer.get_status() != StreamPeerTCP.STATUS_CONNECTED
				or Time.get_ticks_msec() - request.since > patience):
			_finish(request)


func _finish(request: Request) -> void:
	request.peer.disconnect_from_host()
	_open.erase(request)
	if request.file:
		var path := request.file.get_path()
		request.file.close()
		DirAccess.remove_absolute(path)


## Sends what the phone will take now: a slow one never holds up a frame.
func _write(request: Request) -> void:
	var sent: int = request.peer.put_partial_data(request.out)[1]
	if sent > 0:
		request.since = Time.get_ticks_msec()
		request.out = request.out.slice(sent)
		if request.out.is_empty() and request.file:
			request.out = request.file.get_buffer(PIECE)
		if request.out.is_empty():
			_finish(request)


## Takes in what has arrived. True once the whole request is here.
func _read(request: Request) -> bool:
	request.peer.poll()
	if request.peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return false
	var waiting := request.peer.get_available_bytes()
	if waiting > 0:
		request.bytes.append_array(request.peer.get_data(waiting)[1])
		request.since = Time.get_ticks_msec()
	if request.bytes.size() > LARGEST:
		_finish(request)
		return false
	var head := _head_end(request.bytes)
	return head >= 0 and request.bytes.size() >= head + int(_header(request.bytes.slice(0, head), "content-length"))


static func _head_end(bytes: PackedByteArray) -> int:
	var at := bytes.find(13)
	while at >= 0 and at + 3 < bytes.size():
		if bytes[at + 1] == 10 and bytes[at + 2] == 13 and bytes[at + 3] == 10:
			return at + 4
		at = bytes.find(13, at + 1)
	return -1


static func _header(head: PackedByteArray, name: String) -> String:
	for line in head.get_string_from_utf8().split("\r\n"):
		if line.to_lower().begins_with(name + ":"):
			return line.substr(name.length() + 1).strip_edges()
	return ""


func _serve(request: Request) -> void:
	request.answering = true
	var split := _head_end(request.bytes)
	var head := request.bytes.slice(0, split)
	var first := head.get_string_from_utf8().get_slice("\r\n", 0).split(" ")
	var target := first[1] if first.size() > 1 else ""
	var route := target.get_slice("?", 0)
	if first[0] == "GET" and route == "/":
		_send(request, 200, "text/html; charset=utf-8", FileAccess.get_file_as_bytes(PAGE))
		return
	var refusal := _refuse(request.peer.get_connected_host(), _header(head, "x-code"), route != "/cast")
	if refusal != 0:
		_send(request, refusal)
		return
	var asked := {}
	if first[0] == "POST":
		var body: Variant = JSON.parse_string(request.bytes.slice(split).get_string_from_utf8())
		if body is Dictionary:
			asked = body
	else:
		for pair in target.get_slice("?", 1).split("&", false):
			asked[pair.get_slice("=", 0)] = pair.get_slice("=", 1).uri_decode()
	var result: Variant = await answer.call(first[0] + " " + route, asked)
	if result is PackedByteArray:
		_send(request, 200, "image/jpeg" if route == "/cast" else "image/png", result)
	elif result is FileAccess:
		request.file = result
		_send(request, 200, "application/zip")
	elif result is Dictionary:
		_send(request, 200, "application/json", JSON.stringify(Log.plain(result)).to_utf8_buffer())
	else:
		_send(request, 404)


## 0 when [param given] is the code; else the status to answer: 401, or 429 after too many wrong ones.
func _refuse(device: String, given: String, heartbeat := true) -> int:
	var now := Time.get_ticks_msec()
	var before: Array = _wrong.get(device, [0, 0])
	if before[0] >= TRIES and now - before[1] < LOCKED_MS:
		return 429
	if given == code:
		_wrong.erase(device)
		if not heartbeat:   # Images alone cannot keep a research session running.
			return 0
		if last_seen == 0:   # the first time since the app started
			reached_at = address()
			_keep()
		last_seen = now
		return 0
	if not given.is_empty():   # a page that has no code yet asks without one
		_wrong[device] = [before[0] % TRIES + 1, now]
	return 401


func _send(request: Request, status: int, type := "text/plain", body := PackedByteArray()) -> void:
	var words := {200: "OK", 401: "Unauthorized", 404: "Not Found", 429: "Too Many Requests"}
	var size := request.file.get_length() if request.file else body.size()
	request.out = ("HTTP/1.1 %d %s\r\nContent-Type: %s\r\nContent-Length: %d\r\nCache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\nConnection: close\r\n\r\n"
		% [status, words[status], type, size]).to_utf8_buffer() + body
