extends Node

## 等级、已遇精英数、齐射、射速、威力。首发后不再干预战斗结算。
const BUILDS := {
	"early": [3, 0, 1, 2, 2],
	"mid": [12, 9, 7, 10, 12],
	"late": [30, 40, 10, 15, 26],
	"parallel": [30, 40, 7, 15, 26],
	"plain": [30, 40, 10, 15, 26],
}
var battle
var pilot
var mode := "mid"
var elapsed := 0.0
var broken := -1.0
var volleys := 0
var last_cooldown := 0.0
var ring := false
var predicted := false
var running := false


func _ready() -> void:
	_start.call_deferred()


func _start() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size():
		mode = args[0]
	seed(73119)
	battle = preload("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child(battle)
	get_tree().current_scene = battle
	battle._wave_director._cooldown = 35.0
	battle._asteroid_timer = 35.0
	pilot = battle._player
	pilot.set_process_unhandled_input(false)
	pilot._motion.mobile_mode = true
	pilot.position = Vector2(640, 510)
	pilot.reset_physics_interpolation()
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	var build: Array = BUILDS[mode]
	GameState.level = build[0]
	GameState.elite_encounter_count = build[1]
	GameState.main_cannon_calibrated = true
	GameState.kills_for_next_level = 10 + GameState.level * 5
	var state := GameState._state(1)
	state.shoot_level = build[2]
	state.shoot_speed_level = build[3]
	state.bullet_power_level = build[4]
	GameState._sync_local_view()
	if mode not in ["early", "plain"]:
		GameState.apply_card(1, "homing")
		GameState.apply_card(1, "splash")
	var gap := GameState.elite_kill_threshold()
	GameState.total_kills = gap - 1
	GameState.add_kill(1)
	await get_tree().process_frame
	var elite = battle._elite
	if not is_instance_valid(elite):
		get_tree().quit(1)
		return
	last_cooldown = elite._shoot_timer
	print("[PACE] ", mode, " gap=", gap, " durability=", elite._max_shield + elite._max_health,
		" dps=", GameState.steady_cannon_dps(1, false))
	running = true


func _physics_process(delta: float) -> void:
	if not running:
		return
	elapsed += delta
	var elite = battle._elite
	if not is_instance_valid(elite) or elapsed > 30.0:
		running = false
		var ok := broken > 0 and elapsed < 30.0
		if mode != "early":
			ok = ok and elapsed >= 5.0 and elapsed <= 16.0 and volleys >= 3 and ring
		print("[PACE] ", mode, " break=", snappedf(broken, 0.01), " end=", snappedf(elapsed, 0.01),
			" volleys=", volleys, " ring=", ring, " predicted=", predicted,
			" hp=", GameState.get_current_health(), " pass=", ok)
		await get_tree().create_timer(0.45).timeout
		# 战场仍会自动射击。先卸下场景，避免停止声音后又开始播放。
		preload("res://tests/audio_drain.gd").quit_after_scene(get_tree(), int(not ok))
		return
	if elite._shield <= 0 and broken < 0:
		broken = elapsed
	if elite._shoot_timer > last_cooldown:
		volleys += 1
		ring = ring or elite._counter_ring_fired
		predicted = predicted or (elite._angry_mode and (elite._counterattack or elite._phase_b_timer <= 0))
	last_cooldown = elite._shoot_timer
	# 小幅推杆跟踪目标，让平行弹道有机会全部打中。
	pilot._motion.handle_mobile_move(pilot.position.direction_to(elite.position) * 0.13)
