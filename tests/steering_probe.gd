extends Node
## 通过视口发送真实输入事件。采样物理帧上的位置，不把渲染延迟算入刹车距离。
const MAIN := preload("res://scenes/main.tscn")
const ORIGIN := Vector2(180, 532)
var _pilot
var _stick
var _passed := 0
var _failed := 0

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var battle = MAIN.instantiate()
	get_tree().root.add_child(battle)
	get_tree().current_scene = battle
	battle._asteroid_timer = INF
	battle._wave_director._cooldown = INF
	_pilot = battle._player
	_pilot.position = Vector2(560, 390)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _frames(2)
	var motion = _pilot._motion
	var speed: float = motion.move_speed * GameState.get_move_speed_multiplier(1)
	if not motion.mobile_mode:
		await _keyboard(speed)
		battle._spawn_mobile_controls()
		_stick = battle.get_node("MobileControls")
		_stick.move_input.connect(motion.handle_mobile_move)
		motion.mobile_mode = true
	else:
		_stick = battle.get_node("MobileControls")
	await _touch_controls(speed)
	print("[STEERING] SUMMARY pass=%d failed=%d" % [_passed, _failed])
	get_tree().quit(int(_failed > 0))

func _keyboard(speed: float) -> void:
	var start: Vector2 = _pilot.position
	_key(KEY_LEFT, true)
	_key(KEY_LEFT, false)
	await _frames(2)
	var nudge: float = start.x - _pilot.position.x
	_check("tap_between_ticks_is_one_nudge", nudge > 0 and nudge < 2 and _pilot.velocity.is_zero_approx(), nudge)
	start = _pilot.position
	_key(KEY_RIGHT, true)
	await _frames(1)
	var tap: float = _pilot.position.x - start.x
	_check("one_frame_nudge", tap > 0 and tap < 2.0, tap)
	await _frames(2)
	_check("full_in_three_ticks", is_equal_approx(_pilot.velocity.x, speed))
	_key(KEY_UP, true)
	await _frames(1)
	_check("diagonal_capped", _pilot.velocity.is_equal_approx(Vector2(1,-1).normalized() * speed))
	_key(KEY_UP, false)
	_key(KEY_RIGHT, false)
	_key(KEY_LEFT, true)
	await _frames(1)
	_check("key_reverses_next_tick", _pilot.velocity.x < 0)
	_key(KEY_LEFT, false)
	var released: Vector2 = _pilot.position
	await _frames(3)
	_check("key_up_no_drift", _pilot.position.is_equal_approx(released))
	_key(KEY_DOWN, true)
	_key(KEY_UP, true)
	await _frames(1)
	_check("opposite_keys_cancel", _pilot.velocity.is_zero_approx())
	_key(KEY_UP, false)
	_key(KEY_SHIFT, true)
	_key(KEY_SHIFT, false)
	_key(KEY_DOWN, false)
	await _frames(1)
	_check("shift_latches_axis", _pilot.is_dash_invincible() and _pilot.velocity.y > speed)
	await _frames(70)
	_key(KEY_UP, true)
	get_window().focus_exited.emit()
	await _frames(1)
	_check("focus_loss_no_stuck_key", _pilot.velocity.is_zero_approx())
	_key(KEY_UP, false)
	var mouse := InputEventMouseMotion.new()
	mouse.relative = Vector2(108, 0)
	get_viewport().push_input(mouse, true)
	await _frames(1)
	_check("mouse_after_keyboard", _pilot.velocity.x > 0)
	_key(KEY_LEFT, true)
	get_viewport().push_input(mouse, true)
	await _frames(1)
	_check("key_overrides_mouse", _pilot.velocity.x < 0)
	_key(KEY_LEFT, false)
	await _frames(1)
	_check("mouse_momentum_cleared", _pilot.velocity.is_zero_approx())

func _touch_controls(speed: float) -> void:
	_touch(true)
	_drag(Vector2(4, 0))
	await _frames(4)
	_check("finger_jitter", _pilot.velocity.is_zero_approx())
	_drag(Vector2(16, 0))
	await _frames(12)
	var fine: float = _pilot.velocity.length() / speed
	_check("precision_band", fine > 0.05 and fine < 0.15, fine)
	_drag(Vector2(48, 0))
	await _frames(12)
	var medium: float = _pilot.velocity.length() / speed
	_check("half_push", medium > 0.42 and medium < 0.60, medium)
	_drag(Vector2(90, 0))
	await _frames(6)
	_check("full_tilt_100ms", _pilot.velocity.x > speed * .95 and _pilot.velocity.x <= speed,
		_pilot.velocity.x / speed)
	_drag(Vector2(-90, 0))
	await _frames(1)
	_check("reverse_in_one_tick", _pilot.velocity.x < -speed * .30, _pilot.velocity.x)
	await _frames(15)
	_drag(Vector2(0, -90))
	await _frames(1)
	_check("right_angle_turn_stops_sideways_slide", absf(_pilot.velocity.x) < 0.5
		and _pilot.velocity.y < -speed * .30, _pilot.velocity)
	await _frames(15)
	_touch(false)
	var released: Vector2 = _pilot.position
	await _frames(3)
	var brake: float = released.distance_to(_pilot.position)
	_check("stop_in_three_ticks", _pilot.velocity.is_zero_approx() and brake < 4.0, brake)
	_touch(true)
	_drag(Vector2(324, 0))
	_drag(Vector2(190, 0))
	_check("reverse_after_overtravel", _pilot._motion.touch_move.x < 0)
	_touch(false)
	_touch(true)
	_drag(Vector2(-10, 0))
	_pilot.request_touch_dash()
	_drag(Vector2(74, 0))
	await _frames(1)
	_check("precision_dash_keeps_press_direction", _pilot.is_dash_invincible() and _pilot.velocity.x < -speed)
	_touch(false)
	await _frames(15)
	_check("release_during_dash", _pilot.velocity.is_zero_approx() and _stick._move_touch_id == -1)
	await _frames(60)
	_touch(true)
	_drag(Vector2(106, 0))
	await _frames(16)
	_pilot.request_touch_dash()
	await _frames(2)
	_touch(false)
	while _pilot._motion.is_dashing():
		await _frames(1)
	_check("no_stale_velocity_after_dash", _pilot.velocity.is_zero_approx(), _pilot.velocity)

func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame

func _touch(pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.position = ORIGIN
	event.pressed = pressed
	get_viewport().push_input(event, true)

func _drag(offset: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.position = ORIGIN + offset
	get_viewport().push_input(event, true)

func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = pressed
	get_viewport().push_input(event, true)

func _check(label: String, passed: bool, value = "") -> void:
	print("[STEERING] ", label, " pass=", passed, " ", value)
	_passed += int(passed)
	_failed += int(not passed)
