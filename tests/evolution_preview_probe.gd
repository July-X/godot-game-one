extends "res://tests/boss_coop_probe.gd"
## 复用双端同步点。单机取全部五种相关卡的持有子集，比对预告和真正选下后的差集。
const RELEVANT := ["pierce", "splash", "homing", "graze_focus", "firerate"]
const OFFER := ["pierce", "splash", "firerate"]
const NARROW := Rect2(87, 36, 539, 348)
var hud: CanvasLayer
var stick: Node

func _run() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	await get_tree().process_frame
	var args := OS.get_cmdline_user_args()
	var duo := args.has("evolution")
	_evidence = args[3] if args.size() > 3 else ""
	if duo:
		var err := NetworkManager.create_host(_port) if _role == "host" else NetworkManager.join_host("127.0.0.1", _port)
		if not _require("connected", err == OK and await _wait_until(func(): return NetworkManager.is_online() and not NetworkManager.connected_peers.is_empty(), 8)):
			return
	_enter_main_scene()
	if duo:
		if not _require("pair", await _wait_until(func(): return _cond_both_players() and NetworkManager.recovery.is_reserved(), 7)):
			return
		_guest = NetworkManager.recovery.guest_slot
	_main._wave_director._cooldown = INF
	_main._asteroid_timer = INF
	_main._player._motion.mobile_mode = true
	_main._spawn_mobile_controls()
	stick = _main.get_node("MobileControls")
	stick.move_input.connect(_main._player._motion.handle_mobile_move)
	hud = _main._hud
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Input.emulate_mouse_from_touch = true
	await _frames(5)
	if duo:
		await _duo()
		NetworkManager.disconnect_network()
	else:
		_compare_all()
		await _solo()
	get_tree().current_scene = null
	_main.queue_free()
	await get_tree().create_timer(NetworkManager.DEPARTURE_FLUSH_SECONDS + .05).timeout
	await preload("res://tests/audio_drain.gd").finish(get_tree())
	get_tree().quit(_summarize())

func _compare_all() -> void:
	var base := GameState._state(1).duplicate(true)
	var good := 0
	for mask in (1 << RELEVANT.size()):
		for candidate: String in RELEVANT:
			var state := base.duplicate(true)
			GameState._player_states["1"] = state
			for i in RELEVANT.size():
				if mask & (1 << i):
					state.card_stacks[RELEVANT[i]] = 1
			var before := GameState.get_active_evolutions(1)
			var snapshot := state.duplicate(true)
			var rng_state := UpgradeDraft._rng.state
			var shown := GameState.preview_evolutions(candidate, 1)
			if state != snapshot or rng_state != UpgradeDraft._rng.state:
				continue
			GameState.apply_card(1, candidate)
			var actual := GameState.get_active_evolutions(1).filter(func(e): return e not in before)
			if actual == shown:
				good += 1
	GameState._player_states["1"] = base
	GameState._sync_local_view()
	_check("actual_delta_and_no_mutation", good == 160, str(good))

func _solo() -> void:
	GameState.apply_card(1, "homing")
	GameState.apply_card(1, "splash")
	UpgradeDraft.offer_cards(1, OFFER)
	await _frames(5)
	_check("double", "追踪贯穿弹" in _text(0) and "连锁爆破" in _text(0) and _text(1).is_empty(), _text(0))
	_layout("normal")
	await _capture("two-combos")
	for w in [520, 600, 720, 800, 880]:
		hud._layout_in_safe_area(Rect2(24, 16, w, 586))
		await _frames(3)
		_layout("width_%d" % w)
	hud._layout_in_safe_area(NARROW)
	stick._layout_in_safe_area(NARROW)
	await _frames(4)
	_layout("short")
	await _capture("short")
	var edge := NARROW.position + Vector2(90, NARROW.size.y * .79)
	_touch(0, edge, true)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = get_viewport().get_final_transform() * (edge - Vector2(0, 86))
	drag.relative = drag.position - get_viewport().get_final_transform() * edge
	Input.parse_input_event(drag)
	Input.flush_buffered_events()
	await _frames(2)
	await _press_gold(0)
	_check("two_fingers", stick._move_touch_id == 0 and _main._player._motion.touch_move.y < -.7
		and GameState.get_card_count("pierce") == 1 and GameState.get_active_evolutions().size() == 2, str(stick._move_touch_id))
	_touch(0, edge, false)
	UpgradeDraft.offer_cards(1, OFFER)
	await _frames(3)
	_check("same_candidates_no_second_trigger", _text(0) == "" and _text(1) == "", _text(0))
	UpgradeDraft.clear_drafts()
	GameState.apply_card(1, "graze_focus")
	GameState._state(1).shoot_speed_level = GameState.RATE_CAP - 1
	UpgradeDraft.offer_cards(1, OFFER)
	await _frames(4)
	_layout("short_single")
	_check("next_batch_gain", "弹幕共振" in _text(2), _text(2))
	await _capture("rate")
	GameState.collect_powerup("speed", 1)
	await _frames(4)
	_check("pickup_changes_to_points", _text(2).is_empty() and "已满" in hud._draft_card_buttons[2].get_node("Description").text, _text(2))
	var points := GameState.score
	UpgradeDraft.choose_card(1, 2)
	_check("no_false_award", GameState.score == points + GameState.MAXED_UPGRADE_SCORE and GameState.get_card_count("firerate") == 0, "")
	UpgradeDraft.offer_cards(1, ["pierce", "overdrive", "bounty"])
	await _frames(3)
	_check("no_reserve_preview", _text(1).is_empty() and _text(2).is_empty(), "")
	UpgradeDraft.clear_drafts()
	# 只留两种可升卡。排队批次必定抽到另一张，确认第一张后才允许预告。
	var state := GameState._state(1)
	for c in UpgradeDraft.CARDS:
		state.card_stacks[c.id] = 0 if c.id in ["pierce", "splash"] else c.max_stacks
	UpgradeDraft.open_draft(1)
	UpgradeDraft.open_draft(1)
	# 追踪也已在手，首张先拿溅射。重抽后贯穿能同时激活两项。
	var picks: Array = UpgradeDraft.get_draft(1).cards
	var index := picks.find("splash")
	_check("before_queued", index >= 0 and _text(index).is_empty(), str(picks))
	UpgradeDraft.choose_card(1, index)
	await _frames(4)
	var next_index: int = UpgradeDraft.get_draft(1).cards.find("pierce")
	_check("after_queued", next_index >= 0 and "连锁爆破" in _text(next_index) and "追踪贯穿弹" in _text(next_index), str(next_index))
	UpgradeDraft.get_draft(1).left = .001
	await _frames(4)
	_check("timeout_unchanged", UpgradeDraft.get_draft(1).get("source") == "timeout" and UpgradeDraft.get_draft(1).index == 0, "")
	# 从矮屏转回原画幅，原有按钮和文字也必须恢复。
	state.card_stacks = {"pierce": 1}
	UpgradeDraft.offer_cards(1, ["splash", "homing", "power"])
	hud._layout_in_safe_area(get_viewport().get_visible_rect())
	await _frames(4)
	_layout("restored")
	_check("separate_cards", "连锁爆破" in _text(0) and "追踪贯穿弹" in _text(1) and _text(2) == "", "")
	await _capture("pierce")

func _duo() -> void:
	var host := _role == "host"
	var pid := NetworkManager.local_player_id()
	await _barrier("start")
	if host:
		GameState.apply_card(1, "pierce")
		GameState.apply_card(_guest, "graze_focus")
		for slot in [1, _guest]:
			UpgradeDraft.offer_cards(slot, OFFER)
		GameState.force_sync_to_peer(-1)
	if not _require("opens", await _wait_until(func(): return hud._draft_panel.visible and UpgradeDraft.has_draft(pid), 4)):
		return
	await _frames(3)
	var batch: int = UpgradeDraft.get_draft(pid).id
	_check("local_only", _correct(host), str([_text(0), _text(1), _text(2)]))
	_layout("duo")
	await _capture("different")
	await _barrier("before_pause")
	var wire: int = NetworkManager.recovery.guest_wire
	if not host:
		NetworkManager.recovery.set_background(true)
	if not _require("frozen", await _wait_until(func(): return get_tree().paused, 2)):
		return
	if not host:
		await _wait_seconds(.18)
		NetworkManager.drop_lan_transport()
		NetworkManager.recovery.set_background(false)
	if not _require("restored", await _wait_until(func():
		return not get_tree().paused and NetworkManager.recovery.guest_wire > 1 and NetworkManager.recovery.guest_wire != wire, 13)):
		return
	await _frames(4)
	_check("same_batch_and_view", UpgradeDraft.get_draft(pid).id == batch and _correct(host)
		and pid == NetworkManager.local_player_id(), str(batch))
	await _barrier("confirm")
	await _press_gold(1 if host else 2)
	var expected := GameState.EVOLUTION_SPLASH_PIERCE if host else GameState.EVOLUTION_GRAZE_FIRERATE
	_check("one_award", await _wait_until(func(): return GameState._has_evolution(expected, pid) and not UpgradeDraft.has_draft(pid), 3)
		and GameState.get_active_evolutions(pid).size() == 1 and GameState.get_card_stacks(pid).size() == 2, str(GameState.get_card_stacks(pid)))
	await _barrier("end")
	await _wait_seconds(.2)

func _correct(host: bool) -> bool:
	if host:
		return "连锁爆破" in _text(1) and _text(0) == "" and _text(2) == ""
	return "弹幕共振" in _text(2) and _text(0) == "" and _text(1) == ""

func _text(index: int) -> String:
	var label: Label = hud._draft_card_buttons[index].get_node("Evolution")
	return label.text if label.is_visible_in_tree() else ""

func _layout(label: String) -> void:
	var panel: Rect2 = hud._draft_panel.get_global_rect()
	_check(label + "_safe", hud._safe_rect.encloses(panel) and not panel.intersects(hud._skill_bar.get_global_rect()), str(panel))
	for button: Button in hud._draft_card_buttons:
		var prev: float = button.global_position.y
		for key in ["CardName", "Description", "Evolution"]:
			var item: Label = button.get_node(key)
			if not item.visible:
				continue
			var r := item.get_global_rect()
			var fits := r.position.y >= prev - 1.0 and button.get_global_rect().encloses(r)
			_check(label + "_" + key, fits and item.get_visible_line_count() == item.get_line_count()
				and item.mouse_filter == Control.MOUSE_FILTER_IGNORE, "%s %s" % [item.text, r])
			prev = r.end.y

func _press_gold(index: int) -> void:
	var at: Vector2 = hud._draft_card_buttons[index].get_node("Evolution").get_global_rect().get_center()
	_touch(1, at, true)
	_touch(1, at, false)
	await _frames(3)

func _touch(index: int, at: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = get_viewport().get_final_transform() * at
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
