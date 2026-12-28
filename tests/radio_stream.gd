extends RefCounted
## Desktop substitute for the phone's byte stream only. Both real Godot peers,
## the gameplay RPCs and the lobby still use the Bluetooth path. No network beyond localhost.
var port: int
var access := "ready"
var devices := '[{"id":"paired","name":"流星号"}]'
var session := 0
var opens := 0
var listener := TCPServer.new()
var socket: StreamPeerTCP
var _configured := false
var want := 0
var scanning := false
var reveal := "visible"
var scan_state := "searching"
var discovered: Array = []
var stale_scans := 0
var forced_state := ""

func radioSearch(_request: bool) -> String:
	scanning = scan_state == "searching"
	return scan_state

func radioResults(revision: int) -> String:
	if not scanning:
		stale_scans += 1
	if revision == discovered.size():
		return ""
	return JSON.stringify({"revision": discovered.size(), "devices": discovered, "status": scan_state})

func radioStopSearch() -> void:
	scanning = false

func radioReveal(_request: bool) -> String:
	return "waiting"

func radioVisibility() -> String:
	return reveal

func radioAccess(_request: bool) -> String:
	return access

func radioDevices() -> String:
	return devices

func radioLocalLabel() -> String:
	return "远航号\n一队 MatePad 11"

func radioSettings(_permissions: bool) -> bool:
	return true

func beginRadio(host: bool, partner: String) -> int:
	if access != "ready" or (not host and partner != "paired"):
		return 0
	endRadio(session)
	if not forced_state.is_empty():
		opens += 1
		session = opens
		return session
	if host:
		if listener.listen(port, "127.0.0.1") != OK:
			return 0
	else:
		socket = StreamPeerTCP.new()
		if socket.connect_to_host("127.0.0.1", port) != OK:
			return 0
		socket.big_endian = true
	opens += 1
	session = opens
	return session

func endRadio(token: int) -> void:
	if token != session:
		return
	if socket:
		socket.disconnect_from_host()
		socket = null
	listener.stop()
	_configured = false
	want = 0
	session = 0

func radioState(token: int) -> String:
	if token != session or token == 0:
		return "closed"
	if not forced_state.is_empty():
		return forced_state
	if listener.is_connection_available():
		socket = listener.take_connection()
		socket.big_endian = true
		listener.stop()
	if not socket:
		return "listening"
	socket.poll()
	match socket.get_status():
		StreamPeerTCP.STATUS_CONNECTED:
			return "connected"
		StreamPeerTCP.STATUS_CONNECTING:
			return "opening"
	return "closed"

func radioPartner(_token: int) -> String:
	return "paired"

func radioLabel(_token: int) -> String:
	return "流星号"

func radioPendingBytes(token: int, outgoing: bool) -> int:
	if token == 0 or token != session or not socket or socket.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return -1
	return 0 if outgoing else socket.get_available_bytes()

func radioRead(token: int) -> PackedByteArray:
	if token != session or not socket or socket.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return PackedByteArray()
	if want == 0 and socket.get_available_bytes() >= 4:
		# 重连时监听端还没重开，短暂的 CONNECTED 也可能紧接拒绝。
		# 收到第一帧的长度后才为这条连接设置一次，避开已失效的套接字。
		if not _configured:
			socket.set_no_delay(true)
			_configured = true
		want = socket.get_32()
	if want > 0 and socket.get_available_bytes() >= want:
		var result := socket.get_data(want)
		want = 0
		return result[1]
	return PackedByteArray()

func radioWrite(token: int, data: PackedByteArray) -> bool:
	if token != session or not socket:
		return false
	socket.put_32(data.size())
	return socket.put_data(data) == OK
