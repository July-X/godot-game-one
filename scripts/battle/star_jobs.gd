extends Node2D
## Optional objectives on the normal battlefield. The host alone tests hits and awards loot.
const Art := preload("res://scripts/visuals/job_art.gd")
const Strip := preload("res://scripts/ui/job_strip.gd")
enum Job { REST, CARGO, RELAY, POD }
enum Reward { NONE, REPAIR, OVERDRIVE, REFILL, RESCUE, MISSED }
const DURATIONS: Array[float] = [0.0, 12.0, 12.0, 15.0]
const SCORES := [0, 80, 120, 160]
const BETWEEN := 9.0
const CONTACT := 49.0
const POP_TIME := .48
const NOTICE_TIME := 2.6

@onready var _world: Node2D = get_parent()
var _strip := Strip.new()
var _sensors: Array[Area2D] = []
var _order: Array[int] = [Job.CARGO, Job.RELAY, Job.POD]
var _rng := RandomNumberGenerator.new()
var _last := Job.REST
var _serial := 0
var _mirror := false
var _blocked := true
var _bonus_pending := false
var _reward := Reward.NONE
var _flash := Vector2.ZERO
var _burst_at := Vector2.ZERO
var _burst_age := POP_TIME
var _burst_color := Color.WHITE
var _max_hp := 8
var _sync_in := 0.0
var _clear_text := ""
var _clear_left := 0.0
var _initial_cargo := Vector4i.ZERO if GameState.flight.is_trial() else FlightPaint.station.cargo()
var _job_manifest := ""
var manifest := ""
var rescued := 0
var clears := 0
var kind := Job.REST
var completed := 0
var left := 4.0
var step := 0
var hp := Vector2i.ZERO

func _ready() -> void:
	z_index = -5
	_rng.randomize()
	_strip.name = "JobStrip"
	_world._hud.add_child(_strip)
	# Passive sensors see friendly rounds without consuming pierce or stealing homing targets.
	if _authority():
		UpgradeDraft.card_chosen.connect(_card_chosen)
		for i in 2:
			var sensor := Area2D.new()
			sensor.collision_layer = 0
			sensor.collision_mask = 3
			sensor.monitorable = false
			sensor.monitoring = false
			var collider := CollisionShape2D.new()
			var shape := RectangleShape2D.new()
			shape.size = Vector2(58, 51)
			collider.shape = shape
			sensor.add_child(collider)
			sensor.area_entered.connect(_on_contact.bind(i))
			add_child(sensor)
			_sensors.append(sensor)

func _authority() -> bool:
	return not NetworkManager.is_online() or multiplayer.is_server()

func _busy() -> bool:
	if not GameState.game_running or _world._fallback_in_progress or _world._boss_fight_active:
		return true
	if is_instance_valid(_world._elite) or _world._boss_entry_announced or GameState.rescue_peer_id != 0:
		return true
	# The quiet interval belongs to the clear notice. Only the next job waits for the transport.
	if _clear_left <= 0 and (is_instance_valid(_world._transport) or _world._first_boss_aftermath_left > 0):
		return true
	if NetworkManager.is_online() and not _world._player_entry_ready:
		return true
	for id in _world._alive_peer_ids():
		if UpgradeDraft.has_draft(id):
			return true
	return false

func _physics_process(delta: float) -> void:
	var authority := _authority()
	if not GameState.game_running or _world._fallback_in_progress:
		hide()
		_strip.hide()
		return
	_burst_age += delta
	_flash = (_flash - Vector2.ONE * delta * 6).max(Vector2.ZERO)
	if authority:
		var busy := _busy()
		if _blocked != busy:
			_blocked = busy
			_sync()
	var announcing := not _blocked and _clear_left > 0
	if announcing:
		_clear_left = maxf(0.0, _clear_left - delta)
	elif not _blocked:
		left = maxf(0.0, left - delta)
		if authority:
			_advance(delta)
	visible = not _blocked and not announcing and (kind != Job.REST or _burst_age < POP_TIME)
	for i in _sensors.size():
		var active := visible and kind in [Job.CARGO, Job.POD] and hp[i] > 0
		if active:
			_sensors[i].position = point(i)
		if _sensors[i].monitoring != active:
			_sensors[i].monitoring = active
	_strip.update_job(self, _world._hud)
	if visible:
		queue_redraw()

func _advance(delta: float) -> void:
	if kind == Job.REST:
		if _bonus_pending and left <= BETWEEN - NOTICE_TIME:
			_bonus_pending = false
			for id in _world._alive_peer_ids():
				UpgradeDraft.open_draft(id, "", true)
			GameState._mark_dirty()
		if left <= 0:
			_begin_next()
		return
	if left <= 0.0:
		_finish(Reward.MISSED)
		return
	if kind == Job.RELAY or (kind == Job.POD and hp == Vector2i.ZERO):
		var target := point(step if kind == Job.RELAY else 2)
		for id in _world._alive_peer_ids():
			var pilot: Node2D = _world._players.get(id) if NetworkManager.is_online() else _world._player
			if not is_instance_valid(pilot) or pilot.is_downed or pilot.global_position.distance_to(target) > CONTACT:
				continue
			step += 1
			if kind == Job.POD or step == 3:
				_finish(Reward.RESCUE if kind == Job.POD else Reward.REFILL, id)
			else:
				SFX.play_relay(step)
				_burst(target, Art.RELAY)
				_sync()
			break
	_sync_in -= delta
	if _sync_in <= 0.0:
		_sync()

func _begin_next() -> void:
	if _order.is_empty():
		# Use a private shuffle so moving around a crate cannot change the next wave or card draw.
		_order.assign([Job.CARGO, Job.RELAY, Job.POD])
		var index := _rng.randi_range(0, 2)
		if _order[index] == _last:
			index = (index + 1) % 3
		_order.push_front(_order.pop_at(index))
		if _rng.randi_range(0, 1):
			_order.push_back(_order.pop_at(1))
	kind = _order.pop_front()
	_last = kind
	_serial += 1
	_mirror = _serial > 1 and _rng.randi_range(0, 1) == 1
	left = DURATIONS[kind]
	_reward = Reward.NONE
	_max_hp = mini(32, 8 + 2 * (GameState.level - 1))
	hp = Vector2i.ONE * _max_hp
	step = 0
	_flash = Vector2.ZERO
	_sync()

## All coordinates derive from the same battle rectangle and elapsed time on both phones.
func point(index: int) -> Vector2:
	var field := NetworkManager.battle_size(self)
	var t := DURATIONS[kind] - left
	var side := -1 if _mirror else 1
	var half := minf(field.x * .205, 283.0)
	var center := field * .5
	match kind:
		Job.CARGO:
			# Both pilots auto-fire at ±18%. Leave the choice open until one steers.
			if NetworkManager.is_online():
				half = field.x * .28
			var wing := (-1 if index == 0 else 1) * side
			return Vector2(center.x + wing * (half + 26 * sin(t * .85)), field.y * .28 + 9 * t)
		Job.RELAY:
			var heights := [.59, .33, .60]
			return Vector2(center.x + side * (index - 1) * half, field.y * heights[index] + 13 * sin(t * 1.6 + index))
		Job.POD:
			var x := center.x + side * 65 * sin(t * .49)
			var y := field.y * .31 + 7 * t
			return Vector2(x + (0 if index == 2 else -130 if index == 0 else 130), y)
	return center

func _on_contact(round_node: Area2D, index: int) -> void:
	if not _authority() or _blocked or _busy() or kind not in [Job.CARGO, Job.POD] or hp[index] <= 0:
		return
	if not round_node.is_in_group("player_bullets") or round_node.is_queued_for_deletion():
		return
	var owner: int = round_node.owner_peer_id
	if owner <= 0 or not _world._alive_players.has(owner):
		return
	hp[index] = maxi(0, hp[index] - maxi(1, roundi(round_node._damage)))
	_flash[index] = 1.0
	if hp[index] == 0:
		if kind == Job.CARGO:
			_finish(Reward.REPAIR if index == 0 else Reward.OVERDRIVE)
			return
		_burst(point(index), Art.LOCK)
		SFX.play_latch()
	else:
		SFX.play_hit_confirm()
	_sync()

func _finish(reward: Reward, _pilot_id := 0) -> void:
	if kind == Job.REST or not _authority():
		return
	var finished := kind
	var hit := point(2 if kind != Job.CARGO else int(reward == Reward.OVERDRIVE))
	kind = Job.REST # Seal the award before any signal or second bullet can re-enter.
	_reward = reward
	left = BETWEEN
	if reward != Reward.MISSED:
		_credit_jobs(completed + 1, rescued + int(reward == Reward.RESCUE))
		_bonus_pending = completed % 3 == 0
		match reward:
			Reward.REPAIR: GameState.supply_team(6, 6, 0)
			Reward.OVERDRIVE: GameState.overdrive_left += GameState.OVERDRIVE_SECONDS
			Reward.REFILL: GameState.supply_team(0, 0, 6)
			Reward.RESCUE: GameState.supply_team(10, 4, 0)
		GameState.add_score(SCORES[finished])
		_burst(hit, ink())
		_play_reward()
	_sync()

func _play_reward() -> void:
	match _reward:
		Reward.REPAIR, Reward.OVERDRIVE: SFX.play_supply(_reward == Reward.OVERDRIVE)
		Reward.REFILL: SFX.play_relay(3)
		Reward.RESCUE: SFX.play_passenger()

func _burst(at: Vector2, tint: Color) -> void:
	_burst_at = at
	_burst_age = 0
	_burst_color = tint

## Both peers bank only the uncredited part of the host's counters, including after reconnect.
func _credit_jobs(count: int, pods: int) -> void:
	if count <= completed:
		return
	var extra := count - completed
	var arrivals := clampi(pods - rescued, 0, extra)
	completed = count
	rescued += arrivals
	var before := FlightPaint.station.cargo()
	FlightPaint.station.receive(0, extra, arrivals)
	_job_manifest = FlightPaint.station.manifest_since(before)

func cargo_summary() -> String:
	return FlightPaint.station.manifest_since(_initial_cargo, false)

func cargo_notice() -> String:
	if _clear_left > 0:
		return manifest
	if kind == Job.REST and _reward not in [Reward.NONE, Reward.MISSED] and left > BETWEEN - NOTICE_TIME:
		return _job_manifest
	return ""

## Count actual defeats. Duplicate snapshots and repeated death callbacks give no extra loot.
func clear_stage() -> void:
	if not _authority() or clears >= GameState.boss_encounter_count:
		return
	_receive_clear(clears + 1)
	_sync()

func _receive_clear(count: int) -> void:
	if count <= clears:
		return
	var extra := count - clears
	clears = count
	var before := FlightPaint.station.cargo()
	var unlocked := FlightPaint.earn(extra)
	manifest = FlightPaint.station.manifest_since(before)
	_clear_text = "第 %d 关通过 · " % count + ("哨所收到物资" if unlocked.is_empty() else "解锁%s涂装" % unlocked)
	_clear_left = 3.0

func checkpoint() -> Dictionary:
	return {"id": _serial, "job": kind, "step": step, "hp": hp, "max": _max_hp,
		"left": left, "hold": _blocked, "mirror": _mirror, "count": completed,
		"reward": _reward, "bonus": _bonus_pending, "boost": GameState.overdrive_left,
		"clears": clears, "clear_left": _clear_left, "rescued": rescued}

func _card_chosen(_pid: int, card_id: String, _index: int) -> void:
	# Send the shared clock immediately, including when the guest made the choice.
	if card_id == "overdrive":
		_sync()

func _sync() -> void:
	_sync_in = 1.0
	if NetworkManager.is_online() and multiplayer.is_server() and _world._player_entry_ready:
		_receive.rpc(GameState.get_sync_round(), checkpoint())

@rpc("authority", "reliable", "call_remote")
func _receive(round_id: int, data: Dictionary) -> void:
	if round_id == GameState.get_sync_round() and NetworkManager.recovery.deadline == 0 and GameState.game_running:
		restore(data, true)

func restore(data: Dictionary, play := false) -> void:
	if data.is_empty() or data.id < _serial or data.count < completed or data.clears < clears:
		return
	var won: bool = play and data.count > completed and kind != Job.REST
	# Earlier protocol-13 hosts only sent the most recent job's outcome.
	_credit_jobs(data.count, data.get("rescued", rescued + int(data.reward == Reward.RESCUE)))
	_receive_clear(data.clears)
	_clear_left = data.clear_left
	var at := point(2 if kind != Job.CARGO else int(data.reward == Reward.OVERDRIVE)) if won else Vector2.ZERO
	if play and kind != Job.REST and kind == data.job and _serial == data.id:
		for i in 2:
			if hp[i] > data.hp[i]:
				_flash[i] = 1.0
				if data.hp[i] == 0:
					_burst(point(i), Art.LOCK)
					SFX.play_latch()
		if data.step > step:
			_burst(point(step), Art.RELAY)
			SFX.play_relay(data.step)
	_serial = data.id
	kind = data.job
	step = data.step
	hp = data.hp
	_max_hp = data.max
	left = data.left
	_blocked = data.hold
	_mirror = data.mirror
	_reward = data.reward
	_bonus_pending = data.bonus
	GameState.overdrive_left = data.boost
	if won:
		_burst(at, ink())
		_play_reward()

func has_notice() -> bool:
	return not _blocked and (_clear_left > 0 or kind != Job.REST or GameState.overdrive_left > 0
		or (_reward != Reward.NONE and left > BETWEEN - NOTICE_TIME))

func stamps() -> int:
	return 3 if _bonus_pending else completed % 3

func seconds() -> float:
	if _clear_left > 0:
		return 0
	return left if kind != Job.REST else GameState.overdrive_left

func ratio() -> float:
	if _clear_left > 0:
		return _clear_left / 3.0
	if kind != Job.REST:
		return left / DURATIONS[kind]
	return minf(1.0, GameState.overdrive_left / GameState.OVERDRIVE_SECONDS) if GameState.overdrive_left > 0 else 1.0

func ink() -> Color:
	if _clear_left > 0:
		return Strip.GOLD
	if kind == Job.RELAY or _reward == Reward.REFILL:
		return Art.RELAY
	if kind == Job.POD or _reward == Reward.OVERDRIVE:
		return Art.BOOST
	return Art.REPAIR

func message() -> String:
	if _clear_left > 0:
		return _clear_text
	match kind:
		Job.CARGO: return "补给 · 瞄准一舱击破"
		Job.RELAY: return "接力 · 穿过亮环  %d / 3" % step
		Job.POD: return "救援 · 击破两侧锁扣" if hp != Vector2i.ZERO else "救援 · 飞入接应圈"
	if _bonus_pending:
		return "集齐 3 枚星章 · 加选一张"
	if GameState.overdrive_left > 0 and left <= BETWEEN - NOTICE_TIME:
		return "主炮加速中"
	match _reward:
		Reward.REPAIR: return "机体与护盾修复  +80 分"
		Reward.OVERDRIVE: return "主炮加速  +80 分" if left > BETWEEN - NOTICE_TIME else "主炮加速中"
		Reward.REFILL: return "技能冷却减 6 秒  +120 分"
		Reward.RESCUE: return "救援成功  +160 分"
		Reward.MISSED: return "信号消失 · 保留已有星章"
	return ""

func _draw() -> void:
	if kind == Job.RELAY:
		for i in range(step, 3):
			if i < 2:
				draw_dashed_line(point(i), point(i + 1), Color("#76d9ca", .36), 2, 8)
			Art.ring(self, point(i), i + 1, i == step, left)
	elif kind in [Job.CARGO, Job.POD]:
		if kind == Job.POD:
			for i in 2:
				if hp[i] > 0:
					draw_dashed_line(point(i), point(2), Art.STEEL, 5, 9)
			Art.pod(self, point(2), hp == Vector2i.ZERO, left)
		for i in 2:
			if hp[i] > 0:
				Art.crate(self, point(i), i == 1, float(hp[i]) / _max_hp, _flash[i], kind == Job.POD)
	if _burst_age < POP_TIME:
		Art.burst(self, _burst_at, _burst_color, _burst_age)
