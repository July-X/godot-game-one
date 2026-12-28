extends Node
## 本局自愿开启的采样器。帧间隔按单调时钟测，计数桶大小与飞行时间无关。
const Bluetooth := preload("res://scripts/network/bluetooth_peer.gd")
const MISSING_TEMP := -1000
const UNAVAILABLE := Vector2i(-1, -1)
const ONE_SECOND := 1000000

class Intervals:
	var total := 0
	var maximum := 0
	var buckets := PackedInt32Array()

	func _init() -> void:
		buckets.resize(1002)

	func add(usec: int) -> void:
		maximum = maxi(maximum, usec)
		total += 1
		buckets[mini(1001, ceili(usec / 1000.0))] += 1

	func percentile95() -> int:
		if total == 0:
			return -1
		var left := ceili(total * 0.95)
		for i in buckets.size():
			left -= buckets[i]
			if left <= 0:
				return i
		return -1

	func readout() -> String:
		var value := percentile95()
		if value < 0:
			return "暂无样本"
		return "超过 1 秒" if value > 1000 else "≤ %d 毫秒" % value

var frames := Intervals.new()
var touches := Intervals.new()
var elapsed_usec := 0
var over_16 := 0
var over_33 := 0
var over_50 := 0
var memory_kib := 0
var peak_kib := 0
var is_pss := false
var temperature := MISSING_TEMP
var peak_temperature := MISSING_TEMP
var queued := UNAVAILABLE
var peak_queued := UNAVAILABLE
var recording := false
var _menu: CanvasLayer
var _motion: Node
var _device: Object
var _last := 0
var _next_poll := 0
var _suspended := false

func _ready() -> void:
	_menu = get_parent()
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)

func start() -> void:
	if recording:
		stop()
	frames = Intervals.new()
	touches = Intervals.new()
	elapsed_usec = 0
	over_16 = 0
	over_33 = 0
	over_50 = 0
	memory_kib = 0
	peak_kib = 0
	temperature = MISSING_TEMP
	peak_temperature = MISSING_TEMP
	queued = UNAVAILABLE
	peak_queued = UNAVAILABLE
	_last = 0
	_next_poll = 0
	recording = true
	_bind_pilot()
	set_process(true)

func stop() -> void:
	recording = false
	_unbind()
	set_process(false)
	# 面板保留本次统计，但下一次记录不能沿用插件或后台任务中的旧读数。
	if is_instance_valid(_device):
		_device.flightVitals(false)
	_device = null

func _exit_tree() -> void:
	stop()

func _unbind() -> void:
	if is_instance_valid(_motion) and _motion.stick_applied.is_connected(_on_stick):
		_motion.stick_applied.disconnect(_on_stick)
	_motion = null

func _bind_pilot() -> void:
	var pilot: Node = _menu._battle._player
	if is_instance_valid(pilot) and is_instance_valid(pilot._motion):
		if _motion != pilot._motion:
			_unbind()
			_motion = pilot._motion
			_motion.stick_applied.connect(_on_stick)
	elif is_instance_valid(_motion):
		_unbind()

func _on_stick(usec: int) -> void:
	if _active():
		touches.add(usec)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		_suspended = true
		_last = 0
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		_suspended = false
		_last = 0

func _active() -> bool:
	return recording and not _suspended and GameState.game_running and not get_tree().paused \
		and not _menu.shade.visible and NetworkManager.recovery.deadline == 0

func _process(_delta: float) -> void:
	if not _active():
		_last = 0
		return
	_bind_pilot()
	var now := Time.get_ticks_usec()
	if _last > 0:
		_record_frame(now - _last)
	_last = now
	if now >= _next_poll:
		_next_poll = now + ONE_SECOND
		_read_device()

func _record_frame(interval: int) -> void:
	frames.add(interval)
	elapsed_usec += interval
	if interval > 16667:
		over_16 += 1
	if interval > 33333:
		over_33 += 1
	if interval > 50000:
		over_50 += 1

func _read_device() -> void:
	var peer := multiplayer.multiplayer_peer as Bluetooth
	queued = peer.pending_bytes() if peer else UNAVAILABLE
	if queued.x >= 0 and queued.y >= 0:
		peak_queued = peak_queued.max(queued)
	var radio: Object = NetworkManager.radio
	is_pss = OS.has_feature("android") or Bluetooth.has_reading(radio, &"flightVitals")
	if is_pss:
		if not is_instance_valid(radio):
			return
		_device = radio
		var fields := String(radio.flightVitals(true)).split(",")
		if fields.size() != 2:
			return
		memory_kib = fields[0].to_int()
		temperature = fields[1].to_int()
		peak_temperature = maxi(temperature, peak_temperature)
	else:
		memory_kib = int(OS.get_static_memory_usage() / 1024.0)
	peak_kib = maxi(peak_kib, memory_kib)

## 测试程序可从本机取同一份计数。没有姓名、地址、按键内容或逐帧记录。
func snapshot() -> Dictionary:
	return {"time_ms": roundi(elapsed_usec * .001), "frames": frames.total, "p95_ms": frames.percentile95(),
		"max_us": frames.maximum, "over_16": over_16, "over_33": over_33, "over_50": over_50,
		"sticks": touches.total, "stick_p95_ms": touches.percentile95(), "stick_max_us": touches.maximum,
		"memory_kib": memory_kib, "peak_kib": peak_kib, "pss": is_pss,
		"battery_deci_c": temperature, "peak_deci_c": peak_temperature,
		"rx": queued.x, "tx": queued.y, "rx_peak": peak_queued.x, "tx_peak": peak_queued.y}

func report() -> String:
	if not recording and frames.total == 0:
		return "开启后记录本局帧间隔、摇杆和内存。\n蓝牙联机时会检查本机收发队列。\n\n记录只留在本机，离开本局后清空。"
	var seconds := floori(elapsed_usec / 1000000.0)
	var lines := PackedStringArray()
	lines.append("%s   %02d:%02d    共 %d 帧" % ["记录中" if recording else "已停止", floori(seconds / 60.0), seconds % 60, frames.total])
	lines.append("95%% %s    超 33 ms 有 %d 帧" % [frames.readout(), over_33])
	lines.append("95%% %s    共 %d 次" % [touches.readout(), touches.total] if touches.total else "尚未操作摇杆")
	lines.append("%.1f MiB    峰值 %.1f MiB" % [memory_kib / 1024.0, peak_kib / 1024.0] if memory_kib > 0 else "未提供")
	lines.append("%.1f ℃    最高 %.1f ℃" % [temperature * .1, peak_temperature * .1] if temperature != MISSING_TEMP else "未提供")
	lines.append("待收 %d B    待发 %d B" % [peak_queued.x, peak_queued.y] if peak_queued.x >= 0 else "无读数")
	return "\n".join(lines)
