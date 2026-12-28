extends "res://tests/boss_coop_probe.gd"
## 复用母舰双进程探针的握手、同步点、换线与截图。保留真实输入、走位、护盾与伤害。
var link: Node
var host := false

func _run() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	await get_tree().process_frame
	host = _role == "host"
	var args := OS.get_cmdline_user_args()
	_evidence = args[3] if args.size() > 3 else ""
	if args.size() > 2 and args[2].begins_with("wake-"):
		var logical := Vector2i(1600, 720) if args[2] == "wake-" + _role else Vector2i(1280, 960)
		if DisplayServer.get_name() == "headless":
			get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
			get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
			get_window().content_scale_size = logical
		_check("wake_view", Vector2i(get_viewport().get_visible_rect().size) == logical, str(logical))
	var err := NetworkManager.create_host(_port) if host else NetworkManager.join_host("127.0.0.1", _port)
	if not _require("connected", err == OK and await _wait_until(func(): return NetworkManager.is_online() and not NetworkManager.connected_peers.is_empty(), 8)):
		return
	_enter_main_scene()
	# 名单先于输入确认抵达。与合体的 _pair_ready 一致，等到双方都可以操控再召唤。
	if not _require("pair", await _wait_until(func():
		return _cond_both_players() and _main._player_entry_ready and NetworkManager.recovery.is_reserved(), 8)):
		return
	_guest = NetworkManager.recovery.guest_slot
	link = _main._fusion
	_main._asteroid_timer = 120
	_main._wave_director._cooldown = 120
	_main._player._motion.mobile_mode = true
	_main._player._combat._shoot_timer = 120
	_main._player._combat._missile_timer = 120
	if not host:
		_main._spawn_mobile_controls()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_main._hud._update_platform_hints()
	var canvas := get_viewport().get_visible_rect()
	_main._hud._layout_in_safe_area(Rect2(canvas.position + Vector2(34, 18), canvas.size - Vector2(57, 38)))
	_check("no_invite_in_cruise", not link.panel.visible, "")
	if args.size() > 2 and args[2] == "fusion-live":
		await _live_battle()
		return
	if args.size() > 2 and args[2] in ["wake-host", "wake-client"]:
		await preload("res://tests/partner_wake_probe.gd").new().run(self)
		_finish_checks()
		return
	if not await _encounter("first"):
		return
	await _capture("offer")
	if host:
		_space()
		_space()
	if not _require("wait_for_partner", await _wait_until(func(): return link.invite_from == 1, 2)):
		return
	_check("two_presses_one_vote", not link.active, "")
	await _capture("asked")
	await _barrier("invite_seen")
	if host:
		link.left = 0.12
	if not _require("invitation_expired", await _wait_until(func(): return link.invite_from == 0, 2)):
		return
	# 两端都读到空闲后才反向邀请，避免新邀请在房主检查前就到达。
	await _barrier("expiry_seen")
	await _join("first", false)
	await _exercise()
	await _barrier("first-end")
	if host:
		_main._boss.die()
	if not await _encounter("rewire"):
		return
	await _join("rewire", true)
	if not _require("reconnected", await _rewire("fusion")):
		return
	await _wait_seconds(0.34)
	_check("recovery_split_spent", not link.active and not link.available and not link.panel.visible
		and not _main._players[_guest].is_gunner and _main._players[_guest].visible, "")
	await _barrier("rewired")
	if host:
		_main._boss.die()
	if not await _encounter("kill"):
		return
	await _join("kill", true)
	if host:
		_main._boss.take_damage(_main._boss.get_shield_hp(), 1)
		_main._boss._health = 1.0
	await _barrier("exposed")
	if not host:
		_touch()
	_check("lethal_shot_releases_both", await _wait_until(func(): return not link.active and not is_instance_valid(_main._boss), 3)
		and link.shots == 1 and _main._hud._skill_bar.visible and _main._players[_guest].visible, "")
	if not await _encounter("down"):
		return
	await _join("down", false)
	if host:
		_main._players[1].force_kill()
	_check("knockout_splits", await _wait_until(func(): return not link.active and GameState.rescue_peer_id == 1, 2), "")
	await _wait_seconds(0.32)
	_check("no_free_revive", GameState.rescue_peer_id == 1 and not _main._players[_guest].is_gunner
		and _main._players[_guest].global_position.distance_to(GameState.rescue_position) > GameState.RESCUE_RADIUS, "")
	await _barrier("complete")
	await _wait_seconds(0.2)
	_finish_checks()

## 只提前召来母舰，不固定其移动、攻击、选敌和受伤。两端通过相同的键盘及触屏入口操作。
func _live_battle() -> void:
	var pilot: Node = _main._player
	pilot.global_position = P1_AT if host else P2_AT
	pilot._combat._shoot_timer = 0
	pilot._combat._missile_timer = 0
	await _barrier("live_ready")
	if host:
		_main._spawn_boss(5)
		await get_tree().physics_frame
		_check("no_invite_during_entry", not link.available and not link.panel.visible, "")
	if not _require("offer_after_entry", await _wait_until(func(): return link.available, 6)):
		return
	await _wait_seconds(0.42)
	if host:
		_space()
	if not _require("both_see_request", await _wait_until(func(): return link.invite_from == 1, 3)):
		return
	await _wait_seconds(0.65)
	if not host:
		_touch()
	if not _require("live_fusion", await _wait_until(func(): return link.active, 3)):
		return
	var start: Vector2 = pilot.global_position
	var dash_at := 1.18
	var count := 0
	var moved := false
	var started := Time.get_ticks_msec()
	while link.active and Time.get_ticks_msec() - started < 15000:
		var elapsed: float = link.DURATION - link.left
		if host:
			var x := 640.0 + 225.0 * sin(elapsed * 1.56 - 1.18)
			var y := 520.0 + 74.0 * cos(elapsed * 1.72)
			var travel: Vector2 = (Vector2(x, y) - pilot.global_position).limit_length(100.0) / 100.0
			pilot._motion.handle_mobile_move(travel)
			if elapsed > dash_at:
				pilot.request_touch_dash()
				dash_at += 1.96
		elif elapsed > 0.55 and link.charge >= link.FULL and count == link.shots:
			_touch()
			count += 1
		moved = moved or pilot.global_position.distance_to(start) > 135.0
		await get_tree().physics_frame
	_check("real_flight_and_volleys", moved and link.shots >= 4 and not link.active, str(link.shots))
	_check("real_boss_took_damage", not is_instance_valid(_main._boss) or
		_main._boss.get_shield_stamp() > 0 or _main._boss.get_shield_hp() < _main._boss.get_max_shield_hp(), "")
	_check("no_extra_offer", not link.panel.visible and not pilot.is_gunner, "")
	await _barrier("live_done")
	await _wait_seconds(0.7)
	_finish_checks()

func _encounter(label: String) -> bool:
	await _barrier(label + "_begin")
	var pilot: Node = _main._player
	pilot._motion.stop_for_downed()
	pilot.global_position = P1_AT if host else P2_AT
	pilot._combat._shoot_timer = 120
	pilot._combat._missile_timer = 120
	if host:
		_main._spawn_boss(5)
		_main._boss._stop_entry_motion()
		_main._boss.global_position = AT
		_main._boss.set_physics_process(false)
	var offered := await _wait_until(func(): return link.available and link.panel.visible, 4)
	if not offered:
		_log("offer timeout: playable=%s pair_ready=%s entry=%s boss=%s available=%s visible=%s" % [
			link._can_play(), link._pair_ready(), _main._player_entry_ready, is_instance_valid(_main._boss),
			link.available, link.panel.visible])
	if not _require(label + "_offer", offered):
		return false
	_boss_id = _main._boss.entity_id
	_check(label + "_safe", _main._hud._safe_rect.encloses(link.panel.get_global_rect())
		and not link.panel.get_global_rect().intersects(_main._hud._skill_bar.get_global_rect()), "")
	await _barrier(label + "_visible")
	return true

func _join(label: String, driver_first: bool) -> void:
	if driver_first == host:
		_press()
	var inviter := 1 if driver_first else _guest
	if not _require(label + "_invite", await _wait_until(func(): return link.invite_from == inviter, 3)):
		return
	await _barrier(label + "_invited")
	if host != driver_first:
		_press()
	if not _require(label + "_fused", await _wait_until(func(): return link.active, 3)):
		return
	await _wait_seconds(0.08)
	var gunner: Node = _main._players[_guest]
	_check(label + "_one_hull", gunner.is_gunner and not gunner.visible and not gunner.is_in_group("player")
		and gunner.get_node("CollisionShape2D").disabled and _main._hud._skill_bar.visible == host
		and _main._hud._safe_rect.encloses(link.panel.get_global_rect()) and link.shots == 0, "")
	await _barrier(label + "_joined")

func _exercise() -> void:
	var gunner: Node = _main._players[_guest]
	var driver: Node = _main._players[1]
	var boss: Node = _main._boss
	var shield: float = boss.get_shield_hp()
	var hull: float = boss.get_network_max_health()
	if host:
		_space()
		gunner.take_damage(42)
		gunner.force_kill()
	else:
		gunner.request_action("skill")
		gunner.request_touch_dash()
		gunner._motion.handle_mobile_move(Vector2.DOWN)
	await _wait_seconds(0.38)
	_check("only_gunner_can_fire", link.shots == 0 and is_equal_approx(boss.get_shield_hp(), shield), "")
	_check("no_guest_damage_or_cast", GameState.is_player_alive(_guest) and gunner._action_router._queued_actions.is_empty()
		and gunner.global_position.distance_to(driver.global_position) < 2.0, "")
	await _capture("docked")
	await _barrier("fire")
	if not host:
		link._request.rpc_id(1, GameState.get_sync_round() - 1, _boss_id, link._ticket, true, 0)
		link._request.rpc_id(1, GameState.get_sync_round(), _boss_id + 1, link._ticket, true, 0)
	# 和请求同一可靠通道。双方确认检查结束后才放行真炮，避免慢帧把真炮计入旧包。
	await _barrier("invalid_requests_delivered")
	_check("reject_wrong_round_or_boss", link.shots == 0, str(link.shots))
	await _barrier("invalid_requests_checked")
	if not host:
		_touch()
		_touch()
	if not _require("one_shot", await _wait_until(func(): return link.shots == 1, 2)):
		return
	await _capture("rail")
	_check("shield_hit_once", await _wait_until(func(): return is_equal_approx(boss.get_shield_hp(), shield - hull * 0.045), 2), str(boss.get_shield_hp()))
	await _barrier("dash")
	if host:
		driver._action_router.request_touch_dash(Vector2.RIGHT)
	_check("boost", await _wait_until(func(): return link.wings._boost > 0, 1), "")
	_check("helm_moves_both", await _wait_until(func():
		return driver.global_position.x > P1_AT.x + 85 and absf(gunner.global_position.x - driver.global_position.x) < 10, 2), "")
	await _capture("boost")
	if not host:
		_space()
	_check("second_shot", await _wait_until(func(): return link.shots == 2, 2), "")
	if host:
		_check("partial_power", boss.get_shield_hp() < shield - hull * 0.045
			and boss.get_shield_hp() > shield - hull * 0.09, str(boss.get_shield_hp()))
	_check("natural_split", await _wait_until(func(): return not link.active, 10), "")
	await _wait_seconds(0.14)
	_check("restores_guest", gunner.visible and gunner.is_in_group("player") and not gunner.get_node("CollisionShape2D").disabled
		and _main._hud._skill_bar.visible and not link.available and not link.panel.visible and link.epoch == 1, "")
	if not host:
		_main._rpc_report_player_state.rpc_id(1, _guest, 100.0, 100.0, 0.0, 0)
		gunner._motion.handle_mobile_move(Vector2.UP)
	await _wait_seconds(0.38)
	_check("guest_flies_again", gunner.global_position.y < driver.global_position.y - 20 and gunner.global_position.x > 350.0, str(gunner.global_position))
	await _capture("split")

func _press() -> void:
	if host:
		_space()
	else:
		_touch()

func _space() -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_SPACE
	key.pressed = true
	get_viewport().push_input(key, true)

func _touch() -> void:
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 2
		event.pressed = down
		event.position = link.panel.get_global_rect().get_center()
		get_viewport().push_input(event, true)
