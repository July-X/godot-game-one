extends MultiplayerPeerExtension
## One secure Bluetooth link. First-time system pairing precedes the game handshake.
## The game sees the same two slots and
## SceneMultiplayer messages as on desktop. No IP address, relay or network device.
const HOST := 1
const GUEST := 2
const FRAME_LIMIT := 256 * 1024
const HEADER := 6
const CONNECT_TIMEOUT_MS := 12_000
const PAIR_TIMEOUT_MS := 65_000
const FRAME_BUDGET := 128

var _radio: Object
var _token := 0
var _host := false
var _partner := ""
var _peer_up := false
var _until := 0
var _status := CONNECTION_DISCONNECTED
var _target := 0
var _mode := TRANSFER_MODE_RELIABLE
var _channel := 0
var _refuse := false
var _inbox: Array[PackedByteArray] = []
var _failed := false
var partner_label := ""
var lock_partner := false
var sent_bytes := 0
var phase := "opening"

func open(radio: Object, host: bool, address := "") -> Error:
	_radio = radio
	_host = host
	_partner = address
	lock_partner = host and not address.is_empty()
	if not is_instance_valid(_radio):
		return ERR_UNAVAILABLE
	_token = _radio.beginRadio(host, address)
	if _token <= 0:
		return ERR_CANT_CONNECT
	_status = CONNECTION_CONNECTED if host else CONNECTION_CONNECTING
	_until = Time.get_ticks_msec() + CONNECT_TIMEOUT_MS
	return OK

func _poll() -> void:
	if _token == 0:
		return
	var state: String = _radio.radioState(_token)
	if phase != state:
		# Only the system pairing screen gets extra time. A paired connection never waits a minute.
		if state == "pairing":
			_until = Time.get_ticks_msec() + PAIR_TIMEOUT_MS
		elif phase == "pairing":
			_until = Time.get_ticks_msec() + CONNECT_TIMEOUT_MS
		phase = state
	if state == "connected" and not _peer_up:
		if _refuse:
			_drop()
			return
		_partner = _radio.radioPartner(_token)
		partner_label = _radio.radioLabel(_token)
		_status = CONNECTION_CONNECTED
		_peer_up = true
		peer_connected.emit(_get_packet_peer())
	if _peer_up and not _failed:
		# Drain the last complete frames before reporting loss, including intentional exit.
		for i in FRAME_BUDGET:
			var frame: PackedByteArray = _radio.radioRead(_token)
			if frame.is_empty():
				break
			if not _accept_frame(frame):
				_failed = true
				break
		if not _inbox.is_empty():
			return
	if state in ["closed", "denied", "unpaired", "unsupported"] or _failed or (not _peer_up and not _host and Time.get_ticks_msec() >= _until):
		_drop()

## Android 单例动态注册的方法不一定出现在 has_method 中。构建时检查安装包的接口，
## 桌面替身则按自身能力判断，不向联机协议增加探测消息。
static func has_reading(radio: Object, method: StringName) -> bool:
	return is_instance_valid(radio) and (radio.has_method(method) or (
		Engine.has_singleton("FlightRadio") and radio == Engine.get_singleton("FlightRadio")))

## 收、发队列的本机字节数。重连窗口没有可用读数。
func pending_bytes() -> Vector2i:
	if not _peer_up or not has_reading(_radio, &"radioPendingBytes"):
		return Vector2i(-1, -1)
	return Vector2i(_radio.radioPendingBytes(_token, false), _radio.radioPendingBytes(_token, true))

func _drop() -> void:
	var was_up := _peer_up
	_radio.endRadio(_token)
	_token = 0
	_peer_up = false
	_inbox.clear()
	_failed = false
	if not _host:
		_status = CONNECTION_DISCONNECTED
		return
	if was_up:
		peer_disconnected.emit(GUEST)
		if _status == CONNECTION_DISCONNECTED:
			return
		# A lobby can change partners. Once flying, only the original phone can try the ticket.
		_token = _radio.beginRadio(true, _partner if lock_partner else "")
	if _token <= 0:
		_status = CONNECTION_DISCONNECTED

func _close() -> void:
	if _token > 0:
		_radio.endRadio(_token)
	_token = 0
	_peer_up = false
	_status = CONNECTION_DISCONNECTED
	_inbox.clear()

func _disconnect_peer(peer: int, force: bool) -> void:
	if not _peer_up or peer != _get_packet_peer():
		return
	if force:
		# SceneMultiplayer has already removed a forcibly disconnected peer.
		_close()
	else:
		_failed = true

func _put_packet_script(data: PackedByteArray) -> Error:
	if _target == -_get_packet_peer() or _target == _get_unique_id():
		return OK
	if not _peer_up:
		return OK if _target == TARGET_PEER_BROADCAST else ERR_UNAVAILABLE
	if _target > 0 and _target != _get_packet_peer():
		return ERR_INVALID_PARAMETER
	if data.is_empty() or data.size() > _get_max_packet_size() or _channel < 0 or _channel > 255:
		return ERR_INVALID_DATA
	# Compress only sizeable snapshots. Never fragment or drop an ordered game event.
	var frame := PackedByteArray()
	frame.resize(HEADER)
	frame[0] = _mode
	frame[1] = _channel
	frame.encode_u32(2, 0)
	if data.size() >= 256:
		var smaller := data.compress(FileAccess.COMPRESSION_DEFLATE)
		if not smaller.is_empty() and smaller.size() < data.size():
			frame.encode_u32(2, data.size())
			data = smaller
	frame.append_array(data)
	if not _radio.radioWrite(_token, frame):
		_failed = true
		return ERR_CONNECTION_ERROR
	sent_bytes += frame.size() + 4
	return OK

func _accept_frame(frame: PackedByteArray) -> bool:
	if frame.size() <= HEADER or frame.size() > FRAME_LIMIT or frame[0] > TRANSFER_MODE_RELIABLE:
		return false
	var size := frame.decode_u32(2)
	if size > _get_max_packet_size():
		return false
	if size > 0:
		var payload := frame.slice(HEADER).decompress(size, FileAccess.COMPRESSION_DEFLATE)
		if payload.size() != size:
			return false
		frame = frame.slice(0, HEADER)
		frame.append_array(payload)
	_inbox.append(frame)
	return true

func _get_packet_script() -> PackedByteArray:
	return _inbox.pop_front().slice(HEADER) if not _inbox.is_empty() else PackedByteArray()

func _get_available_packet_count() -> int:
	return _inbox.size()

func _get_max_packet_size() -> int:
	return FRAME_LIMIT - HEADER

func _get_packet_channel() -> int:
	return _inbox[0][1] if not _inbox.is_empty() else 0

func _get_packet_mode() -> TransferMode:
	return _inbox[0][0] as TransferMode if not _inbox.is_empty() else TRANSFER_MODE_RELIABLE

func _get_packet_peer() -> int:
	return GUEST if _host else HOST

func _set_target_peer(peer: int) -> void:
	_target = peer

func _get_unique_id() -> int:
	return HOST if _host else GUEST

func _get_transfer_channel() -> int:
	return _channel

func _set_transfer_channel(channel: int) -> void:
	_channel = channel

func _get_transfer_mode() -> TransferMode:
	return _mode

func _set_transfer_mode(mode: TransferMode) -> void:
	_mode = mode

func _is_server() -> bool:
	return _host

func _is_server_relay_supported() -> bool:
	return false

func _get_connection_status() -> ConnectionStatus:
	return _status

func _is_refusing_new_connections() -> bool:
	return _refuse

func _set_refuse_new_connections(refuse: bool) -> void:
	_refuse = refuse
