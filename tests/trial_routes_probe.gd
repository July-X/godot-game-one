extends Node
## 同画幅、同输入跑两遍，第二遍持续扰动全局随机源。逐帧记录敌我位置与实弹。
const ROUTES := {
	"01A": ["first_card_trial_a", 550], "01B": ["first_card_trial_b", 550],
	"02A": ["offense_window_trial_v1", 2700], "02B": ["offense_window_trial", 2700],
	"03A": ["opening_trial_classic", 5400], "03B": ["opening_trial", 5400],
	"04A": ["elite_close_trial_a", 1080], "04B": ["elite_close_trial_b", 1080],
	"05": ["laser_trial", 902],
}
const Enemy := preload("res://scripts/battle/enemies/enemy.gd")
const Elite := preload("res://scripts/battle/enemies/elite.gd")
const Boss := preload("res://scripts/battle/enemies/boss/boss.gd")
const Bullet := preload("res://scripts/battle/projectiles/bullet.gd")
var _passed := 0
var _failed := 0
var _world

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	get_window().content_scale_size = Vector2i(1600 if "--wide" in args else 1280, 720)
	var isolated := FlightPaint._file.is_empty() and Leaderboard._file.is_empty()
	_check("isolated", isolated)
	if not isolated:
		push_error("试飞回放需要内存档案，已中止。")
		get_tree().quit(1)
		return
	FlightPaint.earn()
	FlightPaint.next()
	var before := [FlightPaint.station.cargo(), FlightPaint.unlocked, FlightPaint.selected, Leaderboard.get_entries()]
	get_tree().current_scene = null
	var cases := ROUTES.keys()
	if args.has("--one"):
		var index := args.find("--one") + 1
		if index >= args.size() or not ROUTES.has(args[index]):
			push_error("请用 --one 加上有效的单人航线编号，例如 03B。")
			get_tree().quit(1)
			return
		cases = [args[index]]
	for code: String in cases:
		var first := await _fly(code, false)
		var second := await _fly(code, true)
		for key in first:
			var same: bool = first[key] == second[key]
			if not same and first[key] is Array:
				var frame := 0
				while frame < mini(first[key].size(), second[key].size()) and first[key][frame] == second[key][frame]:
					frame += 1
				print("[ROUTE] ", code, " first difference in ", key, " at ", frame)
			_check(code + "_" + key, same)
		print("[ROUTE] ", code, " frames=", first.bullets.size(), " projectile_samples=", first.samples, " cards=", first.offers)
	_check("no_rewards", before == [FlightPaint.station.cargo(), FlightPaint.unlocked, FlightPaint.selected, Leaderboard.get_entries()])
	await _clock()
	await _ordinary()
	await preload("res://tests/audio_drain.gd").finish(get_tree())
	print("[ROUTE] SUMMARY pass=", _passed, " failed=", _failed)
	get_tree().quit(int(_failed > 0))

func _fly(code: String, perturb: bool) -> Dictionary:
	var scene := load("res://scenes/%s.tscn" % ROUTES[code][0]) as PackedScene
	await get_tree().physics_frame
	seed(184183 if perturb else 90220)
	_world = scene.instantiate()
	_world._spawn_mobile_controls()
	get_tree().root.add_child(_world)
	get_tree().current_scene = _world
	var trace := {"enemies": [], "bullets": [], "pilot": [], "offers": [], "samples": 0}
	var state: Dictionary = GameState._player_states["1"]
	trace.initial = [state.shoot_level, state.shoot_speed_level, state.bullet_power_level,
		state.extra_bullet_count, state.card_stacks.duplicate(), _world._player.position]
	_check(code + "_default_paint", not _world._player._feedback._paint)
	var actors := {}
	var limit: int = ROUTES[code][1]
	for tick in limit:
		if not GameState.game_running:
			break
		if perturb:
			for i in tick % 7:
				randf()
		if UpgradeDraft.has_draft(1):
			trace.offers.append([tick, UpgradeDraft.get_draft(1).cards.duplicate()])
			UpgradeDraft.choose_card(1, 0)
		# 锁定后横移，保持与题面相同的自动射击与真实碰撞。
		if tick == 92:
			_world._player._motion.handle_mobile_move(Vector2.LEFT)
		if tick == 126:
			_world._player._motion.handle_mobile_move(Vector2.ZERO)
		await get_tree().physics_frame
		if is_instance_valid(_world._player):
			trace.pilot.append([_world._player.position, GameState.current_health, GameState.shield_layers])
		var enemies := []
		for actor in get_tree().get_nodes_in_group("enemies"):
			if not actors.has(actor.get_instance_id()):
				actors[actor.get_instance_id()] = actors.size()
			var kind: int = actor.enemy_type if actor is Enemy else (8 if actor is Elite else 9)
			enemies.append([actors[actor.get_instance_id()], kind, actor.position])
			if actor is Boss:
				enemies.append([actor.get_attack_window(), actor._ultimate_laser_end])
		trace.enemies.append(enemies)
		var shots := []
		for group in ["player_bullets", "enemy_bullets"]:
			for shot in get_tree().get_nodes_in_group(group):
				if shot is Bullet:
					shots.append([shot._is_player_bullet, shot.position, shot._direction, shot._damage, shot._speed])
					trace.samples += 1
		trace.bullets.append(shots)
	_check(code + "_completed", trace.bullets.size() == limit and trace.samples > 0)
	_check(code + "_visible", GameState.flight.fixed_clock and _world._hud._score_label.text.begins_with("航线 " + code + " ·"))
	await _unload()
	return trace

func _clock() -> void:
	_world = load(GameState.TrialRoutes.SOLO["03B"]).instantiate()
	get_tree().root.add_child(_world)
	get_tree().current_scene = _world
	for i in GameState.GRAZE_THRESHOLD:
		GameState.add_graze(GameState.flight.now_msec())
	var start := GameState.flight.now_msec()
	get_tree().paused = true
	for frame in 5:
		await get_tree().physics_frame
	get_tree().paused = false
	_check("pause_stops_practice_clock", GameState.flight.now_msec() == start and GameState.get_graze_stacks() == 1)
	for frame in 123:
		await get_tree().physics_frame
	_check("graze_expires_in_flight", GameState.get_graze_stacks() == 0)
	_world.emit_hit_feedback(.3, .05, false)
	await _unload()
	_check("leaving_restores_clock", not GameState.flight.is_trial() and Engine.time_scale == 1.0)

func _ordinary() -> void:
	_world = load("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child(_world)
	get_tree().current_scene = _world
	_check("ordinary_resumes", not GameState.flight.fixed_clock and GameState.normal_growth_enabled and _world._player._feedback._paint != null
		and _world._hud._score_label.text == "总分 0")
	var cards := {}
	for i in 10:
		cards[str(UpgradeDraft.open_draft(1))] = true
		UpgradeDraft.clear_drafts()
	_check("ordinary_draws", cards.size() > 1)
	await _unload()

func _unload() -> void:
	get_tree().current_scene = null
	_world.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

func _check(label: String, passed: bool) -> void:
	if passed:
		_passed += 1
	else:
		_failed += 1
		print("[ROUTE] ", label, " pass=false")
