extends Node
## 同画幅、同触摸序列。普通局只设置母舰入场点，之后由真实物理帧裁决。
const Main := preload("res://scenes/main.tscn")
const Trial := preload("res://scenes/laser_trial.tscn")
const Laser := preload("res://scripts/battle/trials/laser_trial.gd")
const Boss := preload("res://scripts/battle/enemies/boss/boss.gd")
const Title := "res://scenes/ui/title_screen.tscn"
const SafeArea := preload("res://scripts/ui/battle_safe_area.gd")
const ORIGIN := Vector2(156, 549)

var _failed := 0
var _passed := 0
var _capture := ""
var _realtime := false
var _sim_time := 0.0

func _physics_process(delta: float) -> void:
	_sim_time += delta

func _ready() -> void:
	process_priority = 100
	_run.call_deferred()

func _process(_delta: float) -> void:
	if _realtime:
		return
	# 无窗口 快放时墙钟不跟随物理帧，和开场同场对照一样只去掉命中定格。
	var world := get_tree().current_scene
	if is_instance_valid(world) and (world is Laser or world.scene_file_path == Main.resource_path):
		world._hitstop_left = 0.0
		Engine.time_scale = 1.0

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_realtime = "--realtime" in args
	if DisplayServer.get_name() == "headless":
		get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
		get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
		get_window().content_scale_size = Vector2i(1600 if "--wide" in args else 1280, 720)
	elif args.size() > 0 and not _realtime:
		_capture = args[0]
	_check("isolated", FlightPaint._file.is_empty() and Leaderboard._file.is_empty())
	get_tree().current_scene = null
	get_tree().node_added.connect(func(node: Node):
		if node is Laser or node.scene_file_path == Main.resource_path:
			node._spawn_mobile_controls())
	for route in ["center", "outer", "left", "right"]:
		if (_realtime and route != "outer") or (not _capture.is_empty() and route != "left"):
			continue
		var ordinary := await _fly(Main, route)
		var practice := await _fly(Trial, route)
		if _realtime:
			# 每次定格跨过多少物理帧取决于墙钟相位。各阶段实际时长在 _fly 中独立核对。
			_check("outer_live", ordinary.slice(0, 150) == practice.slice(0, 150)
				and ordinary.back() == practice.back() and practice.back() == [44, 4])
		else:
			_check(route + "_same_frames", ordinary == practice)
	await _menu()
	await _unload()
	await preload("res://tests/audio_drain.gd").finish(get_tree())
	print("[LASER] SUMMARY pass=", _passed, " failed=", _failed)
	get_tree().quit(int(_failed > 0))

func _unload() -> void:
	var old := get_tree().current_scene
	get_tree().current_scene = null
	old.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

func _profile() -> Array:
	return [Leaderboard.get_entries(), FlightPaint.station.cargo(), FlightPaint.unlocked, FlightPaint.selected]

func _fly(scene: PackedScene, route: String) -> Array:
	await get_tree().physics_frame
	var before := _profile()
	var world = scene.instantiate()
	get_tree().root.add_child(world)
	get_tree().current_scene = world
	var trial := scene == Trial
	var field := NetworkManager.battle_size(world)
	if not trial:
		world._player.position = field * Vector2(.5, .78)
		world._player.reset_physics_interpolation()
		world._spawn_boss(GameState.FIRST_BOSS_LEVEL)
		world._boss._stop_entry_motion()
		world._boss.position = Vector2(field.x * .5, 160)
		world._boss.reset_physics_interpolation()
		world._boss._start_ultimate_laser()
	var boss: Boss = world._boss
	var pilot = world._player
	var log: Array = []
	var edges := {}
	var times := {}
	_sim_time = 0.0
	var tick := 0
	var visual_matches := true
	var label := route + ("_trial" if trial else "_ordinary")
	var duration := 9 if route == "outer" else 40
	while tick < 1100 and GameState.game_running and boss.get_attack_window() != Boss.AttackWindow.OPEN:
		var window := boss.get_attack_window()
		var visual = world._boss_laser_visual
		var locked := not boss._laser_locked_direction.is_zero_approx()
		var stage: String = "locked" if locked and window == Boss.AttackWindow.CHARGING else Boss.ATTACK_WINDOW_LABELS[window]
		if not edges.has(stage):
			edges[stage] = tick
			if not times.has(window):
				times[window] = _sim_time
		if window >= Boss.AttackWindow.SWEEP:
			visual_matches = visual_matches and is_instance_valid(visual) and visual._beam_start == boss._ultimate_laser_start \
				and visual._beam_end == boss._ultimate_laser_end and visual._beam_width == Boss.BOSS_ULTIMATE_LASER_WIDTH
		elif locked:
			visual_matches = visual_matches and is_instance_valid(visual) \
				and visual._charge_direction.is_equal_approx(boss._laser_locked_direction)
		if route != "center":
			if tick == 92:
				_touch(ORIGIN, true)
				var event := InputEventScreenDrag.new()
				event.position = ORIGIN + Vector2(-96 if route == "left" else 96, 0)
				get_viewport().push_input(event, true)
			elif tick == 92 + duration:
				_touch(ORIGIN, false)
		log.append([window, pilot.position, boss._ultimate_laser_start, boss._ultimate_laser_end,
			boss.get_laser_visual_age(), GameState.current_health, GameState.shield_layers])
		if trial and tick in [95, 207]:
			_capture_frame("lock" if tick == 95 else "beam")
		await get_tree().physics_frame
		tick += 1
	log.append([GameState.current_health, GameState.shield_layers])
	print("[LASER] ", label, " edges=", edges, " end=", tick, " final=", log.back())
	if _realtime:
		var fire: float = times.get(Boss.AttackWindow.SWEEP, -1.0)
		var hold: float = times.get(Boss.AttackWindow.HOLD, -1.0)
		var frame := 1.0 / Engine.physics_ticks_per_second + 0.00001
		print("[LASER] ", label, " charge=", fire, " travel=", hold - fire, " hold=", _sim_time - hold)
		_check(label + "_durations", absf(fire - 2.0) <= frame and absf(hold - fire - 3.0) <= frame
			and absf(_sim_time - hold - 10.0) <= frame)
	_check(label + "_real_beam", visual_matches and edges.get("locked", -1) in [87, 88]
		and edges.get("激光推进", -1) in [120, 121])
	match route:
		"center":
			_check(label + "_core_lethal", GameState.current_health == 0 and tick in range(168, 193))
		"outer":
			_check(label + "_outer_damage", GameState.current_health > 0 and GameState.current_health < GameState.START_HEALTH)
		_:
			_check(label + "_clear", GameState.current_health == GameState.START_HEALTH and tick in [900, 901, 902] and edges.has("激光持续"))
	if trial:
		await get_tree().physics_frame
		var expected := "被击落" if route == "center" else ("撑过激光" if route == "outer" else "无伤通过")
		_check(label + "_finish", world.finished and world._result.text.begins_with(expected)
			and not GameState.game_running and not is_instance_valid(world._boss_laser_visual)
			and not world._hud._boss_status_root.visible and world.get_node("MobileControls")._move_touch_id == -1)
		_check(label + "_profile", before == _profile() and not GameState.normal_growth_enabled)
		await _capture_frame("end")
	await _unload()
	return log

func _menu() -> void:
	var before := _profile()
	get_tree().change_scene_to_file(Title)
	await get_tree().scene_changed
	await get_tree().process_frame
	var title := get_tree().current_scene
	await _tap(title.get_node("Menu/BtnTrials"))
	_check("trial_menu_fits", title.get_node("TrialHub").visible and SafeArea.for_viewport(get_viewport()).encloses(title.get_node("TrialHub").get_global_rect()))
	_capture_frame("hub")
	await _tap(title.get_node("TrialHub/BtnLaserTrial"))
	var trial := get_tree().current_scene as Laser
	_check("entered", is_instance_valid(trial) and trial._player._motion.mobile_mode)
	if not is_instance_valid(trial):
		return
	for mode in ["active", "charge", "destroyed", "retry_key"]:
		var old := trial.get_instance_id()
		var beam: WeakRef = weakref(trial._boss_laser_visual)
		if mode == "active":
			for tick in 135:
				await get_tree().physics_frame
			beam = weakref(trial._boss_laser_visual)
			_check("retry_during_sweep", trial._boss._ultimate_laser_firing)
		if mode == "charge":
			trial._boss.take_damage(trial._boss.get_shield_hp())
			await get_tree().physics_frame
			await get_tree().physics_frame
			_check("interrupted", trial.finished and trial._result.text == "打断蓄力")
		if mode == "destroyed":
			trial._boss.die()
			_check("no_loot", trial.finished and trial._result.text == "击毁母舰"
				and get_tree().get_nodes_in_group("powerups").is_empty() and before == _profile())
		if mode == "retry_key":
			var key := InputEventKey.new()
			key.keycode = KEY_R
			key.pressed = true
			get_viewport().push_input(key, true)
			await get_tree().scene_changed
			await get_tree().process_frame
		else:
			await _tap(trial.get_node("TrialUI/Options/Buttons/Retry"))
		trial = get_tree().current_scene as Laser
		var state: Dictionary = GameState._player_states["1"]
		_check(mode + "_restart", is_instance_valid(trial) and old != trial.get_instance_id()
			and not beam.get_ref() and trial.trial_tick < 10 and trial._boss._ultimate_laser_charging
			and GameState.game_running and GameState.score == 0 and state.card_stacks.is_empty()
			and state.shoot_level == 1 and state.shoot_speed_level == 1 and state.bullet_power_level == 1)
	await _tap(trial.get_node("TrialUI/Options/Buttons/Back"))
	_check("return", get_tree().current_scene.scene_file_path == Title and before == _profile()
		and not GameState.game_running and get_tree().get_nodes_in_group("enemies").is_empty())

func _tap(button: Button) -> void:
	var at := get_viewport().get_final_transform() * button.get_global_rect().get_center()
	for held in [true, false]:
		var event := InputEventScreenTouch.new()
		event.position = at
		event.pressed = held
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await get_tree().process_frame
	await get_tree().process_frame

func _touch(at: Vector2, held: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.pressed = held
	event.position = at
	get_viewport().push_input(event, true)

func _capture_frame(label: String) -> void:
	if _capture.is_empty():
		return
	await RenderingServer.frame_post_draw
	_check("picture_" + label, get_viewport().get_texture().get_image().save_png(_capture.path_join(label + ".png")) == OK)

func _check(label: String, ok: bool) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("[LASER] ", label, " pass=false")
