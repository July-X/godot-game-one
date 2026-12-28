extends "res://scripts/battle/trials/opening_trial.gd"
## 双人短试飞。只安排一架回声和一次接应，双机仍按原有手感移动、射击与救援。
const Pod := preload("res://scripts/battle/trials/escort_pod.gd")
const ARRIVE_AT := 1.8
const WARN_AT := 3.25
# 错开接应者打锁后的顶部反弹线。第一翼的中间一发经过接应圈下沿，左右仍能绕开。
const SENTRY_AT := Vector2(104, 267)
const CROSSING_AT := Vector2(690, 289)

var pod: Pod
var _sentry: Enemy
var _outcome := ""
var _helping := false
var _withdraw_in := 0.0
@onready var _retry_button: Button = $TrialUI/Options/Buttons/Retry
@onready var _retry_hint: Label = $TrialUI/Options/Buttons/RetryHint

func _trial_number() -> String:
	return GameState.TrialRoutes.ESCORT

func _ready() -> void:
	super._ready()
	_resume_salvo = true
	_retry_button.visible = NetworkManager.is_host
	_hud.menu.enable_touch(_retry_button)
	_hud.menu.enable_touch($TrialUI/Options/Buttons/Back)
	_result.add_theme_color_override("font_outline_color", Color("#0b1424"))
	_result.add_theme_constant_override("outline_size", 5)
	if not NetworkManager.is_online() or GameState.rift_duo_trial != _trial_number():
		_return_to_title()
		return
	pod = Pod.new()
	pod.name = "EscortPod"
	pod.intercepted.connect(_show_intercept)
	_jobs = pod
	add_child(pod)

func _physics_process(delta: float) -> void:
	if finished or not GameState.game_running or not _player_entry_ready or _lan_frozen_frame >= 0:
		return
	if GameState.rescue_peer_id > 0:
		# 倒地窗口按实际帧数继续走。委托由 StarJobs._busy 停表。
		_tick_rescue_window()
	if _helping != (GameState.rescue_peer_id > 0):
		_set_helping(GameState.rescue_peer_id > 0)
	if _helping or pod == null or pod._blocked:
		return
	if pod.cover == Pod.Cover.INBOUND:
		_cues.queue_redraw()
	if not NetworkManager.is_host:
		return
	if pod.left <= 0:
		_complete("时间到")
		return
	_advance_salvo(delta)
	if pod.collector and pod.cover in [Pod.Cover.STOPPED, Pod.Cover.RELEASED, Pod.Cover.CANCELLED]:
		# 打断第二翼时，第一翼仍能打到战机。等它飞离或实际碰撞后再收场。
		if not get_tree().has_group("enemy_bullets"):
			_complete("接应完成")

func _set_helping(active: bool) -> void:
	_helping = active
	_cues.queue_redraw()
	_update_countdown()
	if not NetworkManager.is_host or not is_instance_valid(_sentry):
		return
	if active and _sentry.attack_phase == Enemy.AttackPhase.PREPARE:
		_sentry.clear_ordinary_attack_for_hold()
		broadcast_ordinary_enemy_attack(_sentry)

func _advance_salvo(delta: float) -> void:
	var elapsed := Pod.DURATIONS[Pod.Job.POD] - pod.left
	if pod.cover == Pod.Cover.INBOUND and elapsed >= ARRIVE_AT:
		_sentry = _spawn_enemy_at(2, SENTRY_AT, 0, false, false, true)
		_sentry.enemy_died.connect(_sentry_down)
		pod.mark_cover(Pod.Cover.LIVE)
		_cues.queue_redraw()
	if not is_instance_valid(_sentry) or _sentry.is_queued_for_deletion():
		return
	if _sentry.attack_phase == Enemy.AttackPhase.RECOVER:
		_withdraw_in -= delta
		if _withdraw_in <= 0:
			_on_network_enemy_died(_sentry.entity_id, false)
			_sentry.queue_free()
		return
	if elapsed < WARN_AT:
		return
	# 时间只决定本轮起点。预警确认、分翼间隔和实弹全部走普通回声的攻击状态机。
	if _sentry.attack_phase == Enemy.AttackPhase.FLIGHT:
		_sentry._shoot_timer = 0.0
	_sentry._tick_ordinary_attack(delta)
	if _sentry.attack_phase == Enemy.AttackPhase.RECOVER:
		_withdraw_in = Enemy.RECOVER_DURATION
		if not _sentry.attack_release:
			pod.mark_cover(Pod.Cover.CANCELLED)

func add_enemy(enemy: CharacterBody2D, spawn_multiplier := 1.0) -> void:
	enemy.ordinary_attack = true
	_align_sentry(enemy)
	super.add_enemy(enemy, spawn_multiplier)
	# 这架哨兵泊在固定航线上。试飞只推进一次攻击，不能继续绕场生成下一轮。
	enemy.set_physics_process(false)

func _align_sentry(enemy: Enemy) -> void:
	enemy.fixed_salvo = SENTRY_AT.direction_to(CROSSING_AT).rotated(PI * .5)
	enemy.rotation = enemy.fixed_salvo.angle() + PI * .5

func _apply_ordinary_enemy_state(enemy: OrdinaryEnemy, round_id: int, state: Dictionary,
		live_event := false) -> void:
	# 普通敌机按位移推断朝向。静止的回声在预警前没有位移，加入端按同一炮位摆正。
	if enemy.attack_stamp == 0:
		_align_sentry(enemy)
	super._apply_ordinary_enemy_state(enemy, round_id, state, live_event)

func register_bullet_spawn(pos: Vector2, angle: float, damage: float, is_player: bool, level: int, speed: float,
		color: Color = Color.WHITE, owner_peer_id: int = -1, scatter := false, ordinary_round := 0) -> void:
	super.register_bullet_spawn(pos, angle, damage, is_player, level, speed, color, owner_peer_id, scatter, ordinary_round)
	if not is_player and NetworkManager.is_host and ordinary_round == GameState.get_sync_round():
		pod.record_round()

func _sentry_down() -> void:
	pod.mark_cover(Pod.Cover.STOPPED, _sentry.defeated_by)

func _show_intercept(count: int) -> void:
	Enemy.OrdinaryVisual.show_intercept(self, SENTRY_AT, "截断 %d 发" % count)
	SFX.play_intercept()

func _draw_cues() -> void:
	if finished or _helping or not _player_entry_ready or not pod or pod.cover != Pod.Cover.INBOUND:
		return
	var origin := _cues.to_local(SENTRY_AT)
	var y := fposmod(pod.left * 24.0, 12.0)
	for i in 3:
		var p := origin + Vector2(0, -32 + 13 * i - y)
		_cues.draw_polyline(PackedVector2Array([p + Vector2(-12, -6), p, p + Vector2(12, -6)]),
			Color("#ffb867", .4 + i * .25), 4)

func _update_countdown() -> void:
	_hud.set_wave_phase("先救队友" if _helping else "救生舱掩护", Color.LIGHT_CYAN)

func _on_player_died() -> void:
	if NetworkManager.is_online():
		_on_networked_player_died(NetworkManager.local_player_id())

func _finish_multiplayer_game_over(_score: int, _level: int) -> void:
	_complete("全队被击落")

func _complete(outcome: String) -> void:
	if NetworkManager.is_host and not finished:
		_rpc_review.rpc(GameState.get_sync_round(), outcome, pod.checkpoint())

@rpc("authority", "reliable", "call_local")
func _rpc_review(round_id: int, outcome: String, state: Dictionary) -> void:
	if finished or round_id != GameState.get_sync_round() or _hud.menu.departing:
		return
	if not NetworkManager.is_host:
		pod.restore(state)
	_outcome = outcome
	super._finish(outcome)
	var rescue := pod.pickup_review(outcome == "时间到")
	var cover := "未截断 · 已发 %d 发" % pod.fired
	if pod.cuts() > 0:
		cover = pod.cargo_notice()
	elif pod.cover == Pod.Cover.CANCELLED:
		cover = "预警取消 · 未计截断"
	var summary := "%s · %s" % [outcome, rescue]
	if outcome == "接应完成":
		summary = "%s · 用时 %.1f 秒" % [rescue, Pod.DURATIONS[Pod.Job.POD] - pod.left]
	_result.text = "%s\n%s" % [summary, cover]
	_retry_hint.visible = not NetworkManager.is_host
	_layout_options()

func set_lan_hold(held: bool) -> void:
	super.set_lan_hold(held)
	_retry_button.disabled = held

func send_lan_resume_snapshot(wire: int) -> Dictionary:
	var state := super.send_lan_resume_snapshot(wire)
	state.escort_outcome = _outcome
	state.result = false
	return state

func apply_lan_resume_snapshot(state: Dictionary) -> bool:
	if not state.has("escort_outcome") or not state.get("jobs", {}).has("escort"):
		return false
	if not super.apply_lan_resume_snapshot(state):
		return false
	if not state.escort_outcome.is_empty():
		_rpc_review(state.round, state.escort_outcome, state.jobs)
	return true

func _fallback_to_single_player(_message := "") -> void:
	if not finished:
		_return_to_title()
		return
	# 搭档在结算先离场，留住战果。剩下的一台不能单独重开这段双人试飞。
	NetworkManager.disconnect_network()
	_hud.menu.take_system_back()
	_retry_button.hide()
	_retry_hint.text = "搭档已离开"
	_retry_hint.show()
	_layout_options()

func _restart() -> void:
	if not is_inside_tree() or _retry_button.disabled or _hud.menu.departing:
		return
	if not NetworkManager.is_online() or not NetworkManager.is_host or _lan_frozen_frame >= 0:
		return
	# 同一帧可能同时收到两指点击或键盘 R。新场景自带一枚可用的重试按钮。
	_retry_button.disabled = true
	super._restart()
