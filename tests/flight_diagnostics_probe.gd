extends Node
## 通过真实菜单和摇杆开启记录，检查本地统计不会改变暂停与离场。
const Recorder := preload("res://scripts/battle/flight_diagnostics.gd")
const ORIGIN := Vector2(142, 546)
var _failed := 0
var _passed := 0
var _menu
var _capture := ""

class Device extends RefCounted:
	var reading := "123456,337"

	func flightVitals(active := true) -> String:
		if not active:
			reading = ""
		return reading

	func radioPendingBytes(token: int, outgoing: bool) -> int:
		return (712 if outgoing else 356) if token == 42 else -1

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("cycles"):
		await _cycles(args)
		return
	if args.size() == 2 and args[0] == "capture":
		_capture = args[1]
	_check("isolated", FlightPaint._file.is_empty() and Leaderboard._file.is_empty())
	var buckets := Recorder.Intervals.new()
	_check("no_percentile_without_samples", buckets.percentile95() == -1)
	for i in 95:
		buckets.add(16001)
	for i in 5:
		buckets.add(1200000)
	_check("p95_boundary", buckets.percentile95() == 17 and buckets.maximum == 1200000)
	buckets.add(1001000)
	_check("capped_histogram", buckets.percentile95() == 1001 and buckets.buckets.size() == 1002)
	var world = preload("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child(world)
	get_tree().current_scene = world
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Input.emulate_mouse_from_touch = true
	world._wave_director._cooldown = INF
	world._asteroid_timer = INF
	world._spawn_mobile_controls()
	var stick := world.get_node("MobileControls")
	var motion = world._player._motion
	stick.move_input.connect(motion.handle_mobile_move)
	motion.mobile_mode = true
	world._hud._layout_battle_hud()
	_menu = world._hud.menu
	await _frames(6)
	_check("off_by_default", _menu.recorder == null and not motion.stick_applied.has_connections())
	await _tap(_menu.trigger)
	await _capture_frame("menu")
	_check("initial_menu", get_tree().paused and _menu.diagnostics.visible)
	await _tap(_menu.diagnostics)
	_check("safe_details", _menu._showing_diagnostics and get_tree().paused and _menu.recorder != null
		and _menu._safe.encloses(_menu.panel.get_global_rect()) and _menu.home.text == "返回菜单")
	await _capture_frame("intro")
	_back()
	await _frames(2)
	_check("back_one_level", not _menu._showing_diagnostics and _menu.shade.visible and not _menu.departing)
	_key(KEY_TAB)
	_key(KEY_TAB)
	_key(KEY_ENTER)
	await _frames(2)
	_check("keyboard", _menu._showing_diagnostics)
	await _tap(_menu.resume)
	var sample = _menu.recorder
	_check("running", not get_tree().paused and sample.recording and motion.stick_applied.has_connections())
	_touch(ORIGIN, true, 0)
	for amount: float in [14, 78, -78]:
		var drag := InputEventScreenDrag.new()
		drag.position = ORIGIN + Vector2(amount, 0)
		get_viewport().push_input(drag, true)
		await _frames(4)
	_touch(ORIGIN, false, 0)
	await _frames(8)
	_check("actual_touch_and_brake", sample.touches.total == 4 and world._player.velocity.is_zero_approx())
	_check("frame_samples", sample.frames.total >= 14 and sample.elapsed_usec > 0)
	_check("no_transport", sample.queued == Recorder.UNAVAILABLE)
	var active_ms: int = sample.elapsed_usec
	sample.notification(NOTIFICATION_APPLICATION_PAUSED)
	await _frames(6)
	_check("suspend_omitted", sample.elapsed_usec == active_ms and sample._last == 0)
	sample.notification(NOTIFICATION_APPLICATION_RESUMED)
	await _frames(3)
	_check("resume_samples", sample.elapsed_usec > active_ms)
	_touch(ORIGIN, true, 0)
	await _tap(_menu.trigger)
	_check("second_finger_releases_stick", stick._move_touch_id == -1)
	_touch(ORIGIN, false, 0)
	await _tap(_menu.diagnostics)
	var before: Dictionary = sample.snapshot()
	await _frames(6)
	_check("menu_time_omitted", sample.snapshot() == before)
	_check("no_overlap", _menu._detail.get_global_rect().end.y <= _menu.resume.get_global_rect().position.y
		and _menu._detail.get_minimum_size().x <= 360
		and _menu._detail.get_global_rect().end.x < _menu.panel.get_global_rect().end.x)
	await _capture_frame("reading")
	await _tap(_menu.home)
	_check("stopped", not sample.recording and not motion.stick_applied.has_connections() and not _menu.departing)
	await _check_long_report(sample)
	await _tap(_menu.resume)
	await _frames(4)
	_check("new_interval", sample.recording and sample.touches.total == 0)
	sample.stop()
	sample.frames = Recorder.Intervals.new()
	sample.over_16 = 0
	sample.over_33 = 0
	sample.over_50 = 0
	for us in [16667,16668,33333,33334,50000,50001]:
		sample._record_frame(us)
	_check("thresholds", sample.over_16 == 5 and sample.over_33 == 3 and sample.over_50 == 1)
	var device := Device.new()
	NetworkManager.radio = device
	sample.start()
	sample._read_device()
	_check("device_units", sample.memory_kib == 123456 and sample.temperature == 337 and sample.is_pss)
	sample.stop()
	_check("stopped_snapshot_only", device.reading.is_empty() and sample.peak_kib == 123456)
	sample.start()
	sample._read_device()
	_check("restart_no_old_values", sample.peak_kib == 0 and sample.temperature == Recorder.MISSING_TEMP)
	device.reading = "23456,305"
	sample._read_device()
	_check("fresh_peak", sample.peak_kib == 23456 and sample.peak_temperature == 305)
	sample.stop()
	var leaving := Recorder.new()
	_menu.add_child(leaving)
	device.reading = "31234,291"
	leaving.start()
	leaving._read_device()
	leaving.free()
	_check("exit_releases_device_reading", device.reading.is_empty())
	NetworkManager.radio = null
	var peer := Recorder.Bluetooth.new()
	peer._radio = device
	peer._token = 42
	_check("inactive_no_data", peer.pending_bytes() == Recorder.UNAVAILABLE)
	peer._peer_up = true
	_check("local_queue", peer.pending_bytes() == Vector2i(356, 712))
	peer._radio = RefCounted.new()
	_check("optional_desktop_readings", peer.pending_bytes() == Recorder.UNAVAILABLE)
	peer._peer_up = false
	peer._token = 0
	await _tap(_menu.trigger)
	await _tap(_menu.home)
	_check("end_confirm_no_diagnostics", not _menu.diagnostics.visible and not _menu.departing)
	await _tap(_menu.home)
	await _frames(10)
	_check("discarded", not is_instance_valid(sample) and not get_tree().paused and Leaderboard.get_entries().is_empty())
	print("[DIAGNOSTICS] SUMMARY pass=", _passed, " failed=", _failed)
	preload("res://tests/audio_drain.gd").quit_after_scene(get_tree(), int(_failed != 0))

func _cycles(args: PackedStringArray) -> void:
	var tree := get_tree()
	if not FlightPaint._file.is_empty() or not Leaderboard._file.is_empty():
		push_error("Cycles require an isolated project")
		tree.quit(1)
		return
	tree.current_scene = null
	var title_nodes := 0
	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var audit := args.has("audit")
	var baseline := args.has("baseline")
	for i in (160 if audit else 20):
		seed(45265 + i)
		tree.change_scene_to_file("res://scenes/main.tscn")
		await tree.scene_changed
		var world := tree.current_scene
		var menu = world._hud.menu
		var motion = world._player._motion
		motion.mobile_mode = true
		_check("fresh", menu.recorder == null and not motion.stick_applied.has_connections())
		menu.trigger.pressed.emit()
		if not baseline:
			menu.diagnostics.pressed.emit()
		menu.resume.pressed.emit()
		var sample = menu.recorder
		motion.handle_mobile_move(Vector2(.2, 0))
		await _frames(8)
		motion.handle_mobile_move(Vector2.ZERO)
		await _frames(12)
		if baseline:
			_check("off", sample == null)
		else:
			_check("measured", sample.recording and sample.frames.total > 10 and sample.touches.total == 2)
		menu.return_home()
		await tree.scene_changed
		await _frames(8)
		# 在相同进度比较稳定后的对象数。游戏里正常保留 20 至 50 像素的 31 种陨石。
		var settled := audit and (i in [0, 3, 9] or i % 20 == 19)
		if settled:
			await preload("res://tests/audio_drain.gd").finish(tree)
			await _frames(30)
		if audit and args.has("uncached"):
			SpriteFactory._asteroid_cache.clear()
		var nodes := tree.get_node_count()
		if i == 0:
			title_nodes = nodes
		var unused := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
		_check("no_recorder", not is_instance_valid(sample) and not is_instance_valid(motion))
		_check("back_at_title", nodes == title_nodes and unused <= orphans and Pool._active.is_empty()
			and tree.current_scene.scene_file_path == "res://scenes/ui/title_screen.tscn" and not GameState.game_running)
		print("[CYCLES] ", JSON.stringify({"round": i + 1, "nodes": nodes, "orphans": unused,
			"rocks": SpriteFactory._asteroid_cache.size(), "settled": settled,
			"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)), "bytes": OS.get_static_memory_usage()}))
	_check("no_history", Leaderboard.get_entries().is_empty())
	print("[DIAGNOSTICS] SUMMARY pass=", _passed, " failed=", _failed)
	preload("res://tests/audio_drain.gd").quit_after_scene(tree, int(_failed != 0))

func _check_long_report(sample) -> void:
	sample.frames.total = 108000
	sample.frames.buckets[1000] = sample.frames.total
	sample.over_33 = 65432
	sample.elapsed_usec = 7200000000
	sample.is_pss = true
	sample.memory_kib = 1234567
	sample.peak_kib = 2345678
	sample.peak_queued = Vector2i(1048576, 1048576)
	_menu._refresh_report()
	await _frames(3)
	_check("long_report", _menu._detail.get_minimum_size().x <= 360
		and _menu._detail.get_global_rect().end.x < _menu.panel.get_global_rect().end.x
		and _menu._detail.get_global_rect().end.y < _menu.home.get_global_rect().position.y)
	await _capture_frame("long")

func _touch(at: Vector2, pressed: bool, finger: int) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.position = at
	event.pressed = pressed
	get_viewport().push_input(event, true)

func _tap(button: Control) -> void:
	var point := button.get_global_rect().get_center()
	_touch(point, true, 1)
	await _frames(1)
	_touch(point, false, 1)
	await _frames(3)

func _key(code: Key) -> void:
	var key := InputEventKey.new()
	key.keycode = code
	key.pressed = true
	get_viewport().push_input(key, true)

func _back() -> void:
	get_tree().root.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)

func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame

func _capture_frame(label: String) -> void:
	if not _capture.is_empty():
		await RenderingServer.frame_post_draw
		_check(label, get_viewport().get_texture().get_image().save_png(_capture.path_join(label + ".png")) == OK)

func _check(label: String, ok: bool) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("[DIAGNOSTICS] ", label, " pass=false")
