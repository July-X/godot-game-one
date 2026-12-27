extends Node
## 从真正的标题页进入战斗，通过触摸、系统返回和死亡走完两种离场路径。
const TITLE := "res://scenes/ui/title_screen.tscn"
const MAIN := "res://scenes/main.tscn"
const History := preload("res://scripts/persistence/leaderboard.gd")
var _passed := 0
var _failed := 0
var _output := ""
var _file := ""

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and DisplayServer.get_name() != "headless":
		_output = args[0]
	_file = "user://scores-test-%d-%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
	_check("isolated_history", Leaderboard._file.is_empty() and FlightPaint._file.is_empty())
	_check_storage()
	Leaderboard.open_history(_file)
	Input.emulate_mouse_from_touch = true
	get_tree().current_scene = null
	get_tree().change_scene_to_file(TITLE)
	if await _scene(TITLE):
		await _abandon()
	if _failed == 0:
		await _finish()
	if _failed == 0:
		await _trial()
	if _failed == 0:
		await _leave_during_switch()
	if FileAccess.file_exists(_file):
		_check("remove_private_fixture", DirAccess.remove_absolute(_file) == OK)
	print("[FLIGHT_MENU] SUMMARY pass=%d failed=%d" % [_passed, _failed])
	await preload("res://tests/audio_drain.gd").finish(get_tree())
	get_tree().quit(int(_failed != 0))

func _check_storage() -> void:
	var board := History.new()
	board.open_history(_file)
	var points := [1310, 2450, 7250, 1080, 3840, 3200, 1680, 10240, 6700, 2560, 4990, 2450]
	for i in points.size():
		var total: int = points[i]
		var pilots := {1: 1740, 65312: total - 1740} if i in [2, 7, 9] else {1: total}
		board.add_entry(total, i + 2, pilots)
	var top := board.get_entries()
	_check("highest_ten_not_last_ten", top.map(func(e): return e.score) ==
		[10240, 7250, 6700, 4990, 3840, 3200, 2560, 2450, 2450, 1680])
	_check("ties_keep_order", top[7].level == 3 and top[8].level == 13 and board.add_entry(1680, 40) == 0)
	_check("one_record_per_team", top[0].players == {"1": 1740, "2": 8500})
	top[0].players["1"] = 0
	board.free()
	var reopened := History.new()
	reopened.open_history(_file)
	_check("disk_reload_including_ties", not reopened.save_error and reopened.get_entries().size() == 10
		and reopened.get_entries()[0].players["1"] == 1740 and reopened.get_entries()[7].level == 3)
	reopened.free()

func _abandon() -> void:
	var before := Leaderboard.get_entries()
	var title := get_tree().current_scene
	await _tap(title.get_node("Menu/BtnSingle"))
	var accepted: bool = not is_instance_valid(title) or title._departing
	_check("first_touch_starts_departure", accepted)
	# 固定帧回放会比后台预载跑得快。只在首击已受理且资源仍在读取时等真实时间。
	if accepted and GameState.launch.waiting_for(MAIN):
		var deadline := Time.get_ticks_msec() + 10_000
		while GameState.launch.waiting_for(MAIN) and Time.get_ticks_msec() < deadline:
			await get_tree().process_frame
	if not await _scene(MAIN):
		return
	var world = get_tree().current_scene
	_mobile(world)
	var hud = world._hud
	var menu = hud.menu
	var stick = world.get_node("MobileControls")
	var safe := get_viewport().get_visible_rect().grow_individual(-72, -26, -116, -58)
	hud._layout_in_safe_area(safe)
	hud.show_boss_status(120, 120, 20, 20, "第一阶段", "", false, false)
	await _frames(3)
	var toggle: Rect2 = menu.trigger.get_global_rect()
	_check("menu_avoids_status_and_pilot", safe.encloses(toggle) and not toggle.intersects(hud._local_pilot.get_global_rect())
		and not toggle.intersects(hud._boss_status_root.get_global_rect()))
	hud.hide_boss_status()
	GameState.add_score(99999)
	GameState.level_up()
	FlightPaint.earn()
	await _frames(5)
	# 平板的逻辑视口更高，固定的 540 像素可能正好点中第一张升级卡。
	var origin := safe.position + safe.size * Vector2(.15, .82)
	_check("stick_starts_below_cards", UpgradeDraft.has_draft(1) and hud._draft_panel.get_global_rect().end.y < origin.y)
	_touch(origin, 0, true)
	var drag := InputEventScreenDrag.new()
	drag.position = origin + Vector2(80, 0)
	get_viewport().push_input(drag, true)
	await _frames(2)
	_check("joystick_active", stick._move_touch_id == 0 and world._player._motion.touch_move.x > .5)
	await _capture("flight")
	await _tap(menu.trigger, 1)
	_check("second_finger_pauses", menu.shade.visible and get_tree().paused and not get_tree().quit_on_go_back
		and stick._move_touch_id == -1 and world._player._motion.touch_move.is_zero_approx())
	if not menu.shade.visible:
		return
	var left: float = UpgradeDraft.get_draft(1).left
	var at: Vector2 = world._player.position
	_touch(origin, 0, false)
	await _tap(hud._draft_card_buttons[0])
	await _frames(12)
	_check("pause_freezes_position_and_draft", world._player.position == at and UpgradeDraft.has_draft(1)
		and UpgradeDraft.get_draft(1).left == left)
	_check("safe_choices", safe.encloses(menu.panel.get_global_rect()) and not menu.home.get_global_rect().intersects(
		menu.resume.get_global_rect()) and menu.resume.has_focus())
	await _capture("pause")
	_system_back()
	await _frames(4)
	_check("cancel_resumes_no_drift", not get_tree().paused and not menu.shade.visible and world._player.position == at
		and UpgradeDraft.get_draft(1).left < left)
	_key(KEY_P)
	await _frames(2)
	await _tap(menu.resume)
	_check("resume_tap", not get_tree().paused and not menu.shade.visible)
	_system_back()
	await _frames(2)
	var button_at: Vector2 = menu.home.get_global_rect().get_center()
	_touch(button_at, 0, true)
	_touch(button_at, 0, false, true)
	await _frames(2)
	_check("canceled_exit_keeps_battle", is_instance_valid(world) and menu.shade.visible and get_tree().paused
		and menu.home.text == "结束本局")
	if not is_instance_valid(world):
		return
	await _tap(menu.home)
	_check("confirm_end_defaults_to_cancel", menu.home.text == "结束并返回主界面"
		and menu.resume.has_focus() and menu.resume.get_global_rect().has_point(button_at)
		and get_tree().paused and Leaderboard.get_entries() == before)
	await _capture("confirm")
	_touch(button_at, 0, true)
	_touch(button_at, 0, false)
	await _frames(3)
	_check("double_tap_same_spot_is_safe", menu.shade.visible and menu.home.text == "结束本局"
		and get_tree().paused and not menu.departing)
	_key(KEY_RIGHT)
	_key(KEY_ENTER)
	await _frames(2)
	_check("keyboard_asks_before_leaving", menu.resume.text == "取消" and menu.resume.has_focus())
	_system_back()
	await _frames(2)
	_check("back_cancels_only_confirmation", menu.shade.visible and menu.resume.text == "继续战斗"
		and get_tree().paused and world._player.position == at)
	await _tap(menu.home)
	await _tap(menu.home)
	if not await _scene(TITLE):
		return
	_check("leave_ignores_high_score_keeps_cargo", Leaderboard.get_entries() == before and FlightPaint.station.cores == 1
		and FlightPaint.unlocked == 1 and not GameState.game_running and not UpgradeDraft.has_draft(1))
	_check("title_restores_input", not get_tree().paused and get_tree().quit_on_go_back
		and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and not NetworkManager.is_online())

func _finish() -> void:
	var title := get_tree().current_scene
	await _capture("title")
	await _tap(title.get_node("Menu/BtnSingle"))
	if not await _scene(MAIN):
		return
	var world = get_tree().current_scene
	_mobile(world)
	var hud = world._hud
	_check("launch_clean_after_exit", GameState.game_running and GameState.score == 0 and GameState.level == 1)
	GameState.add_score(5170)
	world._player.force_kill()
	await _frames(5)
	var ranked := Leaderboard.get_entries()
	_check("real_death_ranked_once", ranked.size() == 10 and ranked[3].score == 5170 and ranked.back().score == 2450)
	hud._on_game_over(5170, 1)
	_check("duplicate_end_ignored", ranked == Leaderboard.get_entries())
	var panel: Rect2 = hud._game_over_panel.get_global_rect()
	_check("ten_rows_and_three_actions_fit", hud._perm_leaderboard_entries.get_child_count() == 11
		and hud._safe_rect.encloses(panel) and panel.encloses(hud._perm_leaderboard_entries.get_global_rect())
		and panel.encloses(hud._home_button.get_global_rect()) and not hud._home_button.get_global_rect().intersects(
			hud._outpost_button.get_global_rect()) and not hud.menu.trigger.visible)
	await _capture("result")
	await _tap(hud._home_button)
	if not await _scene(TITLE):
		return
	Leaderboard.open_history(_file)
	_check("result_survives_reload", ranked == Leaderboard.get_entries())
	title = get_tree().current_scene
	await _tap(title.get_node("Menu/BtnScores"))
	var board: Control = title.get_node("Scores")
	_check("same_front_ten", board.visible and board.get_node("Panel/Content/Table").get_child_count() == 11
		and get_viewport().get_visible_rect().encloses(board.get_global_rect()))
	await _capture("history")
	await _tap(board.get_node("Back"))
	_check("history_returns_to_title", title.get_node("Menu").visible and get_tree().quit_on_go_back)
	var bytes := FileAccess.get_file_as_bytes(_file)
	var invalid := ConfigFile.new()
	invalid.set_value("scores", "version", 1)
	invalid.set_value("scores", "entries", [{"score": "invalid"}])
	_check("invalid_fixture_written", not bytes.is_empty() and invalid.save(_file) == OK)
	var original := FileAccess.get_file_as_bytes(_file)
	var isolated := History.new()
	isolated.open_history(_file)
	isolated.add_entry(4000, 9)
	_check("unreadable_file_untouched", isolated.save_error and FileAccess.get_file_as_bytes(_file) == original)
	isolated.free()

func _trial() -> void:
	var records := Leaderboard.get_entries()
	var path := "res://scenes/first_card_trial_a.tscn"
	get_tree().change_scene_to_file(path)
	if not await _scene(path):
		return
	var trial = get_tree().current_scene
	GameState.add_score(88888)
	trial._on_player_died()
	await _frames(3)
	_check("trial_does_not_rank", records == Leaderboard.get_entries())
	_system_back()
	await _scene(TITLE)

func _leave_during_switch() -> void:
	var records := Leaderboard.get_entries()
	get_tree().change_scene_to_file(MAIN)
	if not await _scene(MAIN):
		return
	var previous := get_tree().current_scene
	previous._fallback_to_single_player("队友已退出")
	await _frames(3)
	_system_back()
	if not await _scene(TITLE):
		return
	var rift := "res://scenes/rift_route_trial.tscn"
	get_tree().change_scene_to_file(rift)
	if not await _scene(rift):
		return
	var next := get_tree().current_scene
	# 跨过上一局的切换时刻，且新航道必须仍是同一个实例。
	await get_tree().create_timer(next.MODE_SWITCH_PROMPT_HOLD_SECONDS + .2).timeout
	var uninterrupted := not is_instance_valid(previous) and is_instance_valid(next) \
		and get_tree().current_scene == next and GameState.game_running
	_check("last_departure_does_not_replace_new_round", uninterrupted)
	if not uninterrupted:
		return
	# 裂隙航道也走相同等待，但到时回标题，不能意外切成普通单人战场。
	next._fallback_to_single_player("联机已断开")
	await get_tree().create_timer(next.MODE_SWITCH_PROMPT_HOLD_SECONDS - .3).timeout
	_check("rift_holds_switch_notice", is_instance_valid(next) and get_tree().current_scene == next)
	await get_tree().create_timer(.4).timeout
	if await _scene(TITLE):
		_check("rift_fallback_keeps_history", records == Leaderboard.get_entries())

func _mobile(world: Node) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	world.capture_mouse_on_entry = false
	if not world.has_node("MobileControls"):
		world._spawn_mobile_controls()
		world.get_node("MobileControls").move_input.connect(world._player._motion.handle_mobile_move)
		world._player._motion.mobile_mode = true
		world._hud._layout_battle_hud()
		world._hud._update_platform_hints()

func _scene(path: String) -> bool:
	for i in 50:
		var scene := get_tree().current_scene
		if scene and scene.scene_file_path == path and scene.is_node_ready():
			await _frames(5)
			_check("entered_" + path.get_file(), true)
			return true
		await _frames(1)
	_check("entered_" + path.get_file(), false)
	return false

func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	get_viewport().push_input(event, true)

func _system_back() -> void:
	get_tree().root.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	get_tree().root.go_back_requested.emit()

func _tap(button: Control, index := 0) -> void:
	var at := button.get_global_rect().get_center()
	_touch(at, index, true)
	await _frames(1)
	_touch(at, index, false)
	await _frames(4)

func _touch(at: Vector2, index: int, pressed: bool, canceled := false) -> void:
	var touch := InputEventScreenTouch.new()
	touch.position = get_viewport().get_final_transform() * at
	touch.index = index
	touch.pressed = pressed
	touch.canceled = canceled
	Input.parse_input_event(touch)
	Input.flush_buffered_events()

func _capture(label: String) -> void:
	if not _output.is_empty():
		await RenderingServer.frame_post_draw
		var path := _output.path_join(label + ".png")
		_check("capture_" + label, get_viewport().get_texture().get_image().save_png(path) == OK)

func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame

func _check(label: String, ok: bool) -> void:
	_passed += int(ok)
	_failed += int(not ok)
	print("[FLIGHT_MENU] ", label, " pass=", ok)
