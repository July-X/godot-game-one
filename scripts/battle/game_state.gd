extends Node

signal score_changed(new_score)
signal level_changed(new_level)
signal health_changed(current_health, max_health)
signal game_over(final_score, final_level)
signal powerup_collected(powerup_type)
signal shield_changed(peer_id, layers)
signal skill_used(peer_id)
signal laser_used(peer_id)
signal cannon_calibrated
signal cast_rejected(action: String)
signal player_scores_changed(scores, total_score)
signal elite_spawn_requested
signal boss_spawn_requested(boss_level)
signal first_boss_warning_started
signal rescue_synced(previous_peer_id: int, revived: bool)

const START_HEALTH: int = 50
const HEALTH_CAP: int = 2000
const SPREAD_CAP := 10
const POWER_CAP := 50
# 0.27 - 11 × 0.018 已经低于基础间隔下限。继续加等级不会让主炮更快。
const RATE_CAP := 11
const MAXED_UPGRADE_SCORE := 100
const OVERDRIVE_SECONDS := 8.0
const RESCUE_LIMIT := 3
const RESCUE_SECONDS := 15
const RESCUE_WARNING_SECONDS := 5
const RESCUE_RADIUS := 60.0
const MAIN_CANNON_SPEED := 660.0
const CALIBRATED_CANNON_SPEED := 900.0
const FIRST_BOSS_LEVEL := 5
const FIRST_BOSS_KILLS := 72

var rescues_left := RESCUE_LIMIT
var rescue_peer_id := 0
var rescue_position := Vector2.ZERO
var rescue_seconds := 0

var score: int = 0
var level: int = 1
var kills: int = 0
var total_kills: int = 0
var normal_growth_enabled := false
const TrialRoutes := preload("res://scripts/battle/trials/trial_routes.gd")
var flight := TrialRoutes.new()
## 橙舱的短时增益由星港委托按战斗时间维护，不参与精英耐久估算。
var overdrive_left := 0.0
var main_cannon_calibrated := false
var last_elite_threshold: int = 0
var elite_encounter_count: int = 0
var post_elite_multiplier: float = 1.0
var current_health: int = START_HEALTH
var max_health: int = START_HEALTH
var shield_layers: int = 0
var game_running: bool = false
var death_message: String = ""

var kills_for_next_level: int = 10
var shoot_level: int = 1
var shoot_speed_level: int = 1
var bullet_power_level: int = 1
var skill_cooldown: float = 0.0
const SKILL_COOLDOWN_MAX: float = 15.0

var laser_cooldown: float = 0.0
const LASER_COOLDOWN_MAX: float = 10.0

var boss_encounter_count: int = 0
var last_boss_level: int = 0
var first_boss_warning_active := false

## 母舰强化保留至本局结束。跨局涂装和哨所档案独立于战斗属性。
var laser_cd_bonus: float = 0.0        # 激光冷却减少总和
var extra_bullet_count: int = 0        # 额外子弹数量
var extra_damage_bonus: int = 0        # 额外子弹伤害
var move_speed_bonus: float = 0.0      # 移速加成百分比

## 多人：按玩家独立属性（key=peer_id 字符串）
var _player_states: Dictionary = {}
var _player_scores: Dictionary = {}

# 预载在标题和大厅之间继续，战斗场景接手资源后释放。
var launch := preload("res://scripts/ui/launch_scenes.gd").new()

## ── 网络同步 ──────────────────────────────────────────────────
var _sync_dirty: bool = false
var _sync_timer: float = 0.0
const SYNC_INTERVAL: float = 0.1  # 每 100ms 发送一次
var _sync_sequence := 0
var _sync_round := 0
## Rift-only run option. A battle retry preserves it. Title and lobby set it on entry.
var rift_remix := false
## 本机的试飞大厅入口。战斗仍由现有航道消息同步房主结果。
var rift_dual_intercept := false
var _received_sync_sequence := 0
var _sync_connection_id := 0
var _minimum_sync_round := 0
var _pending_casts: Dictionary = {}

func _local_peer_id() -> int:
	return NetworkManager.local_player_id()

func _peer_key(peer_id: int) -> String:
	var pid := peer_id if peer_id > 0 else _local_peer_id()
	return str(pid)

func _new_player_state() -> Dictionary:
	return {
		"current_health": START_HEALTH,
		"max_health": START_HEALTH,
		"is_alive": true,
		"shield_layers": 0,
		"shoot_level": 1,
		"shoot_speed_level": 1,
		"bullet_power_level": 1,
		"skill_cooldown": 0.0,
		"laser_cooldown": 0.0,
		"laser_cd_bonus": 0.0,
		"extra_bullet_count": 0,
		"extra_damage_bonus": 0,
		"move_speed_bonus": 0.0,
		"shield_max_bonus": 0,
		## 构筑状态：卡牌层数与护盾充能间隔
		"card_stacks": {},
		"shield_interval": 8.0,
	}

func _alive_peer_ids() -> Array[int]:
	var ids: Array[int] = []
	for key: String in _player_states.keys():
		if not key.is_valid_int():
			continue
		var s: Dictionary = _player_states[key]
		if bool(s.get("is_alive", true)):
			ids.append(int(key))
	ids.sort()
	return ids

func _emit_shield_changed_for_peer(peer_id: int) -> void:
	shield_changed.emit(peer_id, get_shield_layers(peer_id))

func _emit_scores_changed() -> void:
	player_scores_changed.emit(_player_scores.duplicate(true), score)

func _add_score_to_peer(peer_id: int, amount: int) -> void:
	if amount <= 0:
		return
	var key := _peer_key(peer_id)
	_player_scores[key] = int(_player_scores.get(key, 0)) + amount
	score += amount

func _state(peer_id: int = -1) -> Dictionary:
	var key := _peer_key(peer_id)
	if not _player_states.has(key):
		_player_states[key] = _new_player_state()
	return _player_states[key]

func _sync_local_view() -> void:
	var s := _state(_local_peer_id())
	current_health = s.current_health
	max_health = s.max_health
	shield_layers = s.shield_layers
	shoot_level = s.shoot_level
	shoot_speed_level = s.shoot_speed_level
	bullet_power_level = s.bullet_power_level
	skill_cooldown = s.skill_cooldown
	laser_cooldown = s.laser_cooldown
	laser_cd_bonus = s.laser_cd_bonus
	extra_bullet_count = s.extra_bullet_count
	extra_damage_bonus = s.extra_damage_bonus
	move_speed_bonus = s.move_speed_bonus

func _is_local_peer(peer_id: int) -> bool:
	return (peer_id if peer_id > 0 else _local_peer_id()) == _local_peer_id()

func _physics_process(delta: float) -> void:
	if flight.fixed_clock and not get_tree().paused:
		flight.ticks += 1
	# Some trials return to random drafts without a StarJobs director.
	if game_running and overdrive_left > 0.0:
		overdrive_left = maxf(0.0, overdrive_left - delta)

func _exit_tree() -> void:
	launch.release()

func _process(delta: float) -> void:
	launch.poll()
	if not multiplayer.has_multiplayer_peer():
		return
	if not multiplayer.is_server():
		return
	if not _sync_dirty:
		return
	_sync_timer -= delta
	if _sync_timer <= 0.0:
		_sync_timer = SYNC_INTERVAL
		_sync_dirty = false
		_rpc_sync_game_state.rpc(_to_dict())

func _to_dict() -> Dictionary:
	_sync_sequence += 1
	return {
		"sequence": _sync_sequence,
		"round": _sync_round,
		"score": score,
		"level": level,
		"kills": kills,
		"total_kills": total_kills,
		"main_cannon_calibrated": main_cannon_calibrated,
		"game_running": game_running,
		"elite_encounter_count": elite_encounter_count,
		"post_elite_multiplier": post_elite_multiplier,
		"last_elite_threshold": last_elite_threshold,
		"kills_for_next_level": kills_for_next_level,
		"last_boss_level": last_boss_level,
		"first_boss_warning": first_boss_warning_active,
		"boss_encounter_count": boss_encounter_count,
		"player_states": _player_states.duplicate(true),
		"player_scores": _player_scores.duplicate(true),
		"upgrade_drafts": UpgradeDraft.snapshot(),
		"rescue": {"peer": rescue_peer_id, "at": rescue_position, "seconds": rescue_seconds, "left": rescues_left},
	}

@rpc("authority", "reliable", "call_remote")
func _rpc_sync_game_state(data: Dictionary, for_recovery := false) -> void:
	var peer := multiplayer.multiplayer_peer
	if peer == null:
		return
	# 已经在途的周期快照也不能让暂停画面上的冷却和选卡继续变化。
	if NetworkManager.recovery.deadline > 0 and not for_recovery:
		return
	_prepare_sync_connection(peer)
	var sequence := int(data.get("sequence", 0))
	var round_id := int(data.get("round", 0))
	if sequence <= _received_sync_sequence or round_id < _minimum_sync_round:
		return
	_received_sync_sequence = sequence
	_minimum_sync_round = round_id
	_from_dict(data)

func _prepare_sync_connection(peer: MultiplayerPeer) -> void:
	# Autoload 跨场景保留序号，新连接使用各自的房主序列。
	var connection_id := peer.get_instance_id()
	if connection_id != _sync_connection_id:
		_sync_connection_id = connection_id
		if NetworkManager.recovery.deadline == 0:
			_received_sync_sequence = 0
			_minimum_sync_round = 0
		else:
			_minimum_sync_round = maxi(_minimum_sync_round, NetworkManager.recovery.round_id)

func next_sync_round() -> int:
	return _sync_round + 1

func clear_unconfirmed_actions() -> void:
	_pending_casts.clear()

func is_cast_pending(action: String) -> bool:
	return _pending_casts.has(action)

func get_sync_round() -> int:
	if multiplayer.is_server():
		return _sync_round
	var peer := multiplayer.multiplayer_peer
	if peer != null:
		_prepare_sync_connection(peer)
	return _minimum_sync_round

## 已经发出的旧快照不包含刚结算的拾取。
func next_sync_sequence() -> int:
	return _sync_sequence + 1

func has_received_sync(round_id: int, sequence: int) -> bool:
	return get_sync_round() == round_id and _received_sync_sequence >= sequence

func expect_sync_round(round_id: int) -> void:
	var peer := multiplayer.multiplayer_peer
	if peer != null:
		_prepare_sync_connection(peer)
		_minimum_sync_round = maxi(_minimum_sync_round, round_id)

func force_sync_to_peer(peer_id: int, for_recovery := false) -> void:
	if not multiplayer.is_server():
		return
	if peer_id > 0:
		_rpc_sync_game_state.rpc_id(peer_id, _to_dict(), for_recovery)
	else:
		_rpc_sync_game_state.rpc(_to_dict())

## ── 伤害 RPC ──────────────────────────────────────────────────

## Host → Client：播放音效
@rpc("authority", "unreliable", "call_remote")
func _rpc_play_sfx(sound: String) -> void:
	match sound:
		"enemy_death":
			if SFX and SFX.has_method("play_enemy_death"):
				SFX.play_enemy_death()
		"player_hurt":
			if SFX and SFX.has_method("play_player_hurt"):
				SFX.play_player_hurt()
		"explosion":
			if SFX and SFX.has_method("play_explosion"):
				SFX.play_explosion()

## Client → Host：报告敌人受击
@rpc("any_peer", "reliable")
func _rpc_report_enemy_hit(entity_id: int, damage: int, attacker_peer_id: int = -1) -> void:
	if not multiplayer.is_server():
		return
	var sender := NetworkManager.gameplay_sender()
	if sender <= 1 or (attacker_peer_id > 0 and attacker_peer_id != sender):
		return
	var scene = get_tree().current_scene
	if scene and scene.has_method("_on_network_enemy_hit"):
		scene._on_network_enemy_hit(entity_id, damage, sender)

## Client → Host：报告玩家受击
@rpc("any_peer", "reliable")
func _rpc_report_player_hit(damage: int, target_peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	if NetworkManager.gameplay_sender() <= 1:
		return
	var scene = get_tree().current_scene
	if scene and scene.has_method("_on_network_player_hit"):
		scene._on_network_player_hit(damage, target_peer_id)

@rpc("any_peer", "reliable")
func _rpc_request_use_skill(peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	var owner_peer_id := NetworkManager.gameplay_sender()
	if owner_peer_id <= 1 or peer_id != owner_peer_id:
		return
	if _is_docked() or not use_skill(peer_id):
		_report_cast_rejected(peer_id, "skill")
		return
	_rpc_confirm_skill_used.rpc_id(NetworkManager.peer_for_slot(owner_peer_id), peer_id)

@rpc("authority", "reliable", "call_remote")
func _rpc_confirm_skill_used(peer_id: int) -> void:
	if _local_peer_id() != peer_id or NetworkManager.recovery.deadline > 0 or not _pending_casts.erase("skill"):
		return
	_apply_confirmed_cooldown(peer_id, "skill_cooldown", SKILL_COOLDOWN_MAX)
	skill_used.emit(peer_id)

@rpc("any_peer", "reliable")
func _rpc_request_use_laser(peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	var owner_peer_id := NetworkManager.gameplay_sender()
	if owner_peer_id <= 1 or peer_id != owner_peer_id:
		return
	if _is_docked() or not use_laser(peer_id):
		_report_cast_rejected(peer_id, "laser")
		return
	_rpc_confirm_laser_used.rpc_id(NetworkManager.peer_for_slot(owner_peer_id), peer_id, get_laser_cooldown_max(peer_id))

@rpc("authority", "reliable", "call_remote")
func _rpc_confirm_laser_used(peer_id: int, cooldown: float) -> void:
	if _local_peer_id() != peer_id or NetworkManager.recovery.deadline > 0 or not _pending_casts.erase("laser"):
		return
	_apply_confirmed_cooldown(peer_id, "laser_cooldown", cooldown)
	laser_used.emit(peer_id)

## 房主处理加入端的普通技能请求时，也要挡住合体前的在途按键。
func _is_docked() -> bool:
	var scene := get_tree().current_scene
	var fusion := scene.get_node_or_null("DuoFusion") if scene else null
	return fusion != null and fusion.active

func _report_cast_rejected(peer_id: int, action: String) -> void:
	var s := _state(peer_id)
	var field := action + "_rejections"
	s[field] = int(s.get(field, 0)) + 1
	force_sync_to_peer(NetworkManager.peer_for_slot(peer_id))

func _request_cast(peer_id: int, action: String, method: String) -> bool:
	if is_cast_pending(action) or NetworkManager.recovery.deadline > 0:
		return false
	_pending_casts[action] = int(_state(peer_id).get(action + "_rejections", 0))
	if rpc_id(1, method, peer_id) == OK:
		return true
	_pending_casts.erase(action)
	cast_rejected.emit(action)
	return false

func _apply_confirmed_cooldown(peer_id: int, field: String, cooldown: float) -> void:
	var s := _state(peer_id)
	s[field] = cooldown
	_sync_local_view()

func _from_dict(data: Dictionary) -> void:
	var previous_rescue_peer := rescue_peer_id
	var previous_rescue_seconds := rescue_seconds
	var previous_rescues_left := rescues_left
	var rescue: Dictionary = data.get("rescue", {})
	rescue_peer_id = int(rescue.get("peer", 0))
	rescue_position = rescue.get("at", Vector2.ZERO)
	rescue_seconds = int(rescue.get("seconds", 0))
	rescues_left = int(rescue.get("left", RESCUE_LIMIT))
	score = data.get("score", 0)
	var previous_level := level
	level = data.get("level", 1)
	kills = data.get("kills", 0)
	total_kills = data.get("total_kills", 0)
	var was_calibrated := main_cannon_calibrated
	main_cannon_calibrated = bool(data.get("main_cannon_calibrated", false))
	game_running = data.get("game_running", false)
	elite_encounter_count = data.get("elite_encounter_count", 0)
	post_elite_multiplier = data.get("post_elite_multiplier", 1.0)
	last_elite_threshold = data.get("last_elite_threshold", 0)
	kills_for_next_level = data.get("kills_for_next_level", 10)
	last_boss_level = data.get("last_boss_level", 0)
	boss_encounter_count = data.get("boss_encounter_count", 0)
	_player_states = data.get("player_states", {})
	_player_scores = data.get("player_scores", {})
	for key: String in _player_states.keys():
		if not _player_scores.has(key):
			_player_scores[key] = 0
	## 重新发射信号让 UI 更新
	score_changed.emit(score)
	_emit_scores_changed()
	if level != previous_level:
		level_changed.emit(level)
	_sync_local_view()
	health_changed.emit(current_health, max_health)
	for key: String in _player_states.keys():
		if key.is_valid_int():
			_emit_shield_changed_for_peer(int(key))
	if not multiplayer.is_server():
		var peer_id := _local_peer_id()
		var drafts: Dictionary = data.get("upgrade_drafts", {})
		UpgradeDraft.receive_draft(peer_id, drafts.get(peer_id, {}))
		var local := _state(peer_id)
		for action: String in _pending_casts.keys():
			var field := action + "_rejections"
			var rejected := int(local.get(field, 0)) > int(_pending_casts[action])
			# 同协议旧房主没有拒绝计数。成功确认总在其冷却快照之前发送。
			var already_cooling := not local.has(field) and float(local[action + "_cooldown"]) > 0.0
			if rejected or already_cooling:
				_pending_casts.erase(action)
				cast_rejected.emit(action)
	if main_cannon_calibrated and not was_calibrated and NetworkManager.recovery.deadline == 0:
		cannon_calibrated.emit()
	set_first_boss_warning(bool(data.get("first_boss_warning", false)))
	if rescue_peer_id != previous_rescue_peer or rescue_seconds != previous_rescue_seconds:
		rescue_synced.emit(previous_rescue_peer, rescues_left < previous_rescues_left)

func _mark_dirty() -> void:
	if not multiplayer.has_multiplayer_peer():
		return
	if multiplayer.is_server():
		_sync_dirty = true

func set_first_boss_warning(active: bool) -> void:
	if active == first_boss_warning_active:
		return
	first_boss_warning_active = active
	if active:
		first_boss_warning_started.emit()
	_mark_dirty()

func ensure_player_state(peer_id: int) -> void:
	_state(peer_id)
	var key := _peer_key(peer_id)
	if not _player_scores.has(key):
		_player_scores[key] = 0
		_emit_scores_changed()
	_mark_dirty()

func reset_game(normal_growth := false, trial_number := "") -> void:
	launch.release()
	flight = TrialRoutes.new("" if normal_growth else trial_number, not NetworkManager.is_online())
	if NetworkManager.is_online() and multiplayer.is_server():
		_sync_round += 1
	UpgradeDraft.clear_drafts()
	rescues_left = RESCUE_LIMIT
	set_rescue_target(0)
	score = 0
	level = 1
	kills = 0
	total_kills = 0
	normal_growth_enabled = normal_growth
	overdrive_left = 0.0
	main_cannon_calibrated = false
	death_message = ""
	game_running = true
	kills_for_next_level = 10
	last_elite_threshold = 0
	elite_encounter_count = 0
	post_elite_multiplier = 1.0
	reset_graze()
	boss_encounter_count = 0
	last_boss_level = 0
	first_boss_warning_active = false
	_player_states.clear()
	_player_scores.clear()
	clear_unconfirmed_actions()
	var local_peer := _local_peer_id()
	_state(local_peer)
	_player_scores[_peer_key(local_peer)] = 0
	## 双人联机场景下初始化 A/B 行，确保 0 分也能立即出现在排行榜。
	if NetworkManager.is_online():
		if multiplayer.is_server():
			_player_scores["1"] = 0
			for wire in NetworkManager.connected_peers:
				_player_scores[str(NetworkManager.slot_for_peer(wire))] = 0
		else:
			_player_scores["1"] = int(_player_scores.get("1", 0))
			_player_scores[_peer_key(local_peer)] = int(_player_scores.get(_peer_key(local_peer), 0))
	_sync_local_view()
	_emit_scores_changed()
	health_changed.emit(current_health, max_health)
	_emit_shield_changed_for_peer(local_peer)
	_mark_dirty()

func add_score(amount: int, peer_id: int = -1) -> void:
	if amount <= 0:
		return
	if NetworkManager.is_online() and multiplayer.is_server():
		if peer_id > 0:
			_add_score_to_peer(peer_id, amount)
		else:
			var alive_ids := _alive_peer_ids()
			if alive_ids.is_empty():
				alive_ids.append(_local_peer_id())
			var count: int = alive_ids.size()
			var div: int = max(count, 1)
			var base: int = amount / div
			var rem: int = amount % div
			for pid in alive_ids:
				var grant: int = base
				if rem > 0:
					grant += 1
					rem -= 1
				_add_score_to_peer(pid, grant)
	else:
		var pid := peer_id if peer_id > 0 else _local_peer_id()
		_add_score_to_peer(pid, amount)
	score_changed.emit(score)
	_emit_scores_changed()
	_mark_dirty()

func add_kill(killer_peer_id: int = -1, intercepted := false) -> void:
	kills += 1
	total_kills += 1
	if normal_growth_enabled and total_kills == 4 and (not NetworkManager.is_online() or multiplayer.is_server()):
		main_cannon_calibrated = true
		cannon_calibrated.emit()
	# 截击只翻倍本次积分。不再触发一遍击杀、升级或精英排期。
	add_score(10 * level * (2 if intercepted else 1), killer_peer_id)
	if kills >= kills_for_next_level:
		level_up()
	if (normal_growth_enabled and total_kills == FIRST_BOSS_KILLS and last_boss_level == 0
			and (not NetworkManager.is_online() or multiplayer.is_server())):
		# 首领配置仍按第 5 级，升级到第 5 级时也不会重复请求。
		last_boss_level = FIRST_BOSS_LEVEL
		boss_spawn_requested.emit(FIRST_BOSS_LEVEL)
	_maybe_trigger_elite()
	_mark_dirty()

func get_main_cannon_speed() -> float:
	return CALIBRATED_CANNON_SPEED if main_cannon_calibrated else MAIN_CANNON_SPEED


## 用累计计数而不是取模：阈值会随等级变化，取模在阈值跳变时可能整段错过。
func _maybe_trigger_elite() -> void:
	var threshold: int = elite_kill_threshold()
	if total_kills - last_elite_threshold < threshold:
		return
	## 等级可能在这一次击杀中跳了级，阈值要按等级差补记，否则会连续触发
	var overshoot: int = total_kills - last_elite_threshold
	last_elite_threshold = total_kills - (overshoot % threshold)
	elite_spawn_requested.emit()


func elite_kill_threshold() -> int:
	# 普通局首战之后逐步放缓间隔增长，保留试飞和航道的独立编排。
	if normal_growth_enabled and level > FIRST_BOSS_LEVEL:
		var first_gap := ELITE_BASE_KILLS + FIRST_BOSS_LEVEL * ELITE_KILLS_PER_LEVEL
		return mini(ELITE_MAX_GAP, first_gap + (level - FIRST_BOSS_LEVEL) / 3)
	return ELITE_BASE_KILLS + level * ELITE_KILLS_PER_LEVEL


const ELITE_BASE_KILLS: int = 20
const ELITE_KILLS_PER_LEVEL: int = 2
const ELITE_MAX_GAP := 40


func level_up() -> void:
	level += 1
	kills = 0
	kills_for_next_level = 10 + level * 5
	for key: String in _player_states.keys():
		var s: Dictionary = _player_states[key]
		if not bool(s.get("is_alive", true)):
			_player_states[key] = s
			continue
		## 升级改为发"三选一"：不再无脑 +1 威力。
		## 原来的固定收益是"Roguelike 但没有 Roguelike 味"的根因之一——
		## 玩家没有决策，也就没有 build。数值兜底在 upgrade_draft 抽不到卡时生效。
		s.current_health = min(int(s.current_health) + 1, int(s.max_health))
		if normal_growth_enabled:
			_restore_shield(s, int(key), 3)
		_player_states[key] = s
	_sync_local_view()
	health_changed.emit(current_health, max_health)
	level_changed.emit(level)
	SFX.play_ui_confirm()
	if level > 0 and level % 5 == 0 and level != last_boss_level:
		last_boss_level = level
		boss_spawn_requested.emit(level)
	_mark_dirty()

func _restore_shield(state: Dictionary, pid: int, amount: int) -> void:
	var before := int(state.shield_layers)
	# 不能把其他奖励临时提供的超额护盾裁回上限。
	state.shield_layers = maxi(before, mini(before + amount, get_shield_max_hp(pid)))
	if state.shield_layers != before:
		if before == 0:
			state["charging_under_bonus"] = true
		if state.shield_layers >= get_shield_max_hp(pid):
			state.erase("charging_under_bonus")
		_emit_shield_changed_for_peer(pid)

## 由普通战场在命中或抵达判定完成后结算。修复不复活、不叠加最大生命。
func supply_team(hull: int, shields: int, seconds: float) -> void:
	if not game_running or not normal_growth_enabled or (NetworkManager.is_online() and not multiplayer.is_server()):
		return
	for pid in _alive_peer_ids():
		var state := _state(pid)
		state.current_health = mini(int(state.max_health), int(state.current_health) + hull)
		_restore_shield(state, pid, shields)
		state.skill_cooldown = maxf(0.0, float(state.skill_cooldown) - seconds)
		state.laser_cooldown = maxf(0.0, float(state.laser_cooldown) - seconds)
	_sync_local_view()
	health_changed.emit(current_health, max_health)
	_mark_dirty()

func take_damage(amount: int = 1, peer_id: int = -1) -> bool:
	var pid := peer_id if peer_id > 0 else _local_peer_id()
	var s := _state(pid)
	if not bool(s.get("is_alive", true)):
		return true
	if int(s.shield_layers) > 0:
		var absorbed: int = min(int(s.shield_layers), amount)
		s.shield_layers = int(s.shield_layers) - absorbed
		_player_states[_peer_key(pid)] = s
		_emit_shield_changed_for_peer(pid)
		amount -= absorbed
	if amount > 0:
		s.current_health = max(int(s.current_health) - amount, 0)
		if _is_local_peer(pid):
			current_health = s.current_health
			max_health = s.max_health
			health_changed.emit(current_health, max_health)
		SFX.play_player_hurt()
		# P2 的扣血在房主结算，沿用音效消息通知受击者。
		var wire := NetworkManager.peer_for_slot(pid)
		if NetworkManager.is_online() and multiplayer.is_server() and wire in NetworkManager.connected_peers:
			_rpc_play_sfx.rpc_id(wire, "player_hurt")
		if int(s.current_health) <= 0 and _is_local_peer(pid) and not NetworkManager.is_online():
			game_over.emit(score, level)
	if int(s.current_health) <= 0:
		s.current_health = 0
		s.is_alive = false
		s.shield_layers = 0
		_player_states[_peer_key(pid)] = s
		_emit_shield_changed_for_peer(pid)
	else:
		_player_states[_peer_key(pid)] = s
	if _is_local_peer(pid):
		_sync_local_view()
	_mark_dirty()
	return int(s.current_health) <= 0

func heal(amount: int = 1, peer_id: int = -1, play_sound := true) -> void:
	if amount <= 0:
		return
	var pid := peer_id if peer_id > 0 else _local_peer_id()
	var s := _state(pid)
	if not bool(s.get("is_alive", true)):
		return
	if int(s.current_health) >= int(s.max_health):
		if int(s.max_health) < HEALTH_CAP:
			s.max_health = min(int(s.max_health) + amount, HEALTH_CAP)
			s.current_health = min(int(s.current_health) + amount, int(s.max_health))
			if _is_local_peer(pid):
				current_health = s.current_health
				max_health = s.max_health
				health_changed.emit(current_health, max_health)
	else:
		s.current_health = min(int(s.current_health) + amount, int(s.max_health))
		if _is_local_peer(pid):
			current_health = s.current_health
			max_health = s.max_health
			health_changed.emit(current_health, max_health)
	_player_states[_peer_key(pid)] = s
	if _is_local_peer(pid):
		_sync_local_view()
	if play_sound:
		SFX.play_ui_select()
	_mark_dirty()

func collect_powerup(type: String, peer_id: int = -1) -> String:
	var online := NetworkManager.is_online()
	if online and not multiplayer.is_server():
		return ""
	var pid := peer_id if peer_id > 0 else _local_peer_id()
	var s := _state(pid)
	if not bool(s.get("is_alive", true)):
		return ""
	var changed_in_place := false
	var reward := type
	var health_before := int(s.current_health)
	if not online:
		SFX.play_ui_confirm()
	match type:
		"spread":
			if int(s.shoot_level) < SPREAD_CAP:
				s.shoot_level = int(s.shoot_level) + 1
			else:
				reward = ""
		"speed":
			if int(s.shoot_speed_level) < RATE_CAP:
				s.shoot_speed_level = int(s.shoot_speed_level) + 1
			else:
				reward = ""
		"power":
			if int(s.bullet_power_level) >= 15:
				heal(1, pid, not online)
				changed_in_place = true
			else:
				s.bullet_power_level = min(int(s.bullet_power_level) + 1, POWER_CAP)
		"heal":
			heal(1, pid, not online)
			changed_in_place = true
		"bomb":
			pass
		"core":
			if float(s.skill_cooldown) <= 0.0 and float(s.laser_cooldown) <= 0.0:
				reward = ""
			s.skill_cooldown = max(float(s.skill_cooldown) * 0.7, 0.0)
			s.laser_cooldown = max(float(s.laser_cooldown) * 0.7, 0.0)
	if not changed_in_place:
		_player_states[_peer_key(pid)] = s
	else:
		reward = "heal" if int(_state(pid).current_health) > health_before else ""
	if _is_local_peer(pid):
		_sync_local_view()
		powerup_collected.emit(type)
	_mark_dirty()
	return reward

func use_skill(peer_id: int = -1) -> bool:
	var pid := peer_id if peer_id > 0 else _local_peer_id()
	var s := _state(pid)
	if NetworkManager.is_online() and not bool(s.is_alive):
		return false
	if float(s.skill_cooldown) > 0.0 or not game_running:
		return false
	if NetworkManager.is_online() and not multiplayer.is_server():
		return _request_cast(pid, "skill", "_rpc_request_use_skill")
	s.skill_cooldown = SKILL_COOLDOWN_MAX
	_player_states[_peer_key(pid)] = s
	if _is_local_peer(pid):
		_sync_local_view()
		skill_used.emit(pid)
	_mark_dirty()
	return true

func tick_skill_cooldown(delta: float, peer_id: int = -1) -> void:
	var pid := peer_id if peer_id > 0 else _local_peer_id()
	var s := _state(pid)
	if NetworkManager.is_online() and not multiplayer.is_server():
		return
	if float(s.skill_cooldown) > 0.0:
		s.skill_cooldown = max(float(s.skill_cooldown) - delta, 0.0)
		_player_states[_peer_key(pid)] = s
		if _is_local_peer(pid):
			_sync_local_view()
		_mark_dirty()

func use_laser(peer_id: int = -1) -> bool:
	var pid := peer_id if peer_id > 0 else _local_peer_id()
	var s := _state(pid)
	if NetworkManager.is_online() and not bool(s.is_alive):
		return false
	if float(s.laser_cooldown) > 0.0 or not game_running:
		return false
	if NetworkManager.is_online() and not multiplayer.is_server():
		return _request_cast(pid, "laser", "_rpc_request_use_laser")
	s.laser_cooldown = get_laser_cooldown_max(pid)
	_player_states[_peer_key(pid)] = s
	if _is_local_peer(pid):
		_sync_local_view()
		laser_used.emit(pid)
	_mark_dirty()
	return true

func tick_laser_cooldown(delta: float, peer_id: int = -1) -> void:
	var pid := peer_id if peer_id > 0 else _local_peer_id()
	var s := _state(pid)
	if NetworkManager.is_online() and not multiplayer.is_server():
		return
	if float(s.laser_cooldown) > 0.0:
		s.laser_cooldown = max(float(s.laser_cooldown) - delta, 0.0)
		_player_states[_peer_key(pid)] = s
		if _is_local_peer(pid):
			_sync_local_view()
		_mark_dirty()

func get_laser_damage(_peer_id: int = -1) -> int:
	# 三发激光共用这个值。保留前两次强化，之后按十级线性增加，避免指数爆发。
	return clampi(10 * floori(level / 10.0), 5, 60)

func get_laser_cooldown_max(peer_id: int = -1) -> float:
	var s := _state(peer_id)
	return max(LASER_COOLDOWN_MAX - float(s.laser_cd_bonus), 5.0)

func get_skill_cooldown_ratio(peer_id: int = -1) -> float:
	var s := _state(peer_id)
	var cd := float(s.skill_cooldown)
	if cd <= 0.0:
		return 0.0
	return cd / SKILL_COOLDOWN_MAX

func get_skill_cooldown(peer_id: int = -1) -> float:
	return float(_state(peer_id).skill_cooldown)

func get_laser_cooldown(peer_id: int = -1) -> float:
	return float(_state(peer_id).laser_cooldown)

func get_bullet_count(peer_id: int = -1) -> int:
	var s := _state(peer_id)
	return min(2 + int(s.shoot_level) / 3 + int(s.extra_bullet_count), 12)

func get_shoot_cooldown(peer_id: int = -1) -> float:
	## 擦弹奖励直接乘在射击间隔上：CD 越短射速越高，
	## 这是唯一能让"主动贴近弹幕"转化为收益的通路（见 Design_Decisions）
	var interval := get_base_shoot_cooldown(peer_id) * (1.0 - get_graze_fire_rate_bonus())
	return interval * 0.8 if overdrive_left > 0.0 else interval

func get_base_shoot_cooldown(peer_id: int) -> float:
	return maxf(0.27 - int(_state(peer_id).shoot_speed_level) * 0.018, 0.08)

## 遭遇开始时估算常态输出。外侧散射不会全部命中，擦弹加速不应反过来给敌人加血。
func steady_cannon_dps(peer_id: int, coop: bool) -> float:
	var tier := get_shoot_level(peer_id)
	var fraction := 0.75 if tier < 4 else (0.62 if tier < 8 else (0.50 if tier < 12 else 0.42))
	var landed := clampf(get_bullet_count(peer_id) * fraction, 1.0 if coop else 2.0, 3.4)
	return landed * get_bullet_damage(peer_id) / get_base_shoot_cooldown(peer_id)


## ── 擦弹（Graze）───────────────────────────────────────────────
##
## 弹幕射击的标志性机制：让"贴着子弹飞"变成值得追求的操作。
## 关键设计取舍：**擦弹让玩家更安全，而不是更危险**。
## 奖励绑定"主动接近危险"后，画面会更好看、死亡率反而更低——
## 因为玩家有了主动去浪的理由，而不是被动等着挨打。

## 擦弹层数、最近一次擦弹的时刻（毫秒）、以及距下一层的累计次数
var _graze_stacks: int = 0
var _graze_last_msec: int = 0
var _graze_since_stack: int = 0
var _graze_window_msec: int = GRAZE_WINDOW_MSEC

## 每层提供的射速加成
const GRAZE_STACK_BONUS: float = 0.04
const GRAZE_MAX_STACKS: int = 10
## 升 1 层需要的累计擦弹次数
const GRAZE_THRESHOLD: int = 3
## 超过这个时间没有新擦弹，层数全部作废。
## 2 秒的取法：短于典型弹幕间隔（逼玩家持续贴弹），
## 长于一次走位往返（不至于一个失误就清零）
const GRAZE_WINDOW_MSEC: int = 2000


## 记录一次擦弹。每 GRAZE_THRESHOLD 次累计擦弹升 1 层。
func add_graze(now_msec: int, peer_id: int = -1) -> int:
	_graze_window_msec = get_graze_window_msec(peer_id)
	_graze_last_msec = now_msec
	if _graze_since_stack < GRAZE_THRESHOLD - 1:
		_graze_since_stack += 1
		return _graze_stacks
	_graze_since_stack = 0
	_graze_stacks = mini(_graze_stacks + 1, GRAZE_MAX_STACKS)
	return _graze_stacks


## 当前射速加成 0~0.4。超时会自动归零（惰性判定，无需每帧维护）
func get_graze_fire_rate_bonus() -> float:
	return float(get_graze_stacks()) * GRAZE_STACK_BONUS


func get_graze_stacks() -> int:
	if flight.now_msec() - _graze_last_msec > _graze_window_msec:
		return 0
	return _graze_stacks

## HUD / 联机同步用的标量，0~1
func get_graze_ratio() -> float:
	return get_graze_fire_rate_bonus() / (GRAZE_MAX_STACKS * GRAZE_STACK_BONUS)


func reset_graze() -> void:
	_graze_window_msec = GRAZE_WINDOW_MSEC
	_graze_stacks = 0
	_graze_since_stack = 0
	_graze_last_msec = 0

func extend_graze_time(msec: int) -> void:
	if not flight.fixed_clock and _graze_last_msec > 0:
		_graze_last_msec += msec


## ── 升级卡（构筑）───────────────────────────────────────────
##
## 每个 peer 独立持有卡牌层数，联机由房主结算。

func get_card_stacks(peer_id: int = -1) -> Dictionary:
	var s := _state(peer_id)
	var raw: Variant = s.get("card_stacks", {})
	return raw if raw is Dictionary else {}


func get_card_stacks_for(pid: int) -> Dictionary:
	var s := _state(pid)
	var raw: Variant = s.get("card_stacks", {})
	return raw if raw is Dictionary else {}


func get_card_count(card_id: String, peer_id: int = -1) -> int:
	return int(get_card_stacks(peer_id).get(card_id, 0))


## 掉落和卡片共享上限。抽卡、面板和结算都使用同一份剩余增量。
func card_gain(peer_id: int, card_id: String) -> int:
	match card_id:
		"firerate": return clampi(RATE_CAP - get_shoot_speed_level(peer_id), 0, 2)
		"power": return clampi(POWER_CAP - get_bullet_power_level(peer_id), 0, 3)
		"spread": return clampi(SPREAD_CAP - get_shoot_level(peer_id), 0, 2)
		"vitality": return clampi(HEALTH_CAP - get_max_health(peer_id), 0, 20)
		"shield": return clampi(int(get_shield_interval(peer_id)) - 3, 0, 2)
	return 1

## 应用一张卡。数值卡改属性，风格卡改行为开关——
## 行为开关由 get_bullet_style_* 系列读取，combat_controller 与 bullet 用它们。
func apply_card(peer_id: int, card_id: String) -> void:
	var pid: int = peer_id if peer_id > 0 else _local_peer_id()
	if card_id == "overdrive":
		overdrive_left += OVERDRIVE_SECONDS
		return
	if card_id == "bounty":
		add_score(MAXED_UPGRADE_SCORE, pid)
		return
	var s := _state(pid)
	var gain := card_gain(pid, card_id)
	if gain == 0:
		# 卡片展示的十秒里仍能拾取道具。若在选中前已满，不扣掉这次收益。
		add_score(MAXED_UPGRADE_SCORE, pid)
		return
	var stacks: Dictionary = get_card_stacks_for(pid)
	stacks[card_id] = int(stacks.get(card_id, 0)) + 1
	s.card_stacks = stacks
	match card_id:
		"power":
			s.bullet_power_level = int(s.bullet_power_level) + gain
		"firerate":
			s.shoot_speed_level = int(s.shoot_speed_level) + gain
		"spread":
			s.shoot_level = int(s.shoot_level) + gain
		"vitality":
			s.max_health = int(s.max_health) + gain
			if not NetworkManager.is_online() or bool(s.is_alive):
				s.current_health = mini(int(s.current_health) + 20, int(s.max_health))
		"shield":
			s.shield_interval = get_shield_interval(pid) - gain
	_player_states[_peer_key(pid)] = s
	if _is_local_peer(pid):
		_sync_local_view()
		health_changed.emit(current_health, max_health)
	_mark_dirty()


## 子弹行为开关：这些是"改变操作方式"的卡生效的地方
func get_bullet_pierce(peer_id: int = -1) -> int:
	## 「贯穿弹芯 + 追踪回路」组合进化 → 追踪贯穿弹：
	## 子弹边追踪边贯穿，是两种卡组合出的第三种玩法
	if _has_evolution(EVOLUTION_PIERCE_HOMING, peer_id):
		return get_card_count("pierce", peer_id) + 1
	return get_card_count("pierce", peer_id)


func get_bullet_splash(peer_id: int = -1) -> bool:
	return get_card_count("splash", peer_id) > 0 \
		or _has_evolution(EVOLUTION_SPLASH_PIERCE, peer_id)


func get_bullet_homing(peer_id: int = -1) -> bool:
	return get_card_count("homing", peer_id) > 0 \
		or _has_evolution(EVOLUTION_PIERCE_HOMING, peer_id)


func get_splash_radius(peer_id: int = -1) -> float:
	## 「溅射 + 贯穿」组合进化 → 连锁爆破：溅射范围更大
	if _has_evolution(EVOLUTION_SPLASH_PIERCE, peer_id):
		return 112.0
	return 78.0


func get_bullet_speed_bonus(peer_id: int = -1) -> float:
	var bonus: float = float(get_card_count("pierce", peer_id)) * 40.0
	## 「擦弹专注 + 速射」组合进化 → 弹幕共振：擦弹满层时额外加速
	if _has_evolution(EVOLUTION_GRAZE_FIRERATE, peer_id):
		bonus += get_graze_stacks() * 18.0
	return bonus


## ── 组合进化 ────────────────────────────────────────────────
##
## 组合进化是复玩引擎：10 张卡能组合出 10+ 种体验，
## 而"各拿各的"只能得到 10 种。触发条件是**持有两张指定风格卡**，
## 满足后自动生效、不占卡位、也不需要玩家额外操作。
const EVOLUTION_PIERCE_HOMING: String = "pierce_homing"
const EVOLUTION_SPLASH_PIERCE: String = "splash_pierce"
const EVOLUTION_GRAZE_FIRERATE: String = "graze_firerate"

const EVOLUTIONS: Array[Dictionary] = [
	{
		"id": EVOLUTION_PIERCE_HOMING, "name": "追踪贯穿弹",
		"effect": "额外贯穿 +1",
		"requires": ["pierce", "homing"],
		"desc": "贯穿 +1，子弹边追踪边贯穿",
	},
	{
		"id": EVOLUTION_SPLASH_PIERCE, "name": "连锁爆破",
		"effect": "溅射更远",
		"requires": ["splash", "pierce"],
		"desc": "溅射范围 78 → 112px",
	},
	{
		"id": EVOLUTION_GRAZE_FIRERATE, "name": "弹幕共振",
		"effect": "擦弹后子弹更快",
		"requires": ["graze_focus", "firerate"],
		"desc": "每层擦弹额外 +18 弹速",
	},
]


func _meets_requirements(evo: Dictionary, owned: Dictionary, adding := "") -> bool:
	for req: String in evo.requires:
		if req != adding and int(owned.get(req, 0)) <= 0:
			return false
	return true


func _has_evolution(evo_id: String, peer_id: int = -1) -> bool:
	for evo: Dictionary in EVOLUTIONS:
		if evo.id == evo_id:
			return _meets_requirements(evo, get_card_stacks(peer_id))
	return false


## 试算当前缺的这一张，不调用 apply_card，避免在预览里发奖、消耗随机数或同步。
func preview_evolutions(card_id: String, peer_id: int = -1) -> Array[Dictionary]:
	var newly_active: Array[Dictionary] = []
	var owned := get_card_stacks(peer_id)
	if int(owned.get(card_id, 0)) > 0 or card_gain(peer_id, card_id) <= 0:
		return newly_active
	for evo: Dictionary in EVOLUTIONS:
		if card_id in evo.requires and _meets_requirements(evo, owned, card_id):
			newly_active.append(evo)
	return newly_active


## 当前已激活的进化（供 HUD 显示）
func get_active_evolutions(peer_id: int = -1) -> Array:
	var out: Array = []
	var owned := get_card_stacks(peer_id)
	for evo: Dictionary in EVOLUTIONS:
		if _meets_requirements(evo, owned):
			out.append(evo)
	return out


## 擦弹强化：判定半径与窗口
func get_graze_radius_bonus(peer_id: int = -1) -> float:
	return float(get_card_count("graze_focus", peer_id)) * 8.0


func get_graze_window_msec(peer_id: int = -1) -> int:
	return GRAZE_WINDOW_MSEC + get_card_count("graze_focus", peer_id) * 1000


## 护盾充能间隔（毫秒级改为秒）
func get_shield_interval(peer_id: int = -1) -> float:
	var s := _state(peer_id)
	return maxf(float(s.get("shield_interval", 8.0)), 3.0)

func get_bullet_damage(peer_id: int = -1) -> int:
	var s := _state(peer_id)
	return 3 + int(s.bullet_power_level) + int(s.extra_damage_bonus)

func get_bullet_spread_angle(peer_id: int = -1) -> float:
	var s := _state(peer_id)
	return max(30.0 - int(s.shoot_level) * 4.0, 10.0)

func get_move_speed_multiplier(peer_id: int = -1) -> float:
	var s := _state(peer_id)
	return 1.0 + float(s.move_speed_bonus)

func get_shoot_level(peer_id: int = -1) -> int:
	return int(_state(peer_id).shoot_level)

func get_shoot_speed_level(peer_id: int = -1) -> int:
	return int(_state(peer_id).shoot_speed_level)

func get_bullet_power_level(peer_id: int = -1) -> int:
	return int(_state(peer_id).bullet_power_level)

func get_current_health(peer_id: int = -1) -> int:
	return int(_state(peer_id).current_health)

func get_max_health(peer_id: int = -1) -> int:
	return int(_state(peer_id).max_health)

func get_shield_bonus(peer_id: int = -1) -> int:
	return int(_state(peer_id).get("shield_max_bonus", 0))

func set_shield_layers(peer_id: int, layers: int) -> void:
	var s := _state(peer_id)
	s.erase("charging_under_bonus")
	s.shield_layers = clampi(layers, 0, 999)
	_player_states[_peer_key(peer_id)] = s
	_sync_local_view()
	_emit_shield_changed_for_peer(peer_id)
	_mark_dirty()

func shield_is_charging(peer_id: int) -> bool:
	var state := _state(peer_id)
	return state.shield_layers == 0 or state.get("charging_under_bonus", false)

func get_shield_max_hp(peer_id: int = -1) -> int:
	var bp := get_bullet_power_level(peer_id)
	var mhp := get_max_health(peer_id)
	var bonus := get_shield_bonus(peer_id)
	return maxi(1, int((10 + bp * 2 + int(mhp * 0.2)) * 0.5) + bonus)

func get_shield_layers(peer_id: int = -1) -> int:
	return int(_state(peer_id).shield_layers)

func get_laser_cd_bonus(peer_id: int = -1) -> float:
	return float(_state(peer_id).laser_cd_bonus)

func get_extra_bullet_count(peer_id: int = -1) -> int:
	return int(_state(peer_id).extra_bullet_count)

func get_extra_damage_bonus(peer_id: int = -1) -> int:
	return int(_state(peer_id).extra_damage_bonus)

func get_move_speed_bonus(peer_id: int = -1) -> float:
	return float(_state(peer_id).move_speed_bonus)

func get_peer_score(peer_id: int = -1) -> int:
	return int(_player_scores.get(_peer_key(peer_id), 0))

func get_all_player_scores() -> Dictionary:
	return _player_scores.duplicate(true)

func is_player_alive(peer_id: int = -1) -> bool:
	return bool(_state(peer_id).get("is_alive", true))


func set_rescue_target(peer_id: int, at := Vector2.ZERO, seconds := 0) -> void:
	rescue_peer_id = peer_id
	rescue_position = at
	rescue_seconds = seconds
	_mark_dirty()


## 只由房主结算。先消费倒地状态，再发布属性变化。
func revive_player(peer_id: int) -> bool:
	if not NetworkManager.is_online() or not multiplayer.is_server():
		return false
	if peer_id != rescue_peer_id or rescues_left <= 0:
		return false
	rescues_left -= 1
	set_rescue_target(0)
	var s := _state(peer_id)
	var mhp: int = maxi(1, int(s.get("max_health", START_HEALTH)))
	s.is_alive = true
	s.current_health = maxi(1, int(float(mhp) * 0.5))
	s.shield_layers = 0
	_player_states[_peer_key(peer_id)] = s
	if _is_local_peer(peer_id):
		_sync_local_view()
		health_changed.emit(current_health, max_health)
	_emit_shield_changed_for_peer(peer_id)
	return true


## 是否处于倒地（被救前）状态
func is_player_downed(peer_id: int = -1) -> bool:
	return rescue_peer_id == (peer_id if peer_id > 0 else _local_peer_id())

func get_alive_player_ids() -> Array[int]:
	return _alive_peer_ids()

func apply_reward(reward_type: String, peer_id: int = -1) -> void:
	var pid := peer_id if peer_id > 0 else _local_peer_id()
	var s := _state(pid)
	if not bool(s.get("is_alive", true)):
		return
	match reward_type:
		"laser_cd":
			s["laser_cd_bonus"] = float(s.get("laser_cd_bonus", 0.0)) + 1.0
		"bullet_count":
			s["extra_bullet_count"] = int(s.get("extra_bullet_count", 0)) + 1
		"damage":
			s["extra_damage_bonus"] = int(s.get("extra_damage_bonus", 0)) + 2
		"speed":
			s["move_speed_bonus"] = float(s.get("move_speed_bonus", 0.0)) + 0.10
		"shield":
			s["shield_max_bonus"] = int(s.get("shield_max_bonus", 0)) + 20
		_:
			return
	_player_states[_peer_key(pid)] = s
	if _is_local_peer(pid):
		_sync_local_view()
	if reward_type == "shield":
		_emit_shield_changed_for_peer(pid)
	_mark_dirty()

func on_boss_started() -> void:
	boss_encounter_count += 1
	_mark_dirty()

func stop_game() -> void:
	if not game_running:
		return
	game_running = false
	_mark_dirty()
