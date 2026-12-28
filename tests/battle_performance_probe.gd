extends Node
## 用固定物理步长复播实弹。耗时取墙钟，与游戏的 delta 分开。
const TITLE := "res://scenes/ui/title_screen.tscn"
const MAIN := "res://scenes/main.tscn"
const SEED := 122701
var _world
var _launch
var _failed := 0
var _peak := 0
var _shots := 0
var _hits := 0
var _steer_tick := 0

func _ready() -> void:
	process_priority = 100
	_run.call_deferred()

func _process(_delta: float) -> void:
	# 和战斗画面复跑保持一致。命中定格按墙钟计时，会让快慢两台机器的事件帧不同。
	if is_instance_valid(_world):
		_world._hitstop_left = 0.0
		Engine.time_scale = 1.0

func _run() -> void:
	_check(FlightPaint._file.is_empty() and Leaderboard._file.is_empty(), "isolated")
	if _failed:
		get_tree().quit(1)
		return
	var args := OS.get_cmdline_user_args()
	if args.has("preload"):
		var released := await _check_preload_release()
		print("[PERF] preload released=", released)
		print("[PERF] SUMMARY pass=%d failed=%d" % [released, _failed])
		get_tree().quit(int(_failed != 0))
		return
	if args.size() == 2 and args[0] == "hulls":
		await _capture_hulls(args[1])
		return
	if DisplayServer.get_name() == "headless":
		get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
		get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
		get_window().content_scale_size = Vector2i(1280, 720)
	get_tree().current_scene = null
	if get_tree().change_scene_to_file(TITLE) != OK:
		get_tree().quit(1)
		return
	await get_tree().scene_changed
	var title_at := Time.get_ticks_usec()
	# 测试场景已占用启动帧。为标题重放同一次战斗预载，兼容 1.5.0 及更早基线。
	_launch = get_node_or_null("/root/FlightLaunch")
	if not _launch:
		_launch = GameState.get("launch")
	if _launch:
		_launch.prepare()
	if args.has("detour"):
		get_tree().current_scene.get_node("Menu/BtnOutpost").pressed.emit()
		await get_tree().scene_changed
		var station := get_tree().current_scene
		_check(station.scene_file_path == "res://scenes/ui/outpost.tscn", "station_during_load")
		station.get_node("Board/Back").pressed.emit()
		await get_tree().scene_changed
	if args.has("dwell"):
		var until := Time.get_ticks_msec() + 3000
		while Time.get_ticks_msec() < until:
			await get_tree().process_frame
			OS.delay_msec(8)
	var opening := args.has("first-wave")
	if opening:
		await _frames(2)
	else:
		await _frames(30)
		await _measure("title", 120)
	var start_orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var title_nodes := get_tree().get_node_count()
	var flights := 20 if args.has("soak") else 3
	if args.has("entry") or opening or args.has("elite"):
		flights = 1
	for run in flights:
		if not await _enter(run, opening):
			get_tree().quit(1)
			return
		if args.has("entry") or opening:
			# 两段都记，防止等待被挪到标题出现之前。
			_report("startup", {"title_ms": title_at * .001, "active_ms": Time.get_ticks_usec() * .001})
			if opening:
				await _first_wave()
		elif args.has("elite"):
			await _elite_broadside()
		elif run == 0:
			await _battle()
		elif run == 1:
			await _collect()
		else:
			await _frames(90)
		_world._hud.menu.return_home()
		await get_tree().scene_changed
		await _frames(8)
		_report("return%d" % run, {})
		# 直接按下出击时首屏遮罩可能还在，返航时不会再显示。
		_check(get_tree().get_node_count() == title_nodes or
			(opening and get_tree().get_node_count() == title_nodes - 1), "title_nodes")
		_check(Pool._active.is_empty() and get_tree().current_scene.scene_file_path == TITLE
			and not GameState.game_running and Leaderboard.get_entries().is_empty(), "clean_return")
	_check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) <= start_orphans, "no_orphans")
	print("[PERF] SUMMARY failed=%d" % _failed)
	await preload("res://tests/audio_drain.gd").finish(get_tree())
	get_tree().quit(int(_failed != 0))

## 每次启动只预读一次。用独立加载器复现连续启动，不让战场或音乐引用掩盖释放问题。
func _check_preload_release() -> int:
	const ROUNDS := 36
	const TRACKED := [
		MAIN, "res://scenes/ui/lobby.tscn", "res://scenes/ui/outpost.tscn",
		"res://assets/background/outpost.png", "res://assets/sprites/ui/outpost.png",
	]
	var loader_script := load("res://scripts/ui/launch_scenes.gd") as GDScript
	for lap in ROUNDS:
		var loader = loader_script.new()
		add_child(loader)
		loader.prepare()
		var deadline := Time.get_ticks_msec() + 15000
		while loader.waiting_for(MAIN) and Time.get_ticks_msec() < deadline:
			await get_tree().process_frame
		_check(loader._held.has(MAIN) and not loader.is_processing(), "preload_ready_%d" % lap)
		# 先确认真的读到，再查释放。否则删掉预读也能过检查。
		for path: String in TRACKED:
			_check(ResourceLoader.has_cached(path), "preload_missing_%d %s" % [lap, path])
		loader.release()
		loader.queue_free()
		await _frames(2)
		deadline = Time.get_ticks_msec() + 250
		while TRACKED.any(ResourceLoader.has_cached) and Time.get_ticks_msec() < deadline:
			await get_tree().process_frame
		for path: String in TRACKED:
			_check(not ResourceLoader.has_cached(path), "preload_release_%d %s" % [lap, path])
		if _failed:
			return lap
	return ROUNDS

func _capture_hulls(path: String) -> void:
	# 与测速分开运行，避免提前加载敌人。每行固定一种攻击阶段，包含倾斜和旋转的外形。
	var scene := load("res://scenes/entities/enemy.tscn") as PackedScene
	var ring: Node2D
	for row in 4:
		for column in 6:
			var ship = scene.instantiate()
			ship.ordinary_attack = true
			ship.enemy_type = [0, 1, 2, 1, 2, 0][column]
			ship.is_sentry = column in [3, 4]
			ship.is_transport = column == 5
			ship.position = Vector2(110 + column * 210, 80 + row * 180)
			ship.scale = Vector2.ONE * 2.0
			ship.attack_phase = row
			ship.attack_first_count = 2
			ship.attack_angles = PackedFloat32Array([1.4, 1.7])
			ship.attack_origin = ship.position
			ship.attack_release = row == 3
			add_child(ship)
			ship.rotation = [0.0, .58, -.82, PI][row]
			ship.get_node("HealthBar").hide()
			ship.set_physics_process(false)
			ship._ordinary_visual._flight_time = .73
			ship._ordinary_visual.set_process(false)
			if row == 0 and column == 2:
				ring = ship._ordinary_visual
			ship.reset_physics_interpolation()
	await _frames(3)
	await RenderingServer.frame_post_draw
	var picture := get_viewport().get_texture().get_image()
	# 复用同一帧的机型，机身阴影不能随着重画次数漂移。
	for repeat in 3:
		for ship in get_tree().get_nodes_in_group("enemies"):
			ship._ordinary_visual.queue_redraw()
		await RenderingServer.frame_post_draw
	_check(picture.get_data() == get_viewport().get_texture().get_image().get_data(), "stationary_hulls")
	# 两个时刻使用同一帧尾焰，防止只变了火焰也被误判为旋臂在动。
	var jet_frame: int = ring._jet_frame
	if not is_instance_valid(ring._ring_hub):
		_check(false, "missing_ring_hub")
		get_tree().quit(1)
		return
	var refreshed := [false]
	ring._ring_hub.draw.connect(func(): refreshed[0] = true)
	for time in [1.17, .73]:
		ring._flight_time = time
		ring.queue_redraw()
		await RenderingServer.frame_post_draw
		_check(ring._jet_frame == jet_frame, "same_ring_jet")
		var restored := picture.get_data() == get_viewport().get_texture().get_image().get_data()
		_check(restored == (time == .73), "ring_rotation_%s" % time)
	_check(not refreshed[0], "stationary_hub")
	_check(picture.save_png(path) == OK, "capture")
	get_tree().quit(int(_failed != 0))

func _enter(run: int, opening := false) -> bool:
	seed(SEED)
	var start := Time.get_ticks_usec()
	var title := get_tree().current_scene
	title.get_node("Menu/BtnSingle").pressed.emit()
	if run == 0 and OS.get_cmdline_user_args().has("detour"):
		title.get_node("Menu/BtnTrials").pressed.emit()
		title.get_node("Menu/BtnMultiplayer").pressed.emit()
		_check(title.get_node("Menu").visible, "first_press_wins")
	# 固定步长下空转几千帧只需几十毫秒，给实际文件读取线程留出时间。
	while DisplayServer.get_name() == "headless" and _launch and _launch.waiting_for(MAIN):
		OS.delay_msec(2)
		await get_tree().process_frame
	await get_tree().scene_changed
	_world = get_tree().current_scene
	if _launch:
		_check(not _launch.waiting_for(MAIN) and _launch._held.is_empty(), "warmup_released")
		if _launch is Node:
			_check(not _launch.is_processing(), "warmup_poll_stopped")
	if _world.scene_file_path != MAIN or not is_instance_valid(_world._player):
		_check(false, "entry")
		return false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_world._player.set_process_unhandled_input(false)
	_world._player._motion.mobile_mode = true
	_world._spawn_mobile_controls()
	var stick := _world.get_node("MobileControls") as CanvasLayer
	if not stick.move_input.is_connected(_world._player._motion.handle_mobile_move):
		stick.move_input.connect(_world._player._motion.handle_mobile_move)
	_world._hud._layout_battle_hud()
	_world._hud._update_platform_hints()
	if opening:
		_world._wave_director._rng.seed = SEED
	else:
		_world._wave_director._cooldown = INF
	var direct := opening or OS.get_cmdline_user_args().has("entry")
	if not direct:
		_world._asteroid_timer = INF
	_world._jobs.left = 90.0
	_world._player._invincible_timer = 1000.0
	# 擦弹加速按真实时间衰减。对照时固定主炮间隔，防止耗时影响下一轮出弹量。
	_world._player._graze_area.monitoring = false
	await _frames(2)
	_report("entry%d" % run, {"elapsed_ms": (Time.get_ticks_usec() - start) / 1000.0})
	if direct:
		_check(get_tree().has_group("asteroids"), "first_asteroid")
	return true

func _first_wave() -> void:
	# 用正常帧率启动，首波按真实导演出场。首帧就推杆，排除后台加载阻塞移动和射击。
	var at := Time.get_ticks_usec()
	var previous := at
	var worst := 0
	var start_x: float = _world._player.position.x
	var moved := 0
	var shot := 0
	var touch := InputEventScreenTouch.new()
	touch.position = Vector2(160, 520)
	touch.pressed = true
	get_viewport().push_input(touch, true)
	var drag := InputEventScreenDrag.new()
	drag.position = touch.position + Vector2(84, 0)
	get_viewport().push_input(drag, true)
	while Time.get_ticks_usec() - at < 6000000:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var step := now - previous
		worst = maxi(worst, step)
		previous = now
		if moved == 0 and _world._player.position.x > start_x:
			moved = now - at
			touch.pressed = false
			get_viewport().push_input(touch, true)
		if shot == 0 and get_tree().has_group("player_bullets"):
			shot = now - at
		if get_tree().has_group("enemies"):
			_report("first_wave", {"spawn_ms": (now - at) * .001, "spawn_frame_ms": step * .001,
				"worst_ms": worst * .001, "moved_ms": moved * .001, "shot_ms": shot * .001})
			_check(moved > 0 and shot > 0 and _world._player.velocity.is_zero_approx(), "ready_before_wave")
			return
	_check(false, "first_wave_missing")

## 复现连续飞行中朝两侧射击的三级精英战。保留正常转向、闪避、瞄准与弹道。
func _elite_broadside() -> void:
	GameState.level = 3
	GameState.elite_encounter_count = 0
	GameState.main_cannon_calibrated = true
	GameState.kills_for_next_level = 25
	var state := GameState._state(1)
	state.shoot_level = 2
	state.shoot_speed_level = 5
	state.bullet_power_level = 5
	GameState._sync_local_view()
	_world._player.position = NetworkManager.battle_size(_world) * Vector2(0.36, 0.72)
	_world._player.reset_physics_interpolation()
	_world._spawn_elite()
	_steer_tick = 0
	get_tree().physics_frame.connect(_steer_elite)
	await _frames(120)
	await _measure("elite", 300)
	get_tree().physics_frame.disconnect(_steer_elite)

func _steer_elite() -> void:
	# 连续飞行每 480 毫秒换一次方向。固定为 29 个物理步，避免机器快慢改变开火时机。
	const AXES := [0.16, 0.82, -0.84, -0.84, 0.84, -0.16, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	if _steer_tick % 29 == 0:
		var x: float = AXES[floori(_steer_tick / 29.0) % AXES.size()]
		_world._player._motion.handle_mobile_move(Vector2(x, 0))
	_steer_tick += 1

func _battle() -> void:
	await _frames(60)
	await _measure("cruise", 300)
	# 固定靶机使同屏数量不受击杀影响，仍由真实碰撞、贯穿、追踪和反弹结算。
	var width: float = NetworkManager.battle_size(_world).x
	for i in 20:
		var enemy = _world._spawn_enemy_at(i % 3, Vector2(width * (.05 + (i % 10) * .1), 92 + floori(i / 10.0) * 102))
		enemy.health = 100000
		enemy.set_physics_process(false)
	var state := GameState._state(1)
	state.shoot_speed_level = GameState.RATE_CAP
	state.shoot_level = GameState.SPREAD_CAP
	state.extra_bullet_count = 7
	GameState.apply_card(1, "pierce")
	GameState.apply_card(1, "pierce")
	await _frames(140)
	await _measure("barrage", 420, true)
	_check([_shots, _hits, _peak] == [1440, 1362, 416], "barrage_workload")
	GameState.apply_card(1, "homing")
	await _frames(140)
	await _measure("homing", 420, true)
	_check([_shots, _hits, _peak] == [1440, 2874, 454] and GameState.get_bullet_homing(1), "homing_workload")
	state.shoot_speed_level = 1
	state.shoot_level = 1
	state.extra_bullet_count = 0
	state.card_stacks = {}
	_world._spawn_boss(5)
	var boss = _world._boss
	boss.set_physics_process(false)
	boss.position = Vector2(width * .5, 187)
	boss.reset_physics_interpolation()
	boss._start_ultimate_laser()
	boss.set_physics_process(true)
	await _frames(122)
	_check(is_instance_valid(boss) and boss._ultimate_laser_firing, "beam")
	_world._player.position.x += 330
	_world._player.reset_physics_interpolation()
	await _frames(12)
	await _measure("beam", 300)
	_check(GameState.game_running and is_instance_valid(boss), "alive")
	_check(_world._hud._powerup_display.get_child_count() == 3, "bonus_header_cleared")
	# 单独保留上面的低火力对照。这里让光束持续时也有高射速、追踪和破盾火花。
	# 靶舰与前两段靶机一样留足耐久，避免提前破盾让某一轮少画几秒。
	boss._max_shield_hp = 100000.0
	boss._shield_hp = boss._max_shield_hp
	state.shoot_speed_level = GameState.RATE_CAP
	state.shoot_level = GameState.SPREAD_CAP
	state.extra_bullet_count = 7
	GameState.apply_card(1, "homing")
	await _frames(70)
	await _measure("crossfire", 300, true)
	_check(boss._ultimate_laser_firing and boss.get_shield_hp() == 99452
		and [_shots, _hits, _peak] == [1024, 128, 529], "crossfire_workload")

func _collect() -> void:
	var samples := PackedInt64Array()
	var added := [0]
	var observe := func(node: Node) -> void:
		if node is Control and _world._hud._powerup_display.is_ancestor_of(node):
			added[0] += 1
	get_tree().node_added.connect(observe)
	# 连续拾取，含满级后的补给和不会改变火力条的回复。
	for pick in 48:
		var start := Time.get_ticks_usec()
		GameState.collect_powerup(["spread", "speed", "power", "heal"][pick % 4])
		samples.append(Time.get_ticks_usec() - start)
		await _frames(3)
	get_tree().node_added.disconnect(observe)
	samples.sort()
	_report("pickups", {"p50_us": samples[24], "p95_us": samples[45], "controls": added[0]})
	_check(GameState.get_shoot_level() == mini(13, GameState.SPREAD_CAP)
		and GameState.get_shoot_speed_level() == mini(13, GameState.RATE_CAP)
		and GameState.get_bullet_power_level() == mini(13, GameState.POWER_CAP), "growth")

func _fire_row() -> void:
	var width: float = NetworkManager.battle_size(_world).x
	for i in 16:
		var shot = Pool.acquire("bullet", _world._bullet_scene)
		_world.add_child(shot)
		shot.setup(Vector2(width * (i + .5) / 16.0, 64), PI / 2, 1, false, 1, 246.0)

func _observe(node: Node) -> void:
	match node.scene_file_path:
		"res://scenes/entities/bullet.tscn": _shots += 1
		"res://scenes/effects/hit_effect.tscn": _hits += 1

func _measure(stage: String, count: int, volleys := false) -> void:
	_peak = 0
	_shots = 0
	_hits = 0
	var samples := PackedInt64Array()
	samples.resize(count)
	var draws := 0
	var slow_indices := PackedInt32Array()
	var rendered := Engine.get_frames_drawn()
	get_tree().node_added.connect(_observe)
	var start := Time.get_ticks_usec()
	var last := start
	for frame in count:
		if volleys and frame % 16 == 0:
			_fire_row()
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		samples[frame] = now - last
		last = now
		_peak = maxi(_peak, Pool._active.size())
		draws += int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	get_tree().node_added.disconnect(_observe)
	# 采样结束后再整理慢帧，保留阶段内帧号，便于核对尖峰是否总出现在同一波齐射。
	var worst := 0
	for i in count:
		if samples[i] > 16667:
			slow_indices.append(i)
		if samples[i] > samples[worst]:
			worst = i
	samples.sort()
	var remaining := 0
	for enemy in get_tree().get_nodes_in_group("ordinary_enemies"):
		remaining += enemy.health
	if stage == "crossfire":
		remaining = roundi(_world._boss.get_shield_hp())
	elif stage == "elite":
		remaining = _world._elite._shield if is_instance_valid(_world._elite) else -1
		_check(remaining > 0 and _world._elite._shield_circle.is_visible_in_tree(), "elite_visible")
		if get_viewport().get_visible_rect().size == Vector2(1280, 720):
			_check([_shots, _hits, _peak, remaining] == [64, 2, 27, 94], "elite_workload")
	elif volleys:
		_check(remaining == (1994012 if stage == "barrage" else 1979204), stage + "_damage")
	_report(stage, {"frames": count, "rendered": Engine.get_frames_drawn() - rendered, "over_budget": slow_indices.size(),
		# 沿用本机诊断的严格大于阈值。用首尾差排除预热和整理统计的时间。
		"elapsed_ms": (last - start) * .001, "over_33": count - samples.bsearch(33334),
		"over_50": count - samples.bsearch(50001),
		"slow_indices": slow_indices, "max_index": worst,
		"peak_active": _peak, "shots": _shots, "hits": _hits, "hp": remaining,
		"draws": snappedf(float(draws) / count, .1), "p50_ms": samples[count / 2] * .001,
		"p95_ms": samples[ceili(count * .95) - 1] * .001, "p99_ms": samples[ceili(count * .99) - 1] * .001,
		"max_ms": samples[-1] * .001})

func _report(stage: String, data: Dictionary) -> void:
	data.stage = stage
	data.nodes = get_tree().get_node_count()
	data.sync_sequence = GameState._sync_sequence
	data.orphans = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	data.static_mib = snappedf(OS.get_static_memory_usage() / 1048576.0, .01)
	print("[PERF] ", JSON.stringify(data))

func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame

func _check(ok: bool, label: String) -> void:
	if not ok:
		print("[PERF] failed ", label)
		_failed += 1
