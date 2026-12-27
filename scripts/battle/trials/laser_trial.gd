extends "res://scripts/battle/trials/opening_trial.gd"
## 单练只截取母舰的一轮攻击。锁定、光束推进和受击都交给普通战场。

var _fired := false
var _lost_shields := 0
var _last_shields := 0
var _remaining := -1

func _ready() -> void:
	super._ready()
	_last_shields = GameState.shield_layers
	GameState.shield_changed.connect(_record_shield)
	_spawn_boss(GameState.FIRST_BOSS_LEVEL)
	_boss._stop_entry_motion()
	_boss.position = Vector2(field.x * .5, 160)
	_boss.reset_physics_interpolation()
	_boss._start_ultimate_laser()
	_update_countdown()

func _pick_boss_variant_id() -> int:
	return 1

func _record_shield(pid: int, layers: int) -> void:
	# 护盾能在持续照射期间充回。只看结算时的余量会把受损当成无伤。
	if pid == 1 and not finished:
		_lost_shields += maxi(0, _last_shields - layers)
		_last_shields = layers

func _physics_process(_delta: float) -> void:
	if finished or not GameState.game_running or not is_instance_valid(_boss):
		return
	trial_tick += 1
	var window: Boss.AttackWindow = _boss.get_attack_window()
	if window == Boss.AttackWindow.OPEN:
		_finish(_survival_result() if _fired else "打断蓄力")
		return
	_fired = window != Boss.AttackWindow.CHARGING
	_update_countdown()

func _survival_result() -> String:
	var lost_hull := GameState.START_HEALTH - GameState.current_health
	if lost_hull == 0 and _lost_shields == 0:
		return "无伤通过"
	return "撑过激光 · 护盾损失 %d 层 · 机体损失 %d" % [_lost_shields, lost_hull]

func _update_countdown() -> void:
	if not is_instance_valid(_boss):
		return
	var left: float = Boss.BOSS_ULTIMATE_LASER_TRAVEL + Boss.BOSS_ULTIMATE_LASER_HOLD_SECONDS
	if not _fired:
		left += Boss.BOSS_ULTIMATE_LASER_CHARGE
	var seconds := ceili(left - _boss.get_laser_visual_age())
	if seconds != _remaining:
		_remaining = seconds
		_hud.set_wave_phase("母舰激光 · %d 秒" % seconds, Color.LIGHT_CYAN)

func _finish(outcome: String) -> void:
	if finished:
		return
	super._finish(outcome)
	_hud.hide_boss_status()
	_hud.set_wave_phase("母舰激光", Color.LIGHT_CYAN)
	_result.text = outcome
	_layout_options()

func spawn_boss_fragment(_kind: String, _world_pos: Vector2, _assigned_peer_id := 0) -> void:
	# 碎片在 boss_died 信号之前生成，短练习不能走普通局的掉落路径。
	pass

func _on_boss_died() -> void:
	_finish("击毁母舰")
