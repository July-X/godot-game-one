extends Node
## 只在隔离的长测入口中跨局观察。移动、选卡和重新出击均走游戏已有路径。
const TITLE := "res://scenes/ui/title_screen.tscn"
const FLIGHT := "res://scenes/main.tscn"
const REPORT_MS := 30000
const RETRY_MS := 2200
var _target_ms := 1200000
var _auto := false
var _turns := false
var _up_drags := 0
var _world
var _sample
var _round := 0
var _host := false
var _previous_ms := 0
var _first := 0
var _next_report := 0
var _retry_at := 0
var _complete := false
var _stage := -1
var _origin := Vector2.ZERO
var _last_batch := -1
var _taps := 0

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	set_process(false)
	_begin.call_deferred()

func _begin() -> void:
	if not FlightPaint._file.is_empty() or not Leaderboard._file.is_empty():
		push_error("Flight soak requires an in-memory profile")
		get_tree().quit(1)
		return
	var args := OS.get_cmdline_user_args()
	_auto = not args.is_empty() and args[0] == "auto"
	_turns = args.has("turns")
	if _auto and args.size() > 1:
		_target_ms = maxi(1, args[1].to_int()) * 1000
	get_tree().current_scene = null
	if get_tree().change_scene_to_file(TITLE) != OK:
		get_tree().quit(1)
		return
	await get_tree().scene_changed
	print("[SOAK] ready (isolated)")
	set_process(true)
	if _auto:
		get_tree().current_scene.get_node("Menu/BtnSingle").pressed.emit()

func _process(_delta: float) -> void:
	var current := get_tree().current_scene
	if not is_instance_valid(current) or current.scene_file_path != FLIGHT:
		return
	var now := Time.get_ticks_msec()
	if not is_instance_valid(_world) or current != _world:
		if not GameState.game_running or not is_instance_valid(current._player):
			return
		if NetworkManager.is_online() and not current._player_entry_ready:
			return
		_enter(current, now)
	if not GameState.game_running:
		if _retry_at == 0:
			_report("result", now)
			_previous_ms += _sample.snapshot().time_ms
			_retry_at = now + RETRY_MS
		if now >= _retry_at and _host:
			_world._restart()
		return
	if not _sample._active():
		return
	_drive(now)
	if now >= _next_report:
		_next_report = now + REPORT_MS
		_report("progress", now)
	if not _complete and _previous_ms + _sample.elapsed_usec / 1000.0 >= _target_ms:
		_complete = true
		_report("complete", now)
		# 双机分别计时。先达标的一端继续操作，避免对端被断线打断。
		if _auto:
			set_process(false)
			get_tree().quit(int(_sample.touches.total == 0))

func _enter(world, now: int) -> void:
	_world = world
	_host = not NetworkManager.is_online() or multiplayer.is_server()
	_round += 1
	_retry_at = 0
	_stage = -1
	_last_batch = -1
	_taps = 0
	_up_drags = 0
	if not _first:
		_first = now
		_next_report = now + REPORT_MS
	if not world.has_node("MobileControls"):
		world._spawn_mobile_controls()
		var motion = world._player._motion
		world.get_node("MobileControls").move_input.connect(motion.handle_mobile_move)
		motion.mobile_mode = true
	var safe: Rect2 = world.get_node("MobileControls")._safe
	_origin = safe.position + safe.size * Vector2(.17 if _host else .28, .77)
	var menu = world._hud.menu
	menu.toggle()
	menu._toggle_diagnostics()
	menu._resume()
	_sample = menu.recorder
	_report("takeoff", now)

func _drive(now: int) -> void:
	# 按真实时间发事件，慢帧时不补发过期的拖动。
	var beat := floori((now - _first) / 480.0)
	var stage := beat % 12
	if stage != _stage:
		if stage == 0:
			_touch(_origin, true, 0)
		elif stage == 7:
			_touch(_origin, false, 0)
		elif stage < 7:
			var drag := InputEventScreenDrag.new()
			var dx: int = [0, 14, 88, -88, -88, 88, -14][stage]
			drag.index = 0
			drag.position = _origin + Vector2(dx if _host else -dx, 0)
			# 双端长期横向射击容易错过上方的精英。轮流下移再上推，只改测试手势。
			if _turns and stage >= 4 and (beat % 24 < 12) == _host:
				drag.position = _origin + Vector2(0, [88, -88, -14][stage - 4])
				if stage == 5:
					_up_drags += 1
			get_viewport().push_input(drag, true)
		_stage = stage
	var hud = _world._hud
	if hud._draft_batch < 0 or hud._draft_batch == _last_batch or not hud._draft_panel.visible:
		return
	var row: HBoxContainer = hud._draft_row
	if row.get_child_count() != 3:
		return
	var card: Button = row.get_child(_taps % 3)
	if card.size.x < 10 or not card.is_visible_in_tree() or card.disabled:
		return
	_last_batch = hud._draft_batch
	var center := card.get_global_rect().get_center()
	_touch(center, true, 1)
	_touch(center, false, 1)
	_taps += 1

func _touch(point: Vector2, pressed: bool, finger: int) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.position = point
	event.pressed = pressed
	get_viewport().push_input(event, true)

func _report(kind: String, now: int) -> void:
	var row: Dictionary = _sample.snapshot()
	if _turns:
		row.turns = _up_drags
	row.merge({"event": kind, "round": _round, "elapsed_ms": now - _first,
		"flight_ms": _previous_ms + row.time_ms, "duo": NetworkManager.is_online(),
		"host": _host, "level": GameState.level, "score": GameState.score,
		"nodes": get_tree().get_node_count(), "pool": Pool._active.size(), "draft_taps": _taps,
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))})
	print("[SOAK] ", JSON.stringify(row))
