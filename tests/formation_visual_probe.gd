extends Node
## 同一帧内固定七架机的炮口、24 发弹尾和委托进度。
## 只拨动动画时间，实际开火与双端回执由普通敌机出招专项检查。
const Enemy := preload("res://scenes/entities/enemy.tscn")
const Bullet := preload("res://scenes/entities/bullet.tscn")
const Director := preload("res://scripts/battle/wave_director.gd")
const Strip := preload("res://scripts/ui/job_strip.gd")
const Palette := preload("res://scripts/visuals/palette.gd")
const Shield := preload("res://scripts/visuals/shield_ring.gd")
const TYPES := [0, 1, 2, 1, 2, 1, 2]
const FIRST := [1, 3, 6, 2, 3, 2, 3]
const TOTAL := [1, 3, 6, 2, 6, 3, 6]
const STEPS := 40

var _wave_director := Director.new()
var _strip := Strip.new()
var _ships := []
var _shots := []
var _rings := []
var _draws := 0
var _passed := 0
var _failed := 0

func _ready() -> void:
	add_child(_wave_director)
	add_child(_strip)
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var capture := args.size() >= 2 and args[0] == "capture"
	var graphical := DisplayServer.get_name() != "headless"
	var bench := args.has("bench")
	var wings := args.has("shield")
	_check("isolated", FlightPaint._file.is_empty() and Leaderboard._file.is_empty())
	if capture:
		_check("output", graphical and DirAccess.dir_exists_absolute(args[1]))
	if not _failed:
		RenderingServer.set_default_clear_color(Color("#102134"))
		if wings:
			_spawn_rings(2 if bench else 8)
		else:
			_spawn_formation()
		await _replay(wings, bench, args[1] if capture else "")
		if args.is_empty():
			await _check_shield_reuse()
	print("[FORMATION] SUMMARY pass=%d failed=%d" % [_passed, _failed])
	get_tree().quit(int(_failed != 0))

func _replay(wings: bool, bench: bool, folder: String) -> void:
	var graphical := DisplayServer.get_name() != "headless"
	var label := "shield" if wings else "volley"
	var samples := PackedInt32Array()
	var calls := 0
	# 取图与计时分开，先完整预热一轮，再记后三轮的耗时。
	for cycle in (4 if bench else 1):
		for frame in STEPS:
			var start := Time.get_ticks_usec()
			if wings:
				_pose_shields(frame, bench)
			else:
				_pose_formation(frame)
			if graphical:
				await RenderingServer.frame_post_draw
				if not folder.is_empty():
					var file := folder.path_join("%s-%02d.png" % [label, frame])
					_check(file, get_viewport().get_texture().get_image().save_png(file) == OK)
			await get_tree().process_frame
			if cycle > 0:
				samples.append(Time.get_ticks_usec() - start)
				calls += int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			elif not wings:
				_check_formation(frame, graphical)
	if bench:
		_report(label, samples, calls)

func _report(label: String, samples: PackedInt32Array, calls: int) -> void:
	var total := 0
	var over_33 := 0
	var over_50 := 0
	for us in samples:
		total += us
		over_33 += int(us > 33333)
		over_50 += int(us > 50000)
	samples.sort()
	var n := samples.size()
	print("[FORMATION] ", JSON.stringify({"stage": label, "frames": n, "elapsed_ms": total * 0.001,
		"p95_ms": samples[ceili(n * 0.95) - 1] * 0.001, "over_33": over_33,
		"over_50": over_50, "draws": float(calls) / n}))

func _check_formation(frame: int, graphical: bool) -> void:
	if frame == 0:
		_check("lanes", _ships.all(_counts_match))
		_check("stamp", _ships.all(func(s): return s._ordinary_visual.drawn_warning_stamp == s.attack_stamp))
		if graphical:
			_check("visible", _ships.all(func(s): return s._ordinary_visual.warning_visible_usec > 0))
	if frame == 27:
		_check("follow", _ships.filter(func(s): return s.attack_phase == s.AttackPhase.FOLLOW_THROUGH).size() == 3)
	if frame == 39:
		_check("reset", _shots.all(func(b): return b._launch_age < 0.0 and not b.ordinary_enemy_round))
		_check("retired", _ships.all(func(s): return s.attack_phase == s.AttackPhase.RECOVER and not s._ordinary_visual.warning_visible_usec))

func _counts_match(ship) -> bool:
	var index := _ships.find(ship)
	return ship.attack_angles.size() == TOTAL[index] and ship.attack_first_count == FIRST[index]

func _spawn_formation() -> void:
	_strip.position = Vector2(408, 36)
	_strip._ink = Color("#8ae5dd")
	_strip.show()
	for i in TYPES.size():
		var ship = Enemy.instantiate()
		ship.ordinary_attack = true
		ship.enemy_type = TYPES[i]
		ship.is_sentry = i in [3, 4]
		ship.position = Vector2(112 + 176 * i, 214 + 112 * (i % 2))
		ship.fixed_salvo = Vector2.DOWN.rotated((i - 3) * 0.18)
		add_child(ship)
		ship.set_physics_process(false)
		ship._ordinary_visual.set_process(false)
		_ships.append(ship)
	for i in 24:
		var shot = Bullet.instantiate()
		add_child(shot)
		shot.set_physics_process(false)
		_shots.append(shot)

func _pose_formation(frame: int) -> void:
	_strip._progress = 1.0 - frame / float(STEPS - 1)
	_strip._stamps = frame / 10
	_strip._manifest.visible = frame >= 20
	_strip.queue_redraw()
	for i in _ships.size():
		var ship = _ships[i]
		if frame == 0:
			GameState.level = 11 if i == 6 else (6 if i == 5 else 1)
			_wave_director._phase_index = Director.PHASE_SURGE if i == 6 else Director.PHASE_CREST
			ship._wobble_timer = 0.25
			ship._begin_ordinary_attack()
			ship.reset_physics_interpolation()
		if frame == 27:
			if FIRST[i] != TOTAL[i]:
				ship._set_attack_phase(ship.AttackPhase.FOLLOW_THROUGH, true)
			else:
				ship._finish_ordinary_attack(true)
		if frame == 39:
			ship._finish_ordinary_attack()
		var visual = ship._ordinary_visual
		if frame < 27:
			visual._age = ship.warning_duration() * frame / 26.0
		else:
			visual._age = ship.FOLLOW_THROUGH_SECONDS * (frame - 27) / 11.0
		visual._charge.queue_redraw()
	for i in _shots.size():
		var shot = _shots[i]
		if frame == 0:
			var pos := Vector2(112 + 96 * (i % 12), 480 + 132 * (i / 12))
			shot.setup(pos, i * TAU / 24, 1.0, false, 1, [_ships[0].SPEED_FAST, _ships[0].SPEED_MID, _ships[0].SPEED_SLOW][i % 3])
			shot.modulate = [Palette.ENEMY_BULLET_FAST, Palette.ENEMY_BULLET_MID, Palette.ENEMY_BULLET_SLOW][i % 3]
			shot.begin_ordinary_flight(1)
		if frame == 39:
			shot.reset()
		else:
			shot._launch_age = (frame % 20) * shot.LAUNCH_TIME / 19.0
			shot.queue_redraw()

func _spawn_rings(count: int) -> void:
	for i in count:
		var craft := Node2D.new()
		add_child(craft)
		craft.position = Vector2(172 + (i % 4) * 312, 160 + (i / 4) * 350)
		var ring := Shield.new()
		ring.setup([10, 6, 3, 1][i % 4], 10, i >= count / 2)
		craft.add_child(ring)
		ring.set_process(false)
		_rings.append(ring)

func _pose_shields(frame: int, bench: bool) -> void:
	for i in _rings.size():
		var ring = _rings[i]
		if bench:
			ring._process(1.0 / 60.0)
			continue
		var craft := ring.get_parent() as Node2D
		craft.rotation = 0.094 * frame + i * 0.22
		craft.reset_physics_interpolation()
		ring.visible = frame != 23
		if frame == 29:
			ring.setup(2, 10, i < 4)
		if frame == 39:
			ring.setup(0, 10, i < 4)
		ring._process(0.0 if frame == 0 else 0.05)

func _check_shield_reuse() -> void:
	var ring := Shield.new()
	ring.setup(10, 10, false)
	for part in [ring] + ring.get_children():
		part.draw.connect(func(): _draws += 1)
	add_child(ring)
	ring.set_process(false)
	await get_tree().process_frame
	var layers := _draws
	# 匿名绘制节点会改变回放中增援机的自动编号。
	_check("shield_layers", layers == 4 and ring.has_node("LeftGlint")
		and ring.has_node("RightGlint") and ring.has_node("Tips"))
	ring._process(0.18)
	await get_tree().process_frame
	_check("contract", _draws == layers * 2)
	ring._process(0.08)
	await get_tree().process_frame
	_check("settled", _draws == layers * 3)
	ring._process(0.40)
	await get_tree().process_frame
	_check("retained", _draws == layers * 3)
	ring.setup(2, 10, true)
	await get_tree().process_frame
	_check("resize", _draws == layers * 4 and is_equal_approx(ring._strength, 0.2))
	ring.setup(0, 10, true)
	await get_tree().process_frame
	_check("spent", _draws == layers * 5 and is_zero_approx(ring._strength))
	var parts := ring.get_children()
	ring.queue_free()
	await get_tree().process_frame
	_check("released", parts.all(func(p): return not is_instance_valid(p)))

func _check(label: String, passed: bool) -> void:
	if passed:
		_passed += 1
	else:
		_failed += 1
		print("[FORMATION] FAIL ", label)
