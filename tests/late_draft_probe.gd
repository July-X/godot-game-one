extends Node
## Exercise the real level-up signal, offer and touch targets at the end of the upgrade pool.
const MAIN := preload("res://scenes/main.tscn")
var _battle: Node2D
var _hud: CanvasLayer
var _passed := 0
var _failed := 0

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	_battle = MAIN.instantiate()
	_battle.capture_mouse_on_entry = false
	_battle._spawn_mobile_controls()
	get_tree().root.add_child(_battle)
	get_tree().current_scene = _battle
	_hud = _battle._hud
	_battle._wave_director._cooldown = INF
	_battle._asteroid_timer = INF
	_battle._jobs.left = 1000
	await _frames(8)
	Input.emulate_mouse_from_touch = true
	_check_subsets()
	_leave_available(["pierce"])
	GameState.level_up()
	await _frames(5)
	_check_offer("one_remaining", ["pierce"])
	await _capture("last")
	await _exercise_instant_cards()
	_leave_available(["pierce", "splash"])
	UpgradeDraft.open_draft(1, "", true)
	await _frames(5)
	_check_offer("two_remaining", ["pierce", "splash"])
	_check("star_job_preserves_origin", "星章加选" in _hud._draft_title.text)
	await _capture("two")
	await _exercise_growth()
	_battle.queue_free()
	await _frames(2)
	print("[LATE_DRAFT] SUMMARY pass=%d failed=%d" % [_passed, _failed])
	await preload("res://tests/audio_drain.gd").finish(get_tree())
	get_tree().quit(int(_failed != 0))

func _leave_available(ids: Array) -> void:
	UpgradeDraft.clear_drafts()
	var state := GameState._state(1)
	for card: Dictionary in UpgradeDraft.CARDS:
		state.card_stacks[card.id] = int(card.max_stacks) - int(ids.has(card.id))

func _check_subsets() -> void:
	# Check every subset of growth cards without opening a thousand windows.
	var drafts := preload("res://scripts/battle/upgrade_draft.gd").new()
	drafts._rng.seed = 4721
	var verified := 0
	var count := UpgradeDraft.CARDS.size()
	for mask in range(1, 1 << count):
		var allowed := []
		for i in count:
			if mask & (1 << i):
				allowed.append(UpgradeDraft.CARDS[i].id)
		_leave_available(allowed)
		var picks := drafts.open_draft(1, "firerate")
		var kept := picks.filter(func(id): return id in allowed)
		if picks.size() != 3 or kept.size() != mini(3, allowed.size()) or picks[0] not in allowed:
			break
		# A second growth card always displaces the score option, never the support.
		if allowed.size() == 2 and picks[2] != "overdrive":
			break
		if allowed.size() == 1 and picks.slice(1) != ["overdrive", "bounty"]:
			break
		if not picks.all(func(id): return picks.count(id) == 1 and not drafts.card_by_id(id).is_empty()):
			break
		if ("firerate" in allowed) != (picks[0] == "firerate"):
			break
		drafts.clear_drafts()
		verified += 1
	drafts.free()
	_check("every_nonempty_subset_%d" % verified, verified == (1 << count) - 1)

func _exercise_instant_cards() -> void:
	var first: int = UpgradeDraft.get_draft(1).id
	var previous := GameState.get_card_stacks(1).duplicate()
	var interval := GameState.get_shoot_cooldown(1)
	var points := GameState.score
	GameState.level_up()
	_check("new_level_waits", first == UpgradeDraft.get_draft(1).id and not UpgradeDraft.choose_card(1, 3))
	await _tap(1)
	_check("one_tap_one_support", GameState.overdrive_left > 7.5 and GameState.overdrive_left <= 8.0
		and is_equal_approx(GameState.get_shoot_cooldown(1), interval * .8))
	_check("next_offer_survives_emulated_release", UpgradeDraft.has_draft(1)
		and UpgradeDraft.get_draft(1).id > first and GameState.get_card_stacks(1) == previous)
	_check_offer("queued", ["pierce"])
	await _tap(2)
	_check("one_tap_one_bounty", GameState.score == points + GameState.MAXED_UPGRADE_SCORE
		and GameState.get_peer_score(1) == GameState.score and not UpgradeDraft.has_draft(1)
		and not UpgradeDraft.choose_card(1, 2) and GameState.get_card_stacks(1) == previous)
	UpgradeDraft.open_draft(1)
	await _frames(3)
	var key := InputEventKey.new()
	key.keycode = KEY_2
	key.pressed = true
	get_viewport().push_input(key, true)
	await _frames(3)
	_check("extend_time_only", GameState.overdrive_left > 15 and GameState.overdrive_left <= 16
		and is_equal_approx(GameState.get_shoot_cooldown(1), interval * .8)
		and _battle._jobs.ratio() <= 1.0 and not UpgradeDraft.has_draft(1))
	GameState.overdrive_left = .06
	await _frames(10)
	_check("support_expires", is_zero_approx(GameState.overdrive_left)
		and is_equal_approx(GameState.get_shoot_cooldown(1), interval))

func _exercise_growth() -> void:
	var id: String = UpgradeDraft.get_draft(1).cards[1]
	var layers := GameState.get_card_count(id, 1)
	UpgradeDraft.open_draft(1)
	await _tap(1)
	_check("second_growth_choice", GameState.get_card_count(id, 1) == layers + 1)
	_check_offer("last_after_growth", ["splash" if id == "pierce" else "pierce"])
	var last: Dictionary = UpgradeDraft.get_draft(1)
	var points := GameState.score
	UpgradeDraft.open_draft(1)
	UpgradeDraft.open_draft(1)
	last.left = .001
	await _frames(5)
	_check("timeout_takes_growth", last.get("index", -1) == 0 and last.get("source") == "timeout"
		and GameState.get_card_count("pierce") == 3 and GameState.get_card_count("splash") == 2)
	_check("all_max_auto_converts_remaining_queue", GameState.score == points + 2 * GameState.MAXED_UPGRADE_SCORE
		and not _hud._draft_panel.visible and not UpgradeDraft.has_draft(1)
		and UpgradeDraft._queued_upgrades.is_empty())
	GameState.level_up()
	await _frames(3)
	_check("next_level_converts_without_reopening", GameState.score == points + 3 * GameState.MAXED_UPGRADE_SCORE
		and not _hud._draft_panel.visible and not UpgradeDraft.has_draft(1) and GameState.overdrive_left == 0.0)

func _tap(index: int) -> void:
	if _hud._draft_card_buttons.size() <= index:
		_check("missing_button_%d" % index, false)
		return
	var button: Button = _hud._draft_card_buttons[index]
	var center := get_viewport().get_final_transform() * button.get_global_rect().get_center()
	for pressed in [true, false]:
		var tap := InputEventScreenTouch.new()
		tap.position = center
		tap.pressed = pressed
		Input.parse_input_event(tap)
		Input.flush_buffered_events()
		await _frames(2)

func _check_offer(label: String, expected: Array) -> void:
	var cards: Array = UpgradeDraft.get_draft(1).get("cards", [])
	var rects: Array[Rect2] = []
	var usable := true
	for button: Button in _hud._draft_card_buttons:
		if not button.is_visible_in_tree():
			continue
		var rect := button.get_global_rect()
		usable = usable and not button.disabled and _hud._safe_rect.encloses(rect)
		if rects.size() < cards.size():
			var card := UpgradeDraft.card_by_id(cards[rects.size()])
			usable = usable and not card.is_empty() and card.name in button.get_node("CardName").text \
				and not button.get_node("Description").text.is_empty()
		for other in rects:
			usable = usable and not rect.intersects(other)
		rects.append(rect)
	print("[LATE_DRAFT] ", label, " cards=", cards, " visible=", rects.size())
	_check(label + "_offer", cards.size() == 3 and cards.all(func(id): return cards.count(id) == 1)
		and expected.all(func(id): return cards.has(id)) and cards[0] in expected)
	_check(label + "_touchable", rects.size() == 3 and usable)

func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame

func _capture(label: String) -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var path := args[0].path_join(label + ".png")
	_check("capture_" + label, get_viewport().get_texture().get_image().save_png(path) == OK)

func _check(label: String, passed: bool) -> void:
	_passed += int(passed)
	_failed += int(not passed)
	print("[LATE_DRAFT] ", label, " pass=", passed)
