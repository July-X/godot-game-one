extends Node
## 用同一组机师依次检查耐久上下限、双人换位和亮芯连续接触。
const BOSS := preload("res://scenes/entities/boss.tscn")
const ELITE := preload("res://scenes/entities/elite.tscn")
var passed := 0
var failed := 0

class Pilot extends Node2D:
	var hp := 50
	var dashing := false

	func force_kill() -> void:
		hp = 0

	func take_damage(amount: int) -> void:
		hp -= amount

	func is_dash_invincible() -> bool:
		return dashing


func _ready() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	print("[BALANCE] ", label, " pass=", ok)
	if ok:
		passed += 1
	else:
		failed += 1


func _run() -> void:
	_check_launch()
	_check_cadence()
	_check_splash()
	var elite = ELITE.instantiate()
	var boss = BOSS.instantiate()
	add_child(elite)
	add_child(boss)
	var state := GameState._state(1)
	for build in [[50, 1, 1, 1], [250, 1, 1, 1], [50, 10, 15, 15], [50, 10, 15, 50]]:
		state.max_health = build[0]
		state.shoot_level = build[1]
		state.shoot_speed_level = build[2]
		state.bullet_power_level = build[3]
		var dps := GameState.steady_cannon_dps(1, false)
		var bounded := true
		var last := 0
		for encounter in range(101):
			elite.set_difficulty(1.0 + encounter * 0.1)
			var hp: int = elite._max_health + elite._max_shield
			bounded = bounded and hp >= last and hp >= roundi(4 * dps) and hp <= roundi(14 * dps) and elite.CHASE_SPEED <= 182.01
			last = hp
		_check("elite_bounds_%s" % str(build), bounded)
		GameState.boss_encounter_count = 0
		boss.setup(5)
		var first: float = boss.get_network_health()
		GameState.boss_encounter_count = 100
		boss.setup(100)
		var final: float = boss.get_network_health()
		_check("boss_bounds_%s" % str(build), final >= first and final <= first * 1.65 + 0.01)
	elite.take_bomb_damage(1)
	_check("elite_shield", elite._shield == elite._max_shield - floori(0.60 * elite._max_shield))
	elite.take_bomb_damage(1)
	_check("elite_shield_no_overflow", elite._shield <= 0 and elite._health == elite._max_health)
	elite.take_bomb_damage(1)
	_check("elite_hull", elite._health == elite._max_health - floori(0.20 * elite._max_health))
	var pilots: Array[int] = [1, 2]
	boss.setup(60, true, pilots)
	var paired: float = boss.get_network_health()
	var guest := GameState._state(2)
	var elite_pair: float = elite._durability(pilots, true, 1.0)
	var strong := state.duplicate()
	state.merge(guest, true)
	guest.merge(strong, true)
	_check("elite_swap_pilots", is_equal_approx(elite_pair, elite._durability(pilots, true, 1.0)))
	guest.is_alive = false
	var solo: Array[int] = [1]
	_check("elite_excludes_downed", is_equal_approx(elite._durability(pilots, true, 1.0),
		elite._durability(solo, true, 1.0)))
	guest.is_alive = true
	boss.setup(60, true, pilots)
	_check("swap_pilots", is_equal_approx(paired, boss.get_network_health()))
	var curve := true
	for level in range(1, 101):
		GameState.level = level
		curve = curve and GameState.get_laser_damage() == [5, 10, 20, 30, 40, 50, 60][mini(6, level / 10)]
	_check("laser_levels_1_100", curve)
	_check_beam(boss)
	elite.queue_free()
	boss.queue_free()
	await preload("res://tests/audio_drain.gd").finish(get_tree())
	print("[BALANCE] SUMMARY pass=", passed, " failed=", failed)
	get_tree().quit(int(failed > 0))


func _check_splash() -> void:
	var shot = preload("res://scenes/entities/bullet.tscn").instantiate()
	var elite = ELITE.instantiate()
	var neighbor = ELITE.instantiate()
	add_child(shot)
	add_child(elite)
	add_child(neighbor)
	neighbor.position.x = 48
	shot.setup(Vector2.ZERO, 0.0, 10, true, 1, 600.0, 1)
	shot._splash_radius = 78.0
	elite._shield = 10
	shot._on_body_entered(elite)
	_check("splash_breaks_shield_only", elite._shield == 0 and elite._health == elite._max_health)
	_check("splash_neighbor", neighbor._shield == neighbor._max_shield - 5)
	elite.free()
	neighbor.free()


func _check_cadence() -> void:
	GameState.reset_game(true)
	for level in [1, 5, 6, 12, 30, 60]:
		GameState.level = level
		var expected: int = {1:22, 5:30, 6:30, 12:32, 30:38, 60:40}[level]
		_check("gap_%d" % level, GameState.elite_kill_threshold() == expected)
	GameState.reset_game()
	GameState.level = 30
	_check("trial_gap", GameState.elite_kill_threshold() == 80)
	GameState.reset_game()


func _check_launch() -> void:
	var shot = preload("res://scenes/entities/bullet.tscn").instantiate()
	add_child(shot)
	var origin := Vector2(80, 80)
	for speed in [430.0, 780.0, 950.0]:
		for fps in [30, 60, 120]:
			shot.reset()
			shot.setup(origin, 0.0, 1.0, false, 1, speed)
			shot.begin_ordinary_flight(7)
			var last := 0.0
			var monotone := true
			for tick in range(fps / 2):
				var start: float = shot.position.x
				shot._physics_process(1.0 / fps)
				var ratio: float = (shot.position.x - start) * fps / speed
				monotone = monotone and ratio >= last - .0001 and ratio <= 1.0001
				if tick == 0:
					monotone = monotone and ratio >= .299 and ratio < .32
				last = ratio
			var error: float = absf(shot.position.x - origin.x - speed * .402)
			_check("launch_%d_at_%d" % [speed, fps], monotone and error < .002 and absf(last - 1.0) < .0001)
	for player in [false, true]:
		shot.reset()
		shot.setup(origin, 0.0, 1.0, player, 1, 600.0)
		_check("reuse_collision_layers_%s" % player, shot.get_collision_mask_value(1)
			and shot.get_collision_mask_value(3) == player)
		shot._physics_process(0.05)
		_check("reuse_constant_player_%s" % player, shot._launch_age < 0 and shot.ordinary_enemy_round == 0
			and shot.position.is_equal_approx(origin + Vector2(30, 0)))
	shot.free()


func _check_beam(boss: Node) -> void:
	var pilot := Pilot.new()
	add_child(pilot)
	pilot.add_to_group("player")
	boss._ultimate_laser_start = Vector2.ZERO
	boss._ultimate_laser_end = Vector2(300, 0)
	pilot.position = Vector2(150, 0)
	boss._apply_continuous_laser_damage(0.2)
	pilot.position.y = 30
	boss._apply_continuous_laser_damage(0.1)
	pilot.position.y = 0
	boss._apply_continuous_laser_damage(0.2)
	_check("exit_resets_core_and_fringe_burns", pilot.hp == 49)
	pilot.dashing = true
	boss._apply_continuous_laser_damage(0.1)
	pilot.dashing = false
	for tick in 20:
		boss._apply_continuous_laser_damage(1.0 / 60.0)
	_check("dash_resets_core", pilot.hp == 49)
	boss._apply_continuous_laser_damage(1.0 / 60.0)
	_check("continuous_core_21_ticks", pilot.hp == 0)
	pilot.queue_free()
