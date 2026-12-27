extends Node
const MAIN := preload("res://scenes/main.tscn")
const Jobs := preload("res://scripts/battle/star_jobs.gd")
const Shot := preload("res://scenes/entities/bullet.tscn")
var _battle: Node2D
var _jobs: Jobs
var _pilot: Node2D
var _passed := 0
var _failed := 0
var _dir := ""

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_dir = args[0]
	seed(2712)
	_battle = MAIN.instantiate()
	_battle.capture_mouse_on_entry = false
	_battle._spawn_mobile_controls()
	get_tree().root.add_child(_battle)
	get_tree().current_scene = _battle
	_battle._wave_director._cooldown = 1000
	_battle._asteroid_timer = 1000
	_jobs = _battle._jobs
	_pilot = _battle._player
	_pilot._combat._shoot_timer = 1000
	_jobs._rng.seed = 527
	await _frames(245)
	_check("normal_first_signal", _jobs.kind == Jobs.Job.CARGO and _jobs.visible and _jobs._strip.visible)
	_check("non_interactive_strip", _jobs._strip.mouse_filter == Control.MOUSE_FILTER_IGNORE
		and not _jobs._strip.get_rect().intersects(_battle._hud._local_pilot.get_rect()))
	await _capture("cargo")
	GameState.take_damage(12, 1)
	var kills := GameState.total_kills
	var shot := _fire(0, 4)
	await _frames(10)
	_check("real_partial_hit_and_passthrough", _jobs.hp.x == 4 and is_instance_valid(shot) and shot.is_inside_tree())
	await _capture("damaged")
	_fire(0, 10)
	_fire(0, 10)
	await _frames(12)
	_check("one_repair_no_kill", _jobs.completed == 1 and GameState.score == 80 and GameState.total_kills == kills
		and GameState.get_current_health(1) == 44 and GameState.get_shield_layers(1) == 6)
	await _capture("repair")
	await _advance()
	_check("second_is_relay", _jobs.kind == Jobs.Job.RELAY)
	_pilot.position = _jobs.point(2)
	await _frames(3)
	_check("out_of_order_ignored", _jobs.step == 0)
	await _capture("relay")
	var state := GameState._state(1)
	state.laser_cooldown = 9.0
	state.skill_cooldown = 11.0
	for i in 3:
		_pilot.position = _jobs.point(i)
		await _frames(4)
	_check("three_gates_grant_one_refill", _jobs.completed == 2 and GameState.score == 200
		and GameState.get_laser_cooldown(1) < 3.1 and GameState.get_skill_cooldown(1) < 5.1)
	await _advance()
	_pilot.position = _jobs.point(2)
	await _frames(3)
	_check("cannot_rescue_locked_pod", _jobs.kind == Jobs.Job.POD and _jobs.completed == 2)
	_pilot.position = NetworkManager.battle_size(_battle) * Vector2(.50, .68)
	_pilot.reset_physics_interpolation()
	await _frames(3)
	await _capture("pod")
	_fire(1, 20)
	await _frames(10)
	var saved := _jobs.checkpoint()
	_battle._boss_entry_announced = true
	await _frames(15)
	_check("priority_suspends_clock_and_colliders", not _jobs.visible and not _jobs._strip.visible
		and _jobs.left == saved.left and not _jobs._sensors[0].monitoring and _jobs.hp.y == 0)
	_battle._boss_entry_announced = false
	await _frames(4)
	_jobs.restore(saved)
	_check("checkpoint_does_not_pay_again", _jobs.hp.x > 0 and _jobs.hp.y == 0 and GameState.score == 200)
	_fire(0, 20)
	await _frames(11)
	_check("open_pod_needs_contact", _jobs.hp == Vector2i.ZERO and _jobs.kind == Jobs.Job.POD)
	await _capture("pod-open")
	_pilot.position = _jobs.point(2)
	await _frames(4)
	_check("third_stamp", _jobs.completed == 3 and GameState.score == 360 and _jobs.stamps() == 3)
	var station := FlightPaint.station
	var paid: Dictionary = _jobs.checkpoint()
	_jobs.restore(paid)
	_jobs.restore(saved)
	_jobs.restore(paid)
	_check("pods_pay_only_on_contact_and_once", _jobs.rescued == 1 and station.posts.size() == 2
		and station.cells == 6 and "云舟入驻" in _jobs.cargo_notice())
	_check("job_receipt", _jobs._strip._manifest.visible and "电池 +1" in _jobs._strip._manifest.text
		and _jobs.cargo_summary() == "电池 +3    机组 +1")
	await _frames(165)
	_check("one_bonus_choice", UpgradeDraft.has_draft(1) and UpgradeDraft.get_draft(1).get("from_job", false)
		and GameState.level == 1 and _battle._hud._draft_title.text.begins_with("星章加选"))
	await _capture("bonus")
	GameState.set_shield_layers(1, 0)
	GameState.level_up()
	_check("level_does_not_steal_bonus", GameState.get_shield_layers() == 3 and UpgradeDraft.get_draft(1).get("from_job", false))
	_pilot._shield_recharge_timer = .10
	await _frames(9)
	_check("bonus_preserves_mid_charge", GameState.get_shield_layers() == GameState.get_shield_max_hp()
		and not GameState.shield_is_charging(1))
	UpgradeDraft.choose_card(1, 0)
	_check("queued_level", UpgradeDraft.has_draft(1) and not UpgradeDraft.get_draft(1).get("from_job", false))
	UpgradeDraft.choose_card(1, 0)
	_check("queue_drained", not UpgradeDraft.has_draft(1))
	await _frames(4)
	_jobs._order.assign([Jobs.Job.CARGO, Jobs.Job.RELAY])
	await _advance()
	var base := GameState.get_shoot_cooldown()
	_fire(1, 99)
	await _frames(13)
	_check("orange_changes_actual_interval", GameState.overdrive_left > 7.0 and is_equal_approx(GameState.get_shoot_cooldown(), base * .8))
	await _frames(490)
	_check("boost_expires", GameState.overdrive_left == 0 and is_equal_approx(GameState.get_shoot_cooldown(), base))
	await _advance()
	var score := GameState.score
	_jobs.left = .01
	await _frames(4)
	_check("timeout_free_of_penalty", _jobs.completed == 4 and _jobs.stamps() == 1 and GameState.score == score)
	_check("no_cell_for_timeout", station.cells == 7)
	var previous := Jobs.Job.RELAY
	var varied := true
	for i in 45:
		_jobs._begin_next()
		varied = varied and previous != _jobs.kind
		previous = _jobs.kind
		_jobs._finish(Jobs.Reward.MISSED)
	_check("no_repeated_objectives", varied)
	_battle.free()
	_battle = MAIN.instantiate()
	_battle.capture_mouse_on_entry = false
	get_tree().root.add_child(_battle)
	get_tree().current_scene = _battle
	await _frames(4)
	_check("fresh_run", _battle._jobs.completed == 0 and GameState.score == 0 and GameState.overdrive_left == 0
		and not UpgradeDraft.has_draft(1))
	await _late_rewards()
	print("[JOBS] SUMMARY pass=%d failed=%d" % [_passed, _failed])
	await preload("res://tests/audio_drain.gd").finish(get_tree())
	get_tree().quit(int(_failed > 0))

func _late_rewards() -> void:
	var state := GameState._state(1)
	state.shoot_speed_level = 10
	var base := GameState.get_shoot_cooldown()
	UpgradeDraft.offer_cards(1, ["firerate", "pierce", "splash"])
	await _frames(2)
	var button: Button = _battle._hud._draft_card_buttons[0]
	var description: Label = button.get_node("Description")
	_check("shows_last_real_step", description.text == "射速 +1")
	GameState.collect_powerup("speed")
	await _frames(2)
	_check("pickups_update_open_cards", GameState.get_shoot_speed_level() == 11
		and is_equal_approx(GameState.get_shoot_cooldown(), .08) and base > .08
		and description.text == "已满 · +100 分" and button == _battle._hud._draft_card_buttons[0])
	UpgradeDraft.choose_card(1, 0, "tap")
	_check("picked_when_full_gives_score", GameState.score == 100 and GameState.get_card_count("firerate") == 0)
	state.shoot_level = GameState.SPREAD_CAP
	state.bullet_power_level = GameState.POWER_CAP
	var valid := true
	for i in 36:
		UpgradeDraft.clear_drafts()
		var options := UpgradeDraft.open_draft(1, "firerate")
		valid = valid and options.size() == 3 and not options.has("firerate") and not options.has("spread") and not options.has("power")
	_check("no_wasted_maxed_cards", valid)
	UpgradeDraft.clear_drafts()
	for card in UpgradeDraft.CARDS:
		state.card_stacks[card.id] = card.max_stacks
	UpgradeDraft.open_draft(1, "", true)
	_check("all_full_gets_score_once", not UpgradeDraft.has_draft(1) and GameState.score == 200)
	# Leave a single usable card and earn two more drafts before tapping it.
	state.card_stacks["pierce"] -= 1
	var first := UpgradeDraft.open_draft(1)
	var first_id: int = UpgradeDraft.get_draft(1).id
	UpgradeDraft.open_draft(1)
	UpgradeDraft.open_draft(1)
	_check("solo_rapid_levels_keep_first_offer", first == ["pierce", "overdrive", "bounty"]
		and UpgradeDraft.get_draft(1).id == first_id)
	UpgradeDraft.choose_card(1, 0)
	_check("final_upgrade_converts_whole_queue", GameState.score == 400 and not UpgradeDraft.has_draft(1)
		and UpgradeDraft._queued_upgrades.is_empty())

func _advance() -> void:
	_jobs.left = .01
	await _frames(5)

func _fire(index: int, damage: int) -> Area2D:
	var shot := Shot.instantiate()
	_battle.add_child(shot)
	shot.setup(_jobs.point(index) + Vector2(0, 90), -PI / 2, damage, true, 1, 660, 1)
	return shot

func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame

func _capture(label: String) -> void:
	if _dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	_check("capture_" + label, get_viewport().get_texture().get_image().save_png(_dir.path_join(label + ".png")) == OK)

func _check(label: String, condition: bool) -> void:
	if condition:
		_passed += 1
	else:
		_failed += 1
	print("[JOBS] ", label, " pass=", condition)
