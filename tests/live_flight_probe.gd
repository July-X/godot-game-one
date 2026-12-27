extends Node
## 桌面预览与手机共用输入分发，防止把视觉上的摇杆当成可操作的摇杆。
const LIVE := preload("res://tests/live_flight.tscn")
var _passed := 0
var _failed := 0

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var live = LIVE.instantiate()
	get_tree().root.add_child(live)
	get_tree().current_scene = live
	await _frames()
	_check("auto_silent", AudioServer.is_bus_mute(0) and live._tick > 0)
	_check("demo_uses_real_joystick", live._stick._move_touch_id == 0 and live._pilot._motion.stick_active())
	if OS.get_cmdline_user_args().has("tour"):
		await _tour(live)
		live._start()
		await _frames()
	live._press_skill("dash")
	await _frames()
	_check("demo_second_finger", live._pilot.is_dash_invincible() and live._stick._move_touch_id == 0)
	_press(KEY_M)
	_check("unmute", not AudioServer.is_bus_mute(0))
	_press(KEY_F6)
	await _frames()
	var pilot = live._pilot
	var battle = live._battle
	_check("touch_layout", battle.has_node("MobileControls") and pilot._motion.mobile_mode)
	_check("touch_has_no_desktop_hint", not battle._hud._controls_label.visible)
	var start: Vector2 = pilot.position
	_click(Vector2(160, 500), true)
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.position = Vector2(250, 500)
	drag.relative = Vector2(90, 0)
	get_viewport().push_input(drag, true)
	await _frames(6)
	_check("drag_moves_real_pilot", pilot.position.x > start.x and pilot._motion.touch_move.x > .7)
	_click(drag.position, false)
	await _frames(6)
	_check("release_brakes", pilot.velocity.is_zero_approx())
	var dash := battle.get_node("HUD/SkillBar").get_child(2) as Button
	var at := dash.get_global_rect().get_center()
	_click(at, true)
	_click(at, false)
	await _frames()
	_check("touch_dash", pilot.is_dash_invincible())
	_press(KEY_F5)
	await _frames()
	_check("retry_keeps_controls_and_audio", not is_instance_valid(pilot)
		and live._battle.has_node("MobileControls") and not AudioServer.is_bus_mute(0))
	live._battle._restart()
	await get_tree().scene_changed
	await _frames()
	_check("result_retry_keeps_touch", live._battle == get_tree().current_scene
		and live._pilot._motion.mobile_mode and live._battle.has_node("MobileControls"))
	_press(KEY_TAB)
	await _frames()
	_check("desktop", not live._pilot._motion.mobile_mode and not live._battle.has_node("MobileControls"))
	var hint: Label = live._battle._hud._controls_label
	_check("arrows_are_discoverable", hint.visible and "方向键" in hint.text)
	if DisplayServer.get_name() != "headless":
		_press(KEY_ESCAPE)
		_check("one_escape_releases", Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and not live._pilot._motion.mouse_enabled)
		var button: Button = live._battle.get_node("HUD/SkillBar").get_child(2)
		var center := button.get_global_rect().get_center()
		_click(center, true)
		_click(center, false)
		await _frames()
		_check("skill_click_preserves_keyboard_mode", live._pilot.is_dash_invincible()
			and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and "启用鼠标" in hint.text)
		_press(KEY_ESCAPE)
		_check("next_escape_captures", Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
			and live._pilot._motion.mouse_enabled and "释放鼠标" in hint.text)
	_press(KEY_TAB)
	await _frames()
	_check("back_to_demo", live._tick > 0 and get_tree().get_nodes_in_group("player").size() == 1)
	_press(KEY_F7)
	await _frames()
	_check("preview_late_draft", UpgradeDraft.has_draft(1) and live._mode == live.Mode.TOUCH
		and UpgradeDraft.get_draft(1).cards == ["pierce", "overdrive", "bounty"])
	_press(KEY_F5)
	await _frames()
	_check("preview_does_not_change_new_game", not UpgradeDraft.has_draft(1)
		and GameState.get_card_stacks(1).is_empty() and GameState.score == 0 and GameState.level == 1)
	live._start(live.Mode.AUTO)
	await _frames()
	live._battle._hud.menu.return_home()
	await get_tree().scene_changed
	await _frames()
	var title := get_tree().current_scene
	_check("leaving_demo_keeps_title_open", title.scene_file_path == "res://scenes/ui/title_screen.tscn"
		and not GameState.game_running and not is_instance_valid(live._pilot))
	title.get_node("Menu/BtnSingle").pressed.emit()
	await get_tree().scene_changed
	await _frames()
	_check("manual_start_after_demo_uses_fresh_input", live._mode == live.Mode.DESKTOP
		and live._battle == get_tree().current_scene and GameState.game_running and live._pilot.is_processing_unhandled_input())
	print("[LIVE_TEST] SUMMARY pass=%d failed=%d" % [_passed, _failed])
	await preload("res://tests/audio_drain.gd").finish(get_tree())
	get_tree().quit(int(_failed > 0))

func _tour(live: Node) -> void:
	var jobs: Node = live._battle._jobs
	var last := ""
	var bonus_ticks := 0
	var active := false
	while is_instance_valid(jobs) and live._tick < live.LOOP_TICKS - 2:
		var state := "%d/%d %d %s blocked=%s" % [jobs.kind, jobs.completed, jobs.step, jobs.hp, jobs._blocked]
		if state != last:
			print("[TOUR] ", live._tick, " ", state, " kills=", GameState.total_kills)
			last = state
		if UpgradeDraft.has_draft(1) and UpgradeDraft.get_draft(1).get("from_job", false):
			bonus_ticks += 1
		active = active or (GameState.overdrive_left > 0 and BGM._pulse > .9)
		await _frames(1)
	_check("auto_finishes_three_jobs", is_instance_valid(jobs) and jobs.completed >= 3)
	_check("auto_bonus_choice", bonus_ticks >= live.READ_CARD_TICKS - 1 and bonus_ticks <= live.READ_CARD_TICKS + 1)
	_check("overdrive_raises_drums", active)

func _frames(count := 3) -> void:
	for i in count:
		await get_tree().physics_frame

func _press(code: Key) -> void:
	for pressed: bool in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.pressed = pressed
		get_viewport().push_input(key, true)

func _click(at: Vector2, pressed: bool) -> void:
	var button := InputEventMouseButton.new()
	button.button_index = MOUSE_BUTTON_LEFT
	button.pressed = pressed
	button.position = at
	get_viewport().push_input(button, true)

func _check(label: String, passed: bool) -> void:
	print("[LIVE_TEST] ", label, " pass=", passed)
	_passed += int(passed)
	_failed += int(not passed)
