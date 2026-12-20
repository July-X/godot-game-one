extends Node
## 同阵型录制。只安排入场和输入，锁定、射击、掉血与击毁走实际战斗。
const MAIN := preload("res://scenes/main.tscn")
var battle
var pilot
var start := -1
var fired := 0
var peak := 0
var dashed := false
var beam_test := false
var escape_tick := -1


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(47681)
	battle = MAIN.instantiate()
	get_tree().root.add_child(battle)
	get_tree().current_scene = battle
	battle._wave_director._cooldown = 30.0
	battle._asteroid_timer = 30.0
	pilot = battle._player
	pilot.set_process_unhandled_input(false)
	pilot._motion.mobile_mode = true
	pilot.position = Vector2(640, 535)
	pilot.reset_physics_interpolation()
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	start = Engine.get_physics_frames()
	get_tree().node_added.connect(_observe)
	beam_test = OS.get_cmdline_user_args().has("beam")
	if beam_test:
		battle._spawn_boss(5)
		battle._boss._stop_entry_motion()
		battle._boss.position = Vector2(640, 160)
		battle._boss.reset_physics_interpolation()
		battle._boss._start_ultimate_laser()
		return
	for i in 8:
		var foe = battle._spawn_enemy_at([1, 2, 0, 1, 1, 0, 2, 1][i],
			Vector2(169 + 134*i, 182 + (i % 2)*87))
		foe._shoot_timer = 0.76 + 0.03*(i % 3)


func _observe(node: Node) -> void:
	if node.scene_file_path == "res://scenes/entities/bullet.tscn":
		fired += 1


func _physics_process(_delta: float) -> void:
	if start < 0:
		return
	var tick := Engine.get_physics_frames() - start
	if beam_test:
		_escape(tick)
		return
	var preparing := 0
	for enemy in get_tree().get_nodes_in_group("ordinary_enemies"):
		if enemy.attack_phase == enemy.AttackPhase.PREPARE:
			preparing += 1
	if preparing > peak:
		peak = preparing
		print("[FLIGHT] tick=", tick, " preparing=", peak)
	var t := tick / 60.0
	var target := Vector2(640 + 258*sin(t*1.32), 500 + 78*cos(t*1.9))
	pilot._motion.handle_mobile_move((target - pilot.position).limit_length(72) / 72)
	if tick >= 73 and not dashed:
		pilot.request_touch_dash()
		dashed = true
	if tick == 180:
		pilot.request_action("laser")
	if tick == 248:
		pilot.request_action("skill")
	if tick >= 390:
		start = -1
		print("[FLIGHT] peak=", peak, " shots=", fired, " health=", GameState.get_current_health(),
			" kills=", GameState.total_kills)
		get_tree().quit(int(peak < 5 or fired < 8))


func _escape(tick: int) -> void:
	# 等真实判定进入亮芯才开始计时，避免仅凭画面估计接触时长。
	var boss = battle._boss
	var contact: float = boss._core_exposure.get(1, 0.0)
	if escape_tick < 0 and contact >= 0.18:
		escape_tick = tick
		print("[FLIGHT] core_seconds=", contact, " dash_tick=", tick)
		pilot._motion.handle_mobile_move(Vector2.RIGHT)
		pilot.request_touch_dash()
	if escape_tick > 0:
		var elapsed := tick - escape_tick
		if elapsed == 30:
			pilot._motion.handle_mobile_move(Vector2.ZERO)
		if elapsed == 60 or elapsed == 154:
			battle.spawn_powerup_at("bomb", pilot.global_position + Vector2(200, -90))
	if tick >= 410:
		start = -1
		var survived: bool = GameState.get_current_health() > 0 and boss._core_exposure.is_empty()
		print("[FLIGHT] escaped=", survived, " shield=", boss.get_shield_hp(), " hull=", boss.get_network_health())
		get_tree().quit(int(escape_tick < 0 or not survived))
