extends "res://tests/lobby_start_probe.gd"
## 两个真实大厅与战场。只向移动摇杆推触摸，击毁、锁扣、接人都由房主碰撞产生。
const Trial := preload("res://scripts/battle/trials/escort_trial.gd")
const Pod := preload("res://scripts/battle/trials/escort_pod.gd")
const Ship := preload("res://scripts/battle/enemies/enemy.gd")
const STICK := Vector2(138, 558)
const Radio := preload("res://tests/radio_stream.gd")
var _radio: Radio
const TITLE := "res://scenes/ui/title_screen.tscn"
const TIMEOUTS := {
	"timeout-locked": "还剩 2 把锁",
	"timeout-left": "只剩左边的锁",
	"timeout-right": "只剩右边的锁",
	"timeout": "双锁已开，还需进圈接人",
	"timeout-cover": "双锁已开，还需进圈接人",
	"timeout-retry": "双锁已开，还需进圈接人",
}
var _mode: String
var _host: bool
var _folder: String
var _barrier: String
var _trial: Trial
var _pod: Pod
var _pilot: Player
var _stick
var _before: Array
var _frames := {}
var _shots_seen := 0
var _contacts := 0
var _wire := 0
var _slot := 0
var _lost_ack := false
var _recording := false
var _first_button := Vector2.INF

func _run() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	if args.size() < 6:
		push_error("用 python3 tests/run_escort_probe.py 启动双端")
		get_tree().quit(1)
		return
	_host = args[0] == "host"
	_mode = args[1]
	_folder = args[3]
	_barrier = args[5]
	if args.has("radio"):
		_radio = Radio.new()
		_radio.port = 26729
		NetworkManager.radio = _radio
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	get_window().content_scale_size = Vector2i(1600 if args[2] == "wide" else 960, 720)
	if not FlightPaint._file.is_empty() or not Leaderboard._file.is_empty():
		push_error("拒绝打开正式档案")
		get_tree().quit(1)
		return
	_before = _profile()
	if await _enter() and await _attach(0):
		if _mode == "exit":
			await _leave()
		elif _mode == "link-timeout":
			await _lost_partner()
		elif _mode == "retry-in-flight":
			await _retry()
		else:
			await _fly(_mode)
			if _mode in ["retry", "timeout-retry"] and is_instance_valid(_trial):
				await _retry()
				if _mode == "timeout-retry" and is_instance_valid(_trial) and _trial.finished:
					await _retry("split")
			elif _mode.begins_with("leave-") and is_instance_valid(_trial):
				await _leave_review()
	_check("profile_unchanged", _before == _profile())
	_finish_probe()

func _profile() -> Array:
	return [FlightPaint.station.cargo(), FlightPaint.selected, FlightPaint.unlocked, Leaderboard.get_entries()]

func _enter() -> bool:
	get_tree().current_scene = null
	get_tree().change_scene_to_file(TITLE)
	await get_tree().scene_changed
	var title := get_tree().current_scene
	var wrong := _mode.begins_with("wrong-")
	if not _host and _mode == "wrong-mode":
		title.get_node("Menu/BtnMultiplayer").pressed.emit()
	else:
		title.get_node("Menu/BtnTrials").pressed.emit()
		title.get_node("TrialHub/BtnRiftRoute").pressed.emit()
		var other := not _host and _mode == "wrong-dual"
		var button := title.get_node("RiftChoices/DualIntercept" if other else "RiftChoices/Escort") as Button
		_check("title_entry", button.is_visible_in_tree() and button.get_node("RouteNumber").text == ("06" if other else "07"))
		button.pressed.emit()
	await get_tree().scene_changed
	var lobby := get_tree().current_scene
	_check("lobby", lobby.scene_file_path == LOBBY)
	if _host:
		lobby._btn_be_host.pressed.emit()
		if _radio:
			_check("radio_listener", _radio.listener.is_listening() and lobby._reveal.visible)
		else:
			_check("named_room", NetworkManager.is_online() and NetworkDiscovery._room_name == RouteRules.ESCORT)
			NetworkDiscovery.stop_all()
		print("[ESCORT] host_ready")
	else:
		lobby._btn_be_client.pressed.emit()
		_check("filter_other_room", not lobby._room_matches_mode({"name": RouteRules.ESCORT if wrong else RouteRules.DUAL_INTERCEPT}))
		if _radio:
			_check("paired_tablet", lobby._host_buttons.has("paired"))
			lobby._host_buttons["paired"].pressed.emit()
		elif wrong:
			lobby._deferred_join_host("127.0.0.1", NetworkManager.DEFAULT_PORT)
		else:
			HarmonyBridge.report_discovered_host(RouteRules.ESCORT, "127.0.0.1", NetworkManager.DEFAULT_PORT)
			var key := "127.0.0.1:%d" % NetworkManager.DEFAULT_PORT
			_check("listed", lobby._host_buttons.has(key))
			lobby._host_buttons[key].pressed.emit()
	if wrong:
		var rejected := await _wait_until(func():
			return "请确认双方" in lobby._lbl_host_status.text if _host else "无法一起开局" in lobby._lbl_scan_hint.text, 6)
		_check("reject_other_identity", rejected and lobby._compatible_peer == 0 and get_tree().current_scene == lobby)
		if _host:
			lobby._btn_rift.pressed.emit()
			await get_tree().create_timer(.4).timeout
			_check("no_forced_start", get_tree().current_scene == lobby)
		return false
	if _host:
		var ready := await _wait_until(func(): return not lobby._btn_rift.disabled, 8)
		_check("paired_mode_only", ready and not lobby._btn_start.visible and not lobby._rift_rule.visible)
		if not ready:
			return false
		lobby._btn_rift.pressed.emit()
	else:
		var preview := await _wait_until(func(): return lobby._confirm_rift_rule.visible, 7.0)
		_check("confirm_escort", preview and lobby._lbl_join_status.text == RouteRules.ESCORT)
		if not preview:
			return false
		lobby._confirm_rift_rule.pressed.emit()
	return true

func _attach(old: int) -> bool:
	var ready := await _wait_until(func():
		var scene := get_tree().current_scene as Trial
		return (is_instance_valid(scene) and scene._player_entry_ready and scene._players.size() == 2
			and scene.pod._serial == 1 and GameState.get_sync_round() > old), 9.0)
	_check("both_pilots_ready", ready)
	if not ready:
		return false
	_trial = get_tree().current_scene
	_pod = _trial.pod
	_wire = NetworkManager.recovery.guest_wire
	_slot = NetworkManager.recovery.guest_slot
	if _radio:
		_check("offline_bluetooth_peer", multiplayer.multiplayer_peer is NetworkManager.BluetoothPeer
			and _slot == 2 and not NetworkDiscovery._is_listening and not NetworkDiscovery._is_hosting)
	_pilot = _trial._players[NetworkManager.local_player_id()]
	if _host and _mode == "timeout":
		# 仅记录出生点自动射击的实际接触，区分去程和反弹，不替房主修改耐久。
		for index in 2:
			_pod._sensors[index].area_entered.connect(_observe_lock.bind(index))
	_check("start_clean", _pod.fired == 0 and _pod.collector == 0 and _pod.hp == Vector2i(8, 8)
		and _pod.left > 14 and not _trial.finished and GameState.score == 0)
	_check("hud_07", "航线 07" in _trial._hud._score_label.text and _trial.get_node("TrialUI/Options/Buttons/Retry").visible == _host)
	_check("no_formal_growth", not GameState.normal_growth_enabled and not UpgradeDraft.has_draft(_pilot.peer_id))
	_trial._spawn_mobile_controls()
	_stick = _trial.get_node("MobileControls")
	_trial._hud._layout_battle_hud()
	_trial._hud._update_platform_hints()
	_pilot._motion.mobile_mode = true
	_stick.move_input.connect(_pilot._motion.handle_mobile_move)
	_shots_seen = 0
	_contacts = 0
	_trial.child_entered_tree.connect(_seen)
	if not _host and _mode == "unseen":
		# 在通常的确认回调前模拟丢失预警确认，房主照实等待。
		if DisplayServer.get_name() == "headless":
			get_tree().process_frame.connect(_drop_warning_ack)
		else:
			RenderingServer.frame_post_draw.connect(_drop_warning_ack)
	_touch()
	_check("stick_captured", _stick._move_touch_id == 2)
	return true

func _drop_warning_ack() -> void:
	if is_instance_valid(_trial) and not _trial._pending_enemy_warning_acks.is_empty():
		_trial._pending_enemy_warning_acks.clear()
		_lost_ack = true

func _seen(item: Node) -> void:
	if item is Bullet and _trial._lan_frozen_frame < 0:
		_count_shot.call_deferred(item.get_instance_id())

func _count_shot(id: int) -> void:
	var item := instance_from_id(id) as Bullet
	if is_instance_valid(item) and item.ordinary_enemy_round > 0:
		_shots_seen += 1
		if _host and not item.body_entered.is_connected(_observe_hit):
			item.body_entered.connect(_observe_hit)
		if _shots_seen in [1, 4]:
			print("[ESCORT] salvo at ", _elapsed(), " pos=", item.global_position)

func _observe_hit(body: Node2D) -> void:
	if body is Player:
		_contacts += 1

func _observe_lock(shot: Area2D, index: int) -> void:
	if shot is Bullet and shot.is_in_group("player_bullets"):
		print("[ESCORT] lock=", index, " bounced=", shot._has_bounced, " remaining=", _pod.hp[index])

func _elapsed() -> float:
	return Pod.DURATIONS[Pod.Job.POD] - _pod.left

func _touch() -> void:
	var e := InputEventScreenTouch.new()
	e.index = 2
	e.position = STICK
	e.pressed = true
	get_viewport().push_input(e, true)

func _drag(direction: Vector2) -> void:
	if _stick._move_touch_id < 0:
		_touch()
	var e := InputEventScreenDrag.new()
	e.index = 2
	e.position = STICK + direction.limit_length(.97) * _stick.joystick_radius
	get_viewport().push_input(e, true)

func _seek(at: Vector2, amount := .92) -> void:
	var offset := at - _pilot.global_position
	_drag((offset / 36.0).limit_length(amount))

func _lock_and_collect(allow := true) -> void:
	if _pod.collector:
		_drag(Vector2.ZERO)
	elif _pod.hp != Vector2i.ZERO:
		var first := 0 if _host else 1
		var lock: int = first if _pod.hp[first] > 0 else 1 - first
		_seek(_pod.point(lock), .34)
	elif allow:
		_seek(_pod.point(2))
	else:
		_drag(Vector2.ZERO)

func _steer(mode: String, t: float) -> void:
	match mode:
		"timeout", "timeout-retry", "wipe":
			return
		"timeout-locked", "timeout-left", "timeout-right":
			# 直飞会在锁摆到最外侧时击中。持续朝场外飞，让这一侧的锁留下。
			if mode == "timeout-locked" or _host == (mode == "timeout-left"):
				_drag(Vector2.LEFT if _host else Vector2.RIGHT)
			return
		"group":
			# 一直挤在中央，两人按同一顺序集火，不去左翼。
			if t < 1.6:
				_seek(Vector2(640 + (-14 if _host else 14), 560))
			elif _pod.hp != Vector2i.ZERO:
				_seek(_pod.point(1 if _pod.hp.y > 0 else 0), .34)
			elif not _pod.collector:
				_seek(_pod.point(2))
			else:
				_drag(Vector2.ZERO)
			return
		"bypass", "rejoin-aim", "rejoin-flight", "downed", "rescue-aim", "rescue-flight", "unseen":
			# 在斜向弹逼近左舷前向中路让开。横弹越过舱位后从右下接人。
			if t < 3.45:
				_drag(Vector2.ZERO)
			elif t < 6.0:
				_seek(Vector2(605, 505) if _host else Vector2(963, 368))
			elif not _host:
				_lock_and_collect()
			else:
				_drag(Vector2.ZERO)
			return
		"rejoin-pickup", "rush":
			if not _host:
				_lock_and_collect()
			elif mode == "rejoin-pickup" and t >= 2.5 and _pod.collector:
				_seek(Trial.SENTRY_AT, .4)
			return
	var intercept := _host != (mode == "swap")
	if intercept:
		if mode == "late":
			if _pod.fired == 0:
				# 避开直射和反弹路线。首翼离膛才转向，即使主炮刚开过火，也有时间让下一轮飞到。
				_seek(Trial.SENTRY_AT + Vector2(8, 58))
			else:
				_seek(Trial.SENTRY_AT, .25)
		elif t >= 2.18 and _pod.cover == Pod.Cover.LIVE:
			_seek(Trial.SENTRY_AT, .42)
		else:
			_drag(Vector2.ZERO)
	elif mode == "timeout-cover" and _pod.hp == Vector2i.ZERO:
		_drag(Vector2.DOWN)
	else:
		_lock_and_collect(t > 4.2)

## 只协调压测动作。两端都量过停表后，才允许断线或击落第二架飞机。
func _both_observed(stage := "held") -> void:
	var prefix := _barrier + "." + stage
	var flag := FileAccess.open(prefix + (".host" if _host else ".client"), FileAccess.WRITE)
	if not flag:
		_check("write_probe_marker", false)
		return
	flag.close()
	var other := prefix + (".client" if _host else ".host")
	_check("both_observed", await _wait_until(func(): return FileAccess.file_exists(other), 3.0))

func _reconnect(when: String) -> void:
	var match_id := GameState.get_sync_round()
	var session := _radio.session if _radio else 0
	# 让首翼飞过几帧再断开，区分停在炮口和恢复了加速进度。
	if when == "rejoin-flight" and not _host:
		await get_tree().create_timer(.055).timeout
	var heard := _pod.fired
	var crew := _pod.collector
	var report := _trial._result.text
	if not _host:
		NetworkManager.recovery.set_background(true)
	var held := await _wait_until(func(): return get_tree().paused and _trial._lan_frozen_frame >= 0, 2.0)
	_check(when + "_held", held)
	if _host and held:
		_check("retry_locked_during_recovery", _trial.get_node("TrialUI/Options/Buttons/Retry").disabled)
		_trial._restart()
	var left := _pod.left
	await get_tree().create_timer(.15, true).timeout
	_check(when + "_no_progress_in_background", get_tree().paused and _pod.left == left and _pod.fired == heard)
	await _both_observed()
	if not _host:
		# 擦除加入端的结算显示，强制用网络快照恢复。已接应标记保持原值以查重。
		if when == "rejoin-result":
			_trial.finished = false
			_trial._outcome = ""
			_trial._result.hide()
			_trial._result.text = ""
			_pod.hp = Vector2i(8, 8)
		NetworkManager.drop_lan_transport()
		NetworkManager.recovery.set_background(false)
	var resumed := await _wait_until(func():
		var new_wire: int = NetworkManager.recovery.guest_wire
		var reopened: bool = _radio.session > session if _radio else new_wire != _wire
		return new_wire > 1 and reopened and not get_tree().paused and NetworkManager.recovery.deadline == 0, 10.0)
	_check(when + "_same_slots_and_round", resumed and get_tree().current_scene == _trial
		and _slot == NetworkManager.recovery.guest_slot and GameState.get_sync_round() == match_id)
	_check(when + "_same_mission", is_instance_valid(_pod) and _pod.collector == crew and _pod.fired == heard
		and absf(_pod.left - left) < .24)
	if not resumed or not is_instance_valid(_trial):
		return
	if _host:
		_check("retry_restored_after_recovery", not _trial.get_node("TrialUI/Options/Buttons/Retry").disabled)
	if when == "rejoin-flight":
		var in_air := get_tree().get_nodes_in_group("enemy_bullets")
		var accurate := in_air.size() == 3
		for shot: Bullet in in_air:
			var travel := Bullet.launch_travel_time(shot._launch_age)
			var predicted := Trial.SENTRY_AT + shot._direction * (20.0 + travel * Ship.SPEED_SLOW)
			var deviation := predicted.distance_to(shot.global_position)
			print("[ESCORT] resume position=", shot.global_position, " age=", shot._launch_age, " error=", deviation)
			accurate = accurate and shot.ordinary_enemy_round == match_id and deviation < .01 \
				and shot._launch_age > 0 and shot._speed == Ship.SPEED_SLOW
		_check("three_live_bullets_restored", accurate)
	if when == "rejoin-result":
		_check("visible_unchanged_review", _trial.finished and _trial._result.visible and _trial._result.text == report)
		_trial._rpc_review(match_id, "重复", _pod.checkpoint())
		_check("no_duplicate_report", _trial._result.text == report and _before == _profile())
	else:
		_touch()

func _lost_partner() -> void:
	await _both_observed("in_flight")
	NetworkManager.recovery.set_background(true)
	await _both_observed()
	var deadline: int = NetworkManager.recovery.deadline
	NetworkManager.drop_lan_transport()
	if _host:
		await _wait_until(func(): return Time.get_ticks_msec() > deadline + 300, 22)
		_check("held_until_foreground", get_tree().paused and not _trial.finished)
	NetworkManager.recovery.set_background(false)
	var returned := await _wait_until(func():
		var scene := get_tree().current_scene
		return is_instance_valid(scene) and scene.scene_file_path == TITLE, 23)
	_check("real_timeout_returns_home", returned and Time.get_ticks_msec() >= deadline
		and not get_tree().paused and not NetworkManager.is_online() and not GameState.flight.is_trial())

func _leave() -> void:
	if not _host:
		await get_tree().create_timer(.35).timeout
		_trial.get_node("TrialUI/Options/Buttons/Back").pressed.emit()
	var back := await _wait_until(func():
		var scene := get_tree().current_scene
		return is_instance_valid(scene) and scene.scene_file_path == TITLE, 4.5)
	_check("leaving_returns_both_to_title", back and not NetworkManager.is_online() and not GameState.flight.is_trial())

func _rescue_drill(wipe: bool) -> void:
	if _host:
		_trial._players[_slot].force_kill()
	var called := await _wait_until(func(): return GameState.rescue_peer_id == _slot, 1.8)
	_check("partner_first", called)
	await get_tree().create_timer(.12).timeout
	var held := _pod.left
	var locks := _pod.hp
	var sentry: Ship = _trial._entities.values().front()
	var charge_age: float = sentry._ordinary_visual._age
	_capture("downed")
	await get_tree().create_timer(.65).timeout
	_check("timer_and_locks_held", is_equal_approx(held, _pod.left) and _pod.hp == locks
		and not _pod.visible and not _pod._strip.visible and _trial._hud._downed_label.visible)
	if _mode == "rescue-aim":
		_check("preparation_reset", sentry.attack_phase == Ship.AttackPhase.FLIGHT and _pod.fired == 0)
	elif _mode == "rescue-flight":
		_check("second_wing_held", _pod.fired == 3 and sentry.attack_phase == Ship.AttackPhase.FOLLOW_THROUGH
			and charge_age == sentry._ordinary_visual._age)
	await _both_observed()
	if wipe:
		if _host:
			_trial._players[1].force_kill()
		_check("team_wipe", await _wait_until(func(): return _trial.finished, 2))
		return
	if _host:
		var until := Time.get_ticks_msec() + 3800
		while GameState.rescue_peer_id > 0 and Time.get_ticks_msec() < until:
			_seek(GameState.rescue_position)
			await get_tree().physics_frame
		_drag(Vector2.ZERO)
	var revived := await _wait_until(func(): return GameState.rescue_peer_id == 0, 4.5)
	_check("actual_revive", revived and GameState.rescues_left == GameState.RESCUE_LIMIT - 1)
	if not _host:
		_touch()

func _finger(at: Vector2, down: bool, cancelled := false) -> void:
	# 首指仍在摇杆上。直接发送另一指，不能让鼠标模拟替第二指完成点击。
	var event := InputEventScreenTouch.new()
	event.index = 4
	event.pressed = down
	event.canceled = cancelled
	event.position = at
	get_viewport().push_input(event, true)

func _leave_review() -> void:
	var report := _trial._result.text
	var retry_at: Vector2 = _trial._options.get_node("Buttons/Retry").get_global_rect().get_center()
	if _host and _mode == "leave-pressed":
		_finger(retry_at, true)
		_check("holding_retry", _trial._hud.menu._touch == 4)
	await _both_observed("leaving")
	if _host == (_mode == "leave-host"):
		var at: Vector2 = _trial._options.get_node("Buttons/Back").get_global_rect().get_center()
		_finger(at, true)
		_finger(at, false)
	else:
		var alone := await _wait_until(func(): return not NetworkManager.is_online(), 4)
		_check("keep_report_after_departure", alone and is_instance_valid(_trial) and _trial.finished
			and _trial._result.text == report and not _trial._options.get_node("Buttons/Retry").visible)
		if not alone or not is_instance_valid(_trial):
			return
		var note := _trial._options.get_node_or_null("Buttons/RetryHint") as Label
		_check("no_false_wait", note != null and note.visible and note.text == "搭档已离开")
		_check("back_stays_in_app", not get_tree().quit_on_go_back)
		if get_tree().quit_on_go_back:
			return
		await get_tree().process_frame
		_capture("departure")
		await get_tree().process_frame
		if _mode == "leave-pressed":
			_finger(retry_at, false)
			var at: Vector2 = _trial._options.get_node("Buttons/Back").get_global_rect().get_center()
			_finger(at, true)
			_finger(at, false)
		else:
			get_tree().root.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)
			get_tree().root.go_back_requested.emit()
	var home := await _wait_until(func():
		var scene := get_tree().current_scene
		return is_instance_valid(scene) and scene.scene_file_path == TITLE, 5)
	_check("both_home_after_review", home and not NetworkManager.is_online() and get_tree().quit_on_go_back
		and not GameState.flight.is_trial() and _profile() == _before)

func _retry(next := "swap") -> void:
	var old := GameState.get_sync_round()
	var report := _pod.checkpoint()
	var button := _trial._options.get_node("Buttons/Retry") as Button
	await _both_observed("retry%d" % old)
	if _host:
		var at := button.get_global_rect().get_center()
		_finger(at, true)
		_finger(at, false, true)
		_finger(at, true)
		_finger(at - Vector2(0, 64), false)
	else:
		_trial._restart()
	await get_tree().process_frame
	await get_tree().process_frame
	_check("cancel_slide_and_guest_cannot_restart", GameState.get_sync_round() == old
		and is_instance_valid(_trial) and get_tree().current_scene == _trial)
	if not is_instance_valid(_trial):
		return
	await _both_observed("cancel%d" % old)
	if _host:
		_check("second_finger_while_steering", _trial.finished or _stick._move_touch_id == 2)
		var at := button.get_global_rect().get_center()
		_finger(at, true)
		_finger(at, false)
		# 两次极快点击都可能在换场前到达。
		_finger(at, true)
		_finger(at, false)
	if not await _attach(old):
		return
	_check("one_new_round", GameState.get_sync_round() == old + 1)
	_trial._rpc_review(old, "上局", report)
	_pod._receive(old, report)
	_check("old_result_and_jobs_discarded", not _trial.finished and not _trial._result.visible
		and _pod.cover == Pod.Cover.INBOUND and _pod.collector == 0 and _pod.fired == 0)
	await _fly(next)

func _fly(mode: String) -> void:
	var rescue := mode in ["downed", "wipe", "rescue-aim", "rescue-flight"]
	var limit := Time.get_ticks_msec() + 23000
	var old := ""
	var triggered := false
	var min_distance := INF
	var saw_airborne := false
	var facing_checked := false
	var untouched := true
	var previous := {}
	while Time.get_ticks_msec() < limit and is_instance_valid(_trial) and not _trial.finished:
		await get_tree().physics_frame
		if not is_instance_valid(_trial) or _trial.finished:
			break
		if GameState.rescue_peer_id > 0 and not _host and not triggered and rescue:
			triggered = true
			await _rescue_drill(mode == "wipe")
			continue
		if get_tree().paused and _host and not triggered and mode.begins_with("rejoin-"):
			triggered = true
			await _reconnect(mode)
			continue
		if get_tree().paused or not is_instance_valid(_pilot) or _pilot.is_downed:
			continue
		var t := _elapsed()
		if mode in ["bypass", "group", "rush", "split", "swap"]:
			for id in [1, _slot]:
				var guard := GameState.get_shield_layers(id)
				if guard < int(previous.get(id, 0)) or GameState.get_current_health(id) < GameState.START_HEALTH:
					untouched = false
				previous[id] = guard
		if not triggered:
			if _host and ((mode in ["downed", "wipe"] and t >= 2.1)
					or (mode == "rescue-aim" and t >= 3.47) or (mode == "rescue-flight" and _pod.fired == 3)):
				triggered = true
				await _rescue_drill(mode == "wipe")
				continue
			if ((mode == "rejoin-aim" and t >= 3.47) or (mode == "rejoin-flight" and _pod.fired == 3)
					or (mode == "rejoin-pickup" and _pod.collector > 0)):
				triggered = true
				await _reconnect(mode)
				continue
		if _pod.cuts() == 3 and get_tree().get_nodes_in_group("enemy_bullets").size() == 3:
			saw_airborne = true
		if mode == "group" and t > 1.4 and t < 3.5:
			var p1: Node2D = _trial._players[1]
			min_distance = minf(min_distance, p1.global_position.distance_to(_trial._players[_slot].global_position))
			if not facing_checked and t > 2.0 and _pod.cover == Pod.Cover.LIVE and not _trial._entities.is_empty():
				var ship: Ship = _trial._entities.values().front()
				var across := Trial.SENTRY_AT.direction_to(Trial.CROSSING_AT)
				var port := Vector2.LEFT.rotated(ship.global_rotation)
				print("[ESCORT] first mount=", port, " expected=", across)
				facing_checked = ship.attack_phase == Ship.AttackPhase.FLIGHT
				_check("side_faces_pod_at_spawn", port.dot(across) > .9999)
				_capture("sentry")
		var key := str([_pod.hp, _pod.cover, _pod.fired, _pod.collector])
		if key != old:
			print("[ESCORT] state ", key, " t=", t, " at=", _pilot.global_position)
			old = key
		_steer(mode, t)
		if t >= .68 and t < 1.0:
			_capture("arrival")
		if t >= 3.54 and t < 3.8:
			_capture("warning")
		if _pod.fired >= 3 and t > 4.1:
			_capture("flight")
	var ended := is_instance_valid(_trial) and _trial.finished
	_check("trial_ended", ended)
	if not ended:
		return
	await get_tree().process_frame
	await get_tree().process_frame
	_capture("review")
	var cut_all := mode.begins_with("leave-") or mode in ["split", "swap", "retry", "rejoin-pickup", "rejoin-result", "timeout-cover"]
	var cuts := 6 if cut_all else (3 if mode == "late" else 0)
	var pickup := mode != "wipe" and not TIMEOUTS.has(mode)
	var fired := 0 if mode in ["wipe", "unseen"] else 6 - cuts
	if rescue or mode in ["rejoin-aim", "rejoin-flight", "rejoin-pickup"]:
		_check("event_exercised", triggered)
	if mode == "unseen":
		_check("no_false_cut", (_host or _lost_ack) and _pod.cover == Pod.Cover.CANCELLED
			and _pod.interceptor == 0 and "预警取消" in _trial._result.text)
	if mode in ["rejoin-result", "timeout-left"]:
		await _reconnect("rejoin-result")
	if mode == "late":
		_check("first_wing_survives_interception", saw_airborne)
	if mode == "group":
		_check("actually_grouped", min_distance < 45)
		_check("sentry_visible_before_warning", facing_checked)
		if _host:
			_check("waiting_in_fire_lane", _contacts > 0)
	if mode in ["bypass", "group", "rush", "split", "swap"]:
		print("[ESCORT] untouched=", untouched, " contacts=", _contacts, " at=", _pilot.global_position)
	if mode == "rush":
		_check("no_accidental_cut", _pod.collector == _slot and _pod.interceptor == 0)
	if mode == "bypass":
		_check("bypass_no_hull_or_shield_loss", untouched and _contacts == 0)
	if mode == "rejoin-pickup":
		_check("no_double_credit", _pod.collector == _slot and _pod.step == 1 and _pod.rescued == 0
			and _pod.completed == 0 and _pod._reward == Pod.Reward.NONE)
	_check("expected_shots", _pod.cuts() == cuts and _pod.fired == fired)
	_check("both_see_actual_bullets", _shots_seen == _pod.fired)
	_check("collection", (_pod.collector > 0) == pickup)
	_check("no_score", not _trial._hud._player_scores_label.visible and _trial._hud._score_label.text == "航线 07"
		and GameState.score == 0 and GameState.total_kills == 0 and _before == _profile())
	_check("no_input_after_result", not GameState.game_running and _stick._move_touch_id < 0)
	_check("visible_review", _trial._result.visible and _trial._result.text.get_slice_count("\n") == 2 and "截断" in _trial._result.text)
	if TIMEOUTS.has(mode):
		_check("actual_locks", (_pod.hp.x > 0) == (mode in ["timeout-locked", "timeout-left"])
			and (_pod.hp.y > 0) == (mode in ["timeout-locked", "timeout-right"]))
		var fire := "P1 截断 6 发 · 已发 0 发" if mode == "timeout-cover" else "未截断 · 已发 6 发"
		_check("next_step_on_timeout", _trial._result.text == "时间到 · %s\n%s" % [TIMEOUTS[mode], fire])
	else:
		_check("no_timeout_hint_on_other_outcome", "乘员" in _trial._result.text and not "时间到" in _trial._result.text)
	var hint := _trial._options.get_node_or_null("Buttons/RetryHint") as Label
	var button := _trial._options.get_node("Buttons/Retry") as Button
	_check("clear_retry_role", hint != null and hint.visible != _host and button.visible == _host
		and not button.disabled and (_host or hint.text == "等待房主重试"))
	if _host:
		var xy := button.get_global_rect().get_center()
		if _first_button == Vector2.INF:
			_first_button = xy
		_check("same_retry_position", xy.distance_to(_first_button) <= 1.0)
	var backing := _trial._result.get_theme_stylebox("normal") as StyleBoxFlat
	_check("review_readable_over_ship", backing != null and backing.bg_color.a >= .9
		and not _trial._result.get_global_rect().intersects(_trial._options.get_node("Buttons").get_global_rect()))
	var display := _trial._options.get_global_rect()
	_check("touch_controls_clear", get_viewport().get_visible_rect().encloses(display)
		and not display.intersects(_trial._hud._skill_bar.get_global_rect()))
	if mode in ["split", "swap", "late"]:
		_check("distinct_roles", _pod.collector == (1 if mode == "swap" else _slot) and _pod.interceptor == (_slot if mode == "swap" else 1))
	_check("clock", _pod.left <= 0 if TIMEOUTS.has(mode) else _pod.left > 0)
	if mode in ["split", "swap", "bypass"]:
		_check("elapsed_on_review", "用时 %.1f 秒" % _elapsed() in _trial._result.text)
	print("[ESCORT] RESULT ", JSON.stringify({"fired": _pod.fired, "cuts": _pod.cuts(), "collector": _pod.collector,
		"interceptor": _pod.interceptor, "text": _trial._result.text}))
	await get_tree().create_timer(.45).timeout

func _capture(label: String) -> void:
	if _folder.is_empty() or _recording or _frames.has(label):
		return
	_recording = true
	await RenderingServer.frame_post_draw
	_frames[label] = get_viewport().get_texture().get_image()
	_recording = false

func _finish_probe() -> void:
	for label: String in _frames:
		var path := _folder.path_join("%s-%s.png" % [label, "host" if _host else "client"])
		_check("saved_" + label, _frames[label].save_png(path) == OK)
	print("[ESCORT] SUMMARY pass=%d failed=%d" % [_passed, _failed])
	NetworkManager.disconnect_network()
	preload("res://tests/audio_drain.gd").quit_after_scene(get_tree(), int(_failed > 0))
