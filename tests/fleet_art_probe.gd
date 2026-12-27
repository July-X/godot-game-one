extends Node
## 固定 60Hz 的实弹回放。锁定目标位置和输入，只从生产场景读取弹体、护盾和轨迹。
const MAIN := preload("res://scenes/main.tscn")
const ELITE := preload("res://scenes/entities/elite.tscn")
const LASER := preload("res://scripts/battle/projectiles/laser_bolt.gd")
const MISSILE := preload("res://scripts/battle/projectiles/homing_missile.gd")
const BLOOM := preload("res://scripts/visuals/scatter_bloom.gd")
const ARC := preload("res://scripts/visuals/lightning_line.gd")
const Palette := preload("res://scripts/visuals/palette.gd")

var _out := ""
var _passed := 0
var _failed := 0
var _main
var _pilot
var _gun
var _elite
var _first_frame: int
var _chains := 0

func _ready() -> void:
	call_deferred("_run")

func _process(_delta: float) -> void:
	# 命中定格以墙钟计时，录制与无窗口复跑统一按物理帧推进。
	if is_instance_valid(_main):
		_main._hitstop_left = 0
		Engine.time_scale = 1.0

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "capture":
		_out = args[1]
	seed(1121)
	_main = MAIN.instantiate()
	get_tree().root.add_child(_main)
	get_tree().current_scene = _main
	_main._wave_director._cooldown = 90
	_main._asteroid_timer = 90
	_pilot = _main._player
	_pilot.set_process_unhandled_input(false)
	_pilot._motion.mobile_mode = true
	_pilot.position = Vector2(640, 514)
	_pilot.reset_physics_interpolation()
	_gun = _pilot._combat
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_first_frame = Engine.get_physics_frames()
	get_tree().node_added.connect(_watch_arcs)
	# 生成各档机身，检查每档仍沿用机腹判定和双引擎。
	var hulls := {}
	for index in 5:
		GameState.level = 1 + 5 * index
		_pilot._feedback.update_appearance()
		var sprite: Sprite2D = _pilot.get_node("Sprite2D")
		hulls[hash(sprite.texture.get_image().get_data())] = true
		_check("tier_%d_sockets" % (index + 1), _pilot.get_node("EngineGlow").position == Vector2(0, 32)
			and _pilot.get_node("CollisionShape2D").shape.radius == 12.0)
	_check("five_distinct_hulls", hulls.size() == 5)
	GameState._state(1).shoot_level = 10
	GameState.set_shield_layers(1, GameState.get_shield_max_hp(1))
	_pilot._feedback.update_appearance()
	_elite = ELITE.instantiate()
	_elite.set_target(_pilot)
	_elite.set_difficulty(1.0)
	_elite.position = Vector2(640, 149)
	_elite.rotation = PI
	_main.add_child(_elite)
	_elite.set_physics_process(false)
	for i in 6:
		var x: float = [253, 376, 504, 776, 904, 1027][i]
		var enemy = _main._spawn_enemy_at(i % 3, Vector2(x, 183 + 45 * (i % 2)), 8, false)
		enemy.set_physics_process(false)
		enemy.rotation = enemy.position.angle_to_point(_pilot.position) + PI * 0.5
		for j in 5:
			var angle := PI * 0.39 + j * 0.055 * PI
			enemy._spawn_enemy_bullet(enemy.position + Vector2.from_angle(angle) * 32.0, angle,
				1.0, 380.0, Palette.ENEMY_BULLET_SLOW)
	await _at(2)
	var bar: Control = _elite.get_node("HealthBar")
	_check("meter_stays_above_rotated_hull", is_zero_approx(bar.get_global_transform().get_rotation())
		and bar.global_position.y < _elite.global_position.y)
	_check("real_volley_ports", _gun._ports.size() == GameState.get_bullet_count(1))
	_check("shield_below_danger", _pilot.get_node("ShieldContainer").get_child(0).z_index < 0)
	await _snap("volley")
	await _at(18)
	_elite._attack_narrow_fan()
	await _at(37)
	_check("real_scatter", GameState.use_skill(1))
	await _at(42)
	_check("bloom_below_danger", _count_behind(BLOOM) == 1)
	_check("real_laser", GameState.use_laser(1))
	await _at(50)
	_check("three_lances", _count_behind(LASER) == 3)
	_check("two_seekers", _count_behind(MISSILE) == 2 and _gun._missile_pods.size() == 2)
	await _snap("barrage")
	await _at(57)
	_check("bloom_finished", _count_behind(BLOOM) == 0)
	while _chains == 0 and Engine.get_physics_frames() - _first_frame < 78:
		await get_tree().physics_frame
	_check("chain_emitted", _chains > 0 and _count_behind(ARC) > 0)
	await get_tree().physics_frame
	await _snap("chain")
	await _at(78)
	var origin: Vector2 = _pilot.global_position
	_pilot._action_router.request_touch_dash(Vector2.RIGHT)
	await _at(87)
	var wake = _pilot.get_node("FlightWake")
	_check("dash_tracks_actual_path", _pilot.is_dash_invincible() and wake._poses.size() > 2
		and wake._poses.front().origin.is_equal_approx(origin)
		and wake._poses.back().origin.is_equal_approx(_pilot.global_position) and wake.z_index < 0)
	await _snap("dash")
	await _at(116)
	_check("wake_released", wake._poses.size() <= 1 and is_zero_approx(wake._boost))
	_pilot._motion.handle_mobile_move(Vector2(-0.44, -0.72))
	await _at(139)
	_pilot._motion.handle_mobile_move(Vector2.ZERO)
	if is_instance_valid(_elite):
		_elite.take_damage(_elite.get_network_shield())
	await _at(145)
	_check("elite_exposed", is_instance_valid(_elite) and not _elite._shield_circle.visible)
	await _snap("break")
	await _at(170)
	if is_instance_valid(_elite):
		_elite.take_damage(_elite.get_network_health())
	await _at(176)
	_check("elite_defeated", not is_instance_valid(_elite))
	await _snap("rupture")
	await _at(212)
	_check("no_lingering_lightning", _main.get_children().all(func(node): return not node is ARC))
	print("[FLEET] SUMMARY pass=%d failed=%d" % [_passed, _failed])
	preload("res://tests/audio_drain.gd").quit_after_scene(get_tree(), int(_failed > 0))

func _watch_arcs(node: Node) -> void:
	if node is ARC:
		_chains += 1

func _count_behind(script: Script) -> int:
	var count := 0
	for child in _main.get_children():
		if child.get_script() == script and child.z_index < 0:
			count += 1
	return count

func _at(tick: int) -> void:
	while Engine.get_physics_frames() - _first_frame < tick:
		await get_tree().physics_frame

func _snap(label: String) -> void:
	if _out.is_empty():
		return
	await RenderingServer.frame_post_draw
	var frame := get_viewport().get_texture().get_image()
	_check(label + "_saved", frame.save_png(_out.path_join(label + ".png")) == OK)

func _check(label: String, ok: bool) -> void:
	print("[FLEET] %s pass=%s" % [label, ok])
	_passed += int(ok)
	_failed += int(not ok)
