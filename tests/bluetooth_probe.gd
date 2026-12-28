extends "res://tests/lan_probe.gd"
const Stream := preload("res://tests/radio_stream.gd")
var radio := Stream.new()
var _shots := 0
const ROCK_AT := Vector2(84, 188)

func _run() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	await get_tree().process_frame
	radio.port = _port
	NetworkManager.radio = radio
	get_tree().current_scene = null
	get_tree().change_scene_to_file("res://scenes/ui/lobby.tscn")
	await get_tree().scene_changed
	var lobby := get_tree().current_scene
	_check("paired_device_entry", lobby._btn_be_host.text == "蓝牙开房" and lobby._settings.visible, "")
	radio.access = "denied"
	lobby._btn_be_client.pressed.emit()
	_check("denied_no_fallback", lobby._settings.visible and lobby._app_settings and radio.opens == 0, "")
	radio.access = "disabled"
	lobby._retry_search.pressed.emit()
	await _wait_seconds(.08)
	_check("disabled_no_search", "打开" in lobby._lbl_join_status.text and radio.opens == 0, "")
	radio.access = "ready"
	var devices := radio.devices
	radio.devices = "[]"
	lobby._retry_search.pressed.emit()
	await _wait_seconds(.08)
	_check("pairing_help", "配对" in lobby._lbl_join_status.text and radio.opens == 0, "")
	_check("no_bonds_starts_real_search", radio.scanning and lobby._host_buttons.is_empty(), "")
	radio.discovered = [{"id":"paired", "name":"星海平板"}, {"id":"paired", "name":"星海平板"}, {"id":null}]
	await _wait_seconds(.32)
	_check("nearby_phone_or_tablet_deduped", lobby._host_buttons.size() == 1 and
		lobby._host_buttons.paired.text == "星海平板" and "首次" in lobby._host_buttons.paired.detail, "")
	lobby._btn_back.pressed.emit()
	await _wait_seconds(.08)
	_check("back_cancels_nearby_scan", not radio.scanning and lobby._host_buttons.is_empty(), "")
	radio.devices = devices
	radio.scan_state = "unavailable"
	lobby._btn_be_client.pressed.emit()
	_check("paired_still_usable_without_scan", lobby._host_buttons.has("paired")
		and not lobby._retry_search.disabled and "卓易通" in lobby._lbl_join_status.text, "")
	radio.scan_state = "searching"
	radio.devices = '[{"id":"last","name":"耳机"},{"id":"paired","name":"旧名称"}]'
	radio.discovered.append({"id":"phone","name":"远航号"})
	lobby._retry_search.pressed.emit()
	await _wait_seconds(.32)
	_check("nearby_before_old_bonds", lobby._host_buttons.size() == 3
		and lobby._host_list.get_child(2) == lobby._host_buttons.last
		and "在附近" in lobby._host_buttons.paired.detail and "附近 2" in lobby._lbl_scan_hint.text,
		lobby._lbl_scan_hint.text)
	radio.discovered.pop_back()
	radio.forced_state = "unpaired"
	lobby._host_buttons.paired.pressed.emit()
	await _wait_seconds(.12)
	_check("retry_after_pairing_cancel", "未完成" in lobby._lbl_scan_hint.text
		and not lobby._retry_search.disabled and "重新搜索" in lobby._retry_search.text and not radio.scanning,
		lobby._lbl_scan_hint.text)
	radio.forced_state = ""
	lobby._btn_back.pressed.emit()
	await _wait_seconds(.08)
	radio.devices = "[]"
	if _role == "host":
		radio.forced_state = "unsupported"
		lobby._btn_be_host.pressed.emit()
		await _wait_seconds(.12)
		_check("unsupported_listener_stops_waiting", lobby._retry_host.visible and not lobby._reveal.visible
			and "监听" in lobby._lbl_host_status.text, lobby._lbl_host_status.text)
		radio.forced_state = ""
		lobby._btn_back.pressed.emit()
		await _wait_seconds(.08)
		lobby._btn_be_host.pressed.emit()
		_check("open_before_first_pair", radio.listener.is_listening() and lobby._reveal.visible, "")
		radio.reveal = "declined"
		lobby._reveal.pressed.emit()
		await _wait_seconds(.08)
		_check("declined_visibility_keeps_listener", radio.listener.is_listening() and not lobby._reveal.disabled
			and "未开启" in lobby._lbl_host_status.text, "")
		radio.reveal = "visible"
		lobby._reveal.pressed.emit()
		await _wait_seconds(.08)
		_check("visible_limited_window", "本机可见" in lobby._reveal.text
			and "未开启" not in lobby._lbl_host_status.text and not lobby._settings.visible, lobby._reveal.text)
		_check("local_name_shown", lobby._host_detail.text.ends_with("远航号 一队 MatePad 11")
			and "连接搭档" in lobby._host_detail.text and "配对" in lobby._host_detail.text,
			lobby._host_detail.text)
		lobby._btn_back.pressed.emit()
		await _wait_seconds(.08)
		_check("cancel_listener", radio.session == 0 and not radio.listener.is_listening(), "")
		lobby._btn_be_host.pressed.emit()
		var joined := await _wait_until(func(): return not lobby._btn_start.disabled, 12.0)
		_check("verified_partner", joined and lobby._host_detail.visible and "流星号" in lobby._host_detail.text,
			lobby._lbl_host_status.text)
		if joined:
			await _wait_seconds(.25)
			var center := (lobby._btn_start as Button).get_global_rect().get_center()
			for pressed: bool in [true, false]:
				var finger := InputEventScreenTouch.new()
				finger.position = get_viewport().get_final_transform() * center
				finger.pressed = pressed
				Input.parse_input_event(finger)
				Input.flush_buffered_events()
				if pressed:
					await get_tree().process_frame
			_check("touch_dispatch_before_scene_change", lobby.is_inside_tree() and lobby._launching, "")
	else:
		await _wait_seconds(.48)
		lobby._btn_be_client.pressed.emit()
		await _wait_seconds(.16)
		_check("nearby_device_list", lobby._host_buttons.size() == 1 and not lobby._scan_active, "")
		var device: Button = lobby._host_list.get_child(0)
		var attempts := radio.opens
		device.pressed.emit()
		device.pressed.emit()
		_check("one_dial", radio.opens == attempts + 1 and lobby._joining and not radio.scanning and radio.stale_scans == 0, "")
	var ready := await _wait_until(func():
		var current := get_tree().current_scene
		if not is_instance_valid(current) or current.scene_file_path != MAIN_SCENE:
			return false
		_main = current
		return _cond_both_players() and NetworkManager.recovery.is_reserved(), 9)
	_check("battle_over_direct_peer", ready and multiplayer.multiplayer_peer is NetworkManager.BluetoothPeer
		and NetworkManager.recovery.guest_slot == 2 and not NetworkDiscovery._is_listening and not NetworkDiscovery._is_hosting, "")
	if ready:
		await _exercise_battle()
	NetworkManager.disconnect_network()
	await _wait_seconds(.35)
	_check("closes_stream", radio.session == 0, "")
	_finish_checks()

func _exercise_battle() -> void:
	var panel = _main._hud.menu
	panel.trigger.pressed.emit()
	panel.diagnostics.pressed.emit()
	_check("diagnostics_do_not_pause_partner", panel._showing_diagnostics and not get_tree().paused
		and NetworkManager.is_online(), "")
	panel.resume.pressed.emit()
	var recorder = panel.recorder
	if _role == "host":
		_main._wave_director._cooldown = 1000
		_main._asteroid_timer = 1000
		var rock = _main._spawn_asteroid()
		rock.position = ROCK_AT
		rock._speed = 0
		_shoot_rock(rock.get_network_health() - 5)
		_main._jobs.left = .15
		_main.guest_bullet_batch_spawned.connect(func(_slot, count, _reliable): _shots += count)
	await _wait_seconds(2.0)
	var original := _damaged_rock()
	var diameter: int = original._size if original else 0
	_check("authority_rock_cracks", diameter >= 20 and original._cracks() == 3, str(diameter))
	var jobs: Node2D = _main._jobs
	_check("paired_salvage_view", jobs.kind == jobs.Job.CARGO and jobs._strip.visible and jobs.completed == 0,
		"job=%d visible=%s completed=%d" % [jobs.kind, jobs._strip.visible, jobs.completed])
	if _role == "host":
		_check("real_guest_shots", _shots > 0, str(_shots))
		GameState.add_score(123, 2)
	var got_score := await _wait_until(func(): return GameState.get_peer_score(2) >= 123, 3.0)
	_check("sync_score", got_score, str(GameState.get_peer_score(2)))
	_check("diagnostics_read_current_stream", recorder.recording and recorder.frames.total > 0
		and recorder.queued.x >= 0 and recorder.queued.y == 0, str(recorder.queued))
	var link := multiplayer.multiplayer_peer as NetworkManager.BluetoothPeer
	if _role == "host":
		_check("pins_partner_for_recovery", link.lock_partner, "")
	_check("stream_traffic", link != null and link.sent_bytes > 300, str(link.sent_bytes if link else 0))
	var first := radio.session
	if _role == "client":
		_main._players[2].position.x = jobs.point(1).x
	var paid := await _wait_until(func():
		return jobs.completed == 1 and GameState.overdrive_left > 0 and GameState.score >= 203, 4.0)
	_check("guest_opens_orange_for_both", paid and GameState.score == 203, str(GameState.score))
	if _role == "client":
		await _wait_seconds(.35)
		radio.endRadio(first)
	var held := await _wait_until(func(): return NetworkManager.recovery.deadline > 0, 3.0)
	_check("holds_world_on_drop", held and get_tree().paused, "")
	if held:
		var waiting = _main._hud.menu
		_check("drop_excluded_from_samples", not recorder._active(), "")
		waiting.trigger.pressed.emit()
		_check("can_open_menu_during_recovery", waiting.shade.visible and waiting.heading.text == "正在等待重连", "")
		waiting.resume.pressed.emit()
		_check("cancel_cannot_unpause_recovery", not waiting.shade.visible and get_tree().paused, "")
	var resumed := await _wait_until(func():
		return (radio.session > first and NetworkManager.recovery.deadline == 0
			and NetworkManager.is_online() and NetworkManager.recovery.is_reserved()), 10.0)
	_check("reauthenticated_bound_slot", resumed and not get_tree().paused
		and GameState.get_peer_score(2) >= 123 and NetworkManager.recovery.guest_slot == 2, str(radio.opens))
	_check("reward_resumes_once", _main._jobs.completed == 1 and GameState.overdrive_left > 0, "")
	if resumed:
		var samples_before: int = recorder.frames.total
		await get_tree().process_frame
		await get_tree().process_frame
		await get_tree().process_frame
		recorder._read_device()
		_check("diagnostics_follow_recovered_pilot", recorder == _main._hud.menu.recorder
			and recorder.frames.total > samples_before and recorder._motion == _main._player._motion
			and recorder.queued.x >= 0 and recorder.queued.y == 0, str(recorder.queued))
		var restored := _damaged_rock()
		var rock_id: int = restored.entity_id if restored else -1
		_check("damaged_rock_restored", restored != null and restored._size == diameter and restored._cracks() == 3, str(diameter))
		if _role == "host":
			await _wait_seconds(.24)
			_shoot_rock(10)
			_shoot_rock(10)
		var broken := await _wait_until(func():
			return (_main._despawned_entity_ids.has(rock_id) and not _main._entities.has(rock_id)
				and GameState.score == 253), 2.0)
		_check("one_rock_award", broken and GameState.total_kills == 0, str(GameState.score))
		await _finish_jobs(jobs)
		await _late_joiner_cards()
	await _wait_seconds(.6)
	if _role == "client":
		var menu = _main._hud.menu
		var before := Leaderboard.get_entries()
		menu.trigger.pressed.emit()
		await _wait_seconds(.12)
		_check("client_can_leave_without_pausing_host", menu.shade.visible and not get_tree().paused
			and NetworkManager.is_online(), "")
		menu.home.pressed.emit()
		_check("guest_confirms_before_disconnect", menu.resume.has_focus() and not menu.departing
			and NetworkManager.is_online(), "")
		menu.home.pressed.emit()
		var left := await _wait_until(func():
			var scene := get_tree().current_scene
			return scene != null and scene.scene_file_path == "res://scenes/ui/title_screen.tscn", 3.0)
		_check("guest_exits_without_score", left and not NetworkManager.is_online() and not GameState.game_running
			and not get_tree().paused and Leaderboard.get_entries() == before, "")
		_check("guest_leaves_no_diagnostics", not is_instance_valid(recorder), "")
		await _wait_seconds(NetworkManager.DEPARTURE_FLUSH_SECONDS + .1)
	else:
		var solo := await _wait_until(func(): return not NetworkManager.is_online() and not get_tree().paused, 4)
		_check("explicit_exit_single", solo and GameState.game_running, "")
		if solo:
			await _verify_solo_return()

func _damaged_rock() -> Area2D:
	for rock in get_tree().get_nodes_in_group("asteroids"):
		if rock.position.distance_to(ROCK_AT) < 2 and rock.get_network_health() == 5 and not rock.is_queued_for_deletion():
			return rock
	return null

func _shoot_rock(amount: int) -> void:
	var shot := preload("res://scenes/entities/bullet.tscn").instantiate()
	_main.add_child(shot)
	shot.setup(ROCK_AT + Vector2.DOWN * 68, -PI / 2, amount, true, 1, 660, 1)

func _finish_jobs(jobs: Node2D) -> void:
	var local := NetworkManager.local_player_id()
	var pilot: Node2D = _main._players[local]
	await _wait_seconds(.2)
	if _role == "host":
		jobs.left = .05
	var relay := await _wait_until(func(): return jobs.kind == jobs.Job.RELAY, 3)
	_check("relay_after_reconnect", relay, "")
	if not relay:
		return
	for step in 3:
		if local == (2 if step == 1 else 1):
			pilot.position = jobs.point(step)
		var reached := await _wait_until(func(): return jobs.step > step, 2)
		_check("alternating_ring_%d" % step, reached, "step=%d" % jobs.step)
		if not reached:
			return
	if _role == "host":
		jobs.left = .25
	var pod := await _wait_until(func(): return jobs.kind == jobs.Job.POD, 3)
	_check("pod_after_team_refill", pod and GameState.score == 373, str(GameState.score))
	if not pod:
		return
	var opened := await _wait_until(func():
		if jobs.hp == Vector2i.ZERO:
			return true
		pilot.position = Vector2(jobs.point(local - 1).x, 485)
		return false, 4)
	_check("one_lock_per_pilot", opened and jobs.completed == 2, str(jobs.hp))
	if _role == "client" and opened:
		pilot.position = jobs.point(2)
	var chosen := await _wait_until(func(): return UpgradeDraft.has_draft(local), 5)
	_check("guest_rescues_and_both_draft", chosen and jobs.completed == 3 and GameState.score == 533
		and UpgradeDraft.get_draft(local).get("from_job", false), str(GameState.score))
	if not chosen:
		return
	var picked: String = UpgradeDraft.get_draft(local).cards[local - 1]
	UpgradeDraft.choose_card(local, local - 1, "tap")
	var accepted := await _wait_until(func():
		return not GameState.get_card_stacks(1).is_empty() and not GameState.get_card_stacks(2).is_empty(), 3)
	_check("independent_bonus_choices", accepted and GameState.level == 1
		and GameState.get_card_stacks(local).get(picked) == 1, picked)
	if _role == "host":
		_main._spawn_boss(5)
		await _wait_seconds(.45)
		_main._boss.die()
	var cleared := await _wait_until(func(): return jobs.clears == 1, 3)
	_check("same_clear_per_pilot", cleared and FlightPaint.unlocked == 1 and jobs.completed == 3, str(FlightPaint.unlocked))
	var station := FlightPaint.station
	jobs.restore(jobs.checkpoint())
	_check("local_crew_and_cargo_once", station.cores == 1 and station.ore == 12 and station.cells == 10
		and station.posts.size() == 3 and jobs.rescued == 1, str(station.posts))

## A returning guest has only one growth card left. Both screens must agree on the
## timed benefit, but only the guest receives the score. No fresh deal on reconnect.
func _late_joiner_cards() -> void:
	const LAST := ["pierce", "overdrive", "bounty"]
	var host := _role == "host"
	var session := radio.session
	var station := FlightPaint.station.cargo()
	if host:
		await _wait_seconds(.24)
		var state := GameState._state(2)
		for card: Dictionary in UpgradeDraft.CARDS:
			state.card_stacks[card.id] = int(card.max_stacks) - int(card.id == "pierce")
		GameState.overdrive_left = 0
		_main._jobs._sync()
		UpgradeDraft.open_draft(2)
		UpgradeDraft.open_draft(2)
		GameState._mark_dirty()
	var shown := await _wait_until(func():
		return UpgradeDraft.has_draft(2) and UpgradeDraft.get_draft(2).cards == LAST, 3)
	_check("one_growth_three_choices", shown, str(UpgradeDraft.get_draft(2)))
	if not shown:
		return
	var first: int = UpgradeDraft.get_draft(2).id
	var score := GameState.get_peer_score(2)
	var other := GameState.get_peer_score(1)
	var stacks := GameState.get_card_stacks(2).duplicate()
	if not host:
		await _press_reserve(1)
	var second := await _wait_until(func():
		return (UpgradeDraft.has_draft(2) and UpgradeDraft.get_draft(2).id > first
			and GameState.overdrive_left > 0), 3)
	_check("guest_support_shared_once", second and GameState.overdrive_left <= 8.0
		and GameState.get_card_stacks(2) == stacks and UpgradeDraft.get_draft(2).cards == LAST,
		str(GameState.overdrive_left))
	if not second:
		return
	var active: int = UpgradeDraft.get_draft(2).id
	if not host:
		UpgradeDraft.rpc_id(1, "_rpc_request_card", first, 2, "tap")
		await _wait_seconds(.20)
		radio.endRadio(session)
	var paused := await _wait_until(func(): return NetworkManager.recovery.deadline > 0, 3)
	var resumed := await _wait_until(func():
		return radio.session > session and NetworkManager.recovery.deadline == 0 and not get_tree().paused, 10)
	_check("same_three_choices_after_rejoin", paused and resumed and UpgradeDraft.has_draft(2)
		and UpgradeDraft.get_draft(2).id == active and UpgradeDraft.get_draft(2).cards == LAST
		and GameState.get_peer_score(2) == score and GameState.overdrive_left > 0,
		str(UpgradeDraft.get_draft(2)))
	if not host and resumed:
		await _wait_seconds(.2)
		await _press_reserve(2)
		UpgradeDraft.rpc_id(1, "_rpc_request_card", active, 2, "tap")
	var paid := await _wait_until(func(): return GameState.get_peer_score(2) > score, 3)
	await _wait_seconds(.2)
	_check("only_guest_gets_bounty", paid and GameState.get_peer_score(2) == score + GameState.MAXED_UPGRADE_SCORE
		and GameState.get_peer_score(1) == other and GameState.get_card_stacks(2) == stacks
		and not UpgradeDraft.has_draft(2) and FlightPaint.station.cargo() == station, str(GameState.score))

func _press_reserve(index: int) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var buttons: Array = _main._hud._draft_card_buttons
	_check("three_live_targets_%d" % index, buttons.size() == 3
		and buttons.all(func(b): return b.is_visible_in_tree() and not b.disabled), "")
	if index >= buttons.size():
		return
	var at: Vector2 = get_viewport().get_final_transform() * buttons[index].get_global_rect().get_center()
	for pressed in [true, false]:
		var event := InputEventScreenTouch.new()
		event.position = at
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await get_tree().process_frame
