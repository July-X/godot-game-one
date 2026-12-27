extends RefCounted
## One foreground scan or visibility prompt. The lobby owns this object and cancels it
## before pairing or leaving. Native callbacks from previous scans cannot add new buttons.
signal results(devices: Array, state: String)
signal visibility(state: String)
const SCAN_MS := 18_000
const POLL_MS := 250
const PROMPT_MS := 60_000
var _radio: Object
var _reveal := false
var _waiting := false
var _deadline := 0
var _revision := -1
var _next := 0
var _last := ""

func _init(radio: Object) -> void:
	_radio = radio

func stop() -> void:
	if _deadline and not _reveal and _radio != null:
		_radio.radioStopSearch()
	_deadline = 0
	_revision = -1
	_waiting = false
	_next = 0
	_last = ""

func start(reveal: bool, request: bool) -> void:
	stop()
	_reveal = reveal
	# The Android Java singleton accepts dynamic calls that has_method does not enumerate.
	if _radio == null:
		_report("unavailable")
		return
	_begin(request)

func _begin(request: bool) -> void:
	var state: String = _radio.radioReveal(request) if _reveal else _radio.radioSearch(request)
	if state == "asking":
		if not _waiting:
			_deadline = Time.get_ticks_msec() + PROMPT_MS
		_waiting = true
	else:
		_waiting = false
		if state in ["waiting", "visible", "searching"]:
			_deadline = Time.get_ticks_msec() + (PROMPT_MS if _reveal else SCAN_MS)
		else:
			_deadline = 0
	_report(state)

func poll(now: int) -> void:
	if not _deadline or now < _next:
		return
	_next = now + POLL_MS
	if now >= _deadline:
		var expired := _reveal or _waiting
		stop()
		_report("expired" if expired else "complete")
		return
	if _waiting:
		_begin(false)
	elif _reveal:
		var state: String = _radio.radioVisibility()
		if state == "visible":
			_deadline = now + PROMPT_MS
		elif state != "waiting":
			_deadline = 0
		_report(state)
	else:
		var raw: String = _radio.radioResults(_revision)
		if raw.is_empty():
			return
		var packet: Variant = JSON.parse_string(raw)
		if not packet is Dictionary or not packet.get("devices") is Array or not packet.get("status") is String:
			stop()
			_report("unavailable")
			return
		_revision = int(packet.get("revision", -1))
		if packet.status != "searching":
			_deadline = 0
			_radio.radioStopSearch()
		results.emit(packet.devices, packet.status)

func _report(state: String) -> void:
	if state == _last:
		return
	_last = state
	if _reveal:
		visibility.emit(state)
	else:
		results.emit([], state)
