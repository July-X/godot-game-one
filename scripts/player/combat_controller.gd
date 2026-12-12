extends Node
const Palette = preload("res://scripts/visuals/palette.gd")
const ScatterBloom = preload("res://scripts/visuals/scatter_bloom.gd")
const PORT_FLARE := preload("res://assets/sprites/bullets/muzzle.png")
const SEEKER_POD := preload("res://assets/sprites/bullets/seeker_pod.png")
## 战斗控制器
##
## 负责：普攻、技能（散射/激光）、追踪导弹、自动拾取。
## 消费来自 ActionRouter 的动作请求，并统一校验冷却。

@onready var _player: CharacterBody2D = get_parent() as CharacterBody2D
@onready var _action_router: Node = _player.get_node("ActionRouter") if _player.has_node("ActionRouter") else null

var _shoot_timer: float = 0.0
var _muzzle_tween: Tween
var _ports := PackedVector3Array()
var _port_flashes: Node2D
var _missile_timer: float = 0.0

var _bullet_scene = preload("res://scenes/entities/bullet.tscn")
var _missile_scene = preload("res://scenes/entities/homing_missile.tscn")
var _laser_scene = preload("res://scenes/entities/laser_bolt.tscn")

var _missile_pods: Array[Node2D] = []
var _missile_pod_built: int = 0
var _pickup_radius: float = 280.0
var _pickup_frame_skip: int = 0

const REWARD_VOLLEY_MAX_AGE_MS := 900
const REWARD_VOLLEY_MAX_CANDIDATES := 16
var _first_boss_cannon_reward := ""
var _first_boss_cannon_before := -1.0
var _capture_first_boss_volley := false
var _first_boss_volley_positions := PackedVector2Array()
var _first_boss_volley_candidates: Array[Dictionary] = []
var _first_boss_muzzle_cue: Node2D


func update(delta: float) -> void:
	_shoot_timer -= delta
	_spawn_homing_missiles(delta)
	_try_pickup_nearby()

	# The joining pilot can move as soon as it binds, but its first volley waits for the room acknowledgement.
	var waiting_for_remix: bool = GameState.rift_remix and NetworkManager.is_online() and not NetworkManager.is_host \
		and not _player.get_parent()._player_entry_ready
	if _shoot_timer <= 0.0 and not waiting_for_remix:
		_shoot()

	_consume_actions()


func _ready() -> void:
	GameState.skill_used.connect(_on_skill_used)
	GameState.laser_used.connect(_on_laser_used)
	# 让所有炮口共用原来的闪光时钟和一个画布，保留原贴图用于首领奖励提示。
	var muzzle := _player.get_node_or_null("MuzzleFlash") as Sprite2D
	if not muzzle:
		return
	muzzle.self_modulate.a = 0.0
	_port_flashes = Node2D.new()
	muzzle.add_child(_port_flashes)
	_port_flashes.z_index = -1
	_port_flashes.position = -muzzle.position
	_port_flashes.draw.connect(_draw_ports)


func reset_shoot_timer() -> void:
	_shoot_timer = GameState.get_shoot_cooldown(_player.peer_id)


func cancel_pending_casts() -> void:
	if _player.peer_id == NetworkManager.local_player_id():
		GameState.clear_unconfirmed_actions()


## ── 子弹生成辅助（消除多人同步代码重复） ──────────────

func _spawn_bullet(pos: Vector2, angle: float, damage: int, is_player: bool, level: int, speed: float, scatter := false) -> void:
	if is_player and not scatter:
		var port := _player.to_local(pos)
		_ports.append(Vector3(port.x, port.y, angle - _player.global_rotation + PI * 0.5))
	if _capture_first_boss_volley:
		_first_boss_volley_positions.append(pos)
	var owner_peer: int = _player.peer_id if is_player else -1
	if NetworkManager.is_online():
		## 联机统一走服务器权威：
		## - Host: 本地生成并广播
		## - Client: 仅上报请求，不本地生成，避免重复碰撞结算
		var _m = get_tree().current_scene
		if _m and _m.has_method("register_bullet_spawn"):
			_m.register_bullet_spawn(pos, angle, damage, is_player, level, speed,
			Palette.PLAYER_BULLET if is_player else Color(1, 1, 1, 1), owner_peer, scatter)
		if not multiplayer.is_server():
			return
	var bullet := Pool.acquire("bullet", _bullet_scene)
	get_tree().current_scene.add_child(bullet)
	bullet.setup(pos, angle, damage, is_player, level, speed, owner_peer)
	## 把持有者的构筑（贯穿/溅射/追踪/弹速）灌进子弹。
	## 必须在 setup 之后：setup 会把 pierce/splash/homing 重置为默认值。
	if is_player:
		bullet.apply_owner_cards(owner_peer if owner_peer > 0 else _player.peer_id)


## ── 普攻 ────────────────────────────────────────────

func _shoot() -> void:
	_ports.clear()
	if NetworkManager.is_online() and not multiplayer.is_server():
		var battle := _player.get_parent()
		if battle.get("_entry_shot_trace"):
			battle._trace_entry_shot("auto_fire", _player.peer_id, GameState.get_bullet_count(_player.peer_id))
	_shoot_timer = GameState.get_shoot_cooldown(_player.peer_id)
	SFX.play_shoot()

	var base_angle: float = _player.rotation - PI * 0.5
	var bullet_count: int = GameState.get_bullet_count(_player.peer_id)
	var level: int = GameState.get_shoot_level(_player.peer_id)
	var damage: int = GameState.get_bullet_damage(_player.peer_id)
	if not _first_boss_cannon_reward.is_empty():
		var realized := bullet_count if _first_boss_cannon_reward == "bullet_count" else damage
		_capture_first_boss_volley = realized > _first_boss_cannon_before
	var speed := GameState.get_main_cannon_speed()
	if NetworkManager.is_online() and not multiplayer.is_server():
		speed = GameState.MAIN_CANNON_SPEED
	var engine_offset: Vector2 = Vector2.from_angle(base_angle) * 24
	var perp: Vector2 = Vector2(-sin(base_angle), cos(base_angle))

	if level >= 12:
		var spread_angles: Array[float] = [-0.3, -0.15, 0.0, 0.15, 0.3]
		for i in range(bullet_count):
			var a: float = base_angle + spread_angles[i % spread_angles.size()] * (0.5 + (level - 12) * 0.1)
			var spread_offset: float = (i - bullet_count / 2.0) * 18.0
			var offset: Vector2 = perp * spread_offset
			_spawn_bullet(_player.global_position + engine_offset + offset, a, damage, true, level, speed)
	elif level >= 8:
		var max_spread: float = 16.0 + level
		var positions: Array[float] = []
		for i in range(bullet_count):
			positions.append(-max_spread + i * (max_spread * 2.0 / max(bullet_count - 1, 1)))
		for i in bullet_count:
			var a: float = base_angle + positions[i] * 0.008
			var offset: Vector2 = perp * positions[i]
			_spawn_bullet(_player.global_position + engine_offset + offset, a, damage, true, level, speed)
	elif level >= 4:
		var max_spread: float = 12.0 + level * 3.0
		var positions: Array[float] = []
		for i in range(bullet_count):
			positions.append(-max_spread + i * (max_spread * 2.0 / max(bullet_count - 1, 1)))
		for i in bullet_count:
			var offset: Vector2 = perp * positions[i]
			_spawn_bullet(_player.global_position + engine_offset + offset, base_angle, damage, true, level, speed)
	else:
		var max_spread: float = 10.0 + level * 2.0
		var positions: Array[float] = []
		for i in range(bullet_count):
			positions.append(-max_spread + i * (max_spread * 2.0 / max(bullet_count - 1, 1)))
		for i in bullet_count:
			var offset: Vector2 = perp * positions[i]
			_spawn_bullet(_player.global_position + engine_offset + offset, base_angle, damage, true, level, speed)

	_show_muzzle_flash()
	if _capture_first_boss_volley:
		_finish_first_boss_reward_volley(damage)


func arm_first_boss_cannon_reward(reward_type: String, previous_value: float) -> void:
	var supported_value := (GameState.get_bullet_count(_player.peer_id) if reward_type == "bullet_count"
		else GameState.get_bullet_damage(_player.peer_id))
	if previous_value < 0.0 or supported_value <= previous_value:
		return
	_first_boss_cannon_reward = reward_type
	_first_boss_cannon_before = previous_value


func _finish_first_boss_reward_volley(damage: int) -> void:
	_capture_first_boss_volley = false
	var positions := _first_boss_volley_positions
	_first_boss_volley_positions = PackedVector2Array()
	if positions.is_empty():
		return
	# 均匀分布的两端往往已存在。第一道内侧弹线对应这轮实际新增的发射位置。
	var offset := _player.to_local(positions[mini(1, positions.size() - 1)])
	if not NetworkManager.is_online() or multiplayer.is_server():
		_show_first_boss_reward_muzzle(offset)
		return
	# 加入端等房主原有的弹体回送。保留短队列以允许上一批上传丢失。
	_first_boss_volley_candidates.append({
		"positions": positions, "damage": damage, "offset": offset,
		"expires": Time.get_ticks_msec() + REWARD_VOLLEY_MAX_AGE_MS,
	})
	if _first_boss_volley_candidates.size() > REWARD_VOLLEY_MAX_CANDIDATES:
		_first_boss_volley_candidates.pop_front()


func confirm_first_boss_reward_volley(data: Array) -> void:
	if _first_boss_volley_candidates.is_empty() or _player.is_downed:
		return
	var now := Time.get_ticks_msec()
	while not _first_boss_volley_candidates.is_empty() and int(_first_boss_volley_candidates.front().expires) < now:
		_first_boss_volley_candidates.pop_front()
	for candidate in _first_boss_volley_candidates:
		if _matches_first_boss_volley(data, candidate.positions, candidate.damage):
			_show_first_boss_reward_muzzle(candidate.offset)
			return


func _matches_first_boss_volley(data: Array, positions: PackedVector2Array, damage: int) -> bool:
	# 主炮每次同步排队，单轮中间不会插入其他槽位或者其他武器的弹体。
	for start in range(data.size() - positions.size() + 1):
		var matched := true
		for i in positions.size():
			var row: Array = data[start + i]
			if row.size() < 11 or not bool(row[4]) or int(row[10]) != _player.peer_id \
					or int(row[3]) != damage or Vector2(row[0], row[1]) != positions[i]:
				matched = false
				break
		if matched:
			return true
	return false


func _show_first_boss_reward_muzzle(added_port: Vector2) -> void:
	var reward_type := _first_boss_cannon_reward
	_first_boss_cannon_reward = ""
	_first_boss_volley_candidates.clear()
	var muzzle := _player.get_node_or_null("MuzzleFlash") as Sprite2D
	if not muzzle or not muzzle.texture:
		return
	var cue := Node2D.new()
	cue.name = "FirstBossRewardMuzzle"
	cue.set_meta("reward_type", reward_type)
	_player.add_child(cue)
	_first_boss_muzzle_cue = cue
	var flare := Sprite2D.new()
	flare.texture = muzzle.texture
	if reward_type == "bullet_count":
		flare.position = added_port
		flare.scale = Vector2(0.85, 1.25)
		flare.modulate = Color("#9de5ffd7")
		var port := Line2D.new()
		port.position = added_port
		port.points = PackedVector2Array([Vector2(-5, 4), Vector2(-4, -3), Vector2(4, -3), Vector2(5, 4)])
		port.width = 2.0
		port.default_color = Color("#bef0ff")
		cue.add_child(port)
	else:
		flare.position = muzzle.position
		flare.scale = Vector2(1.4, 1.7)
		flare.modulate = Color("#ffac68da")
	cue.add_child(flare)
	var fade := cue.create_tween()
	fade.tween_property(cue, "modulate:a", 0.0, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fade.tween_callback(cue.queue_free)


func clear_first_boss_reward_visuals() -> void:
	_first_boss_volley_candidates.clear()
	if is_instance_valid(_first_boss_muzzle_cue):
		_first_boss_muzzle_cue.hide()
		_first_boss_muzzle_cue.queue_free()
		_first_boss_muzzle_cue = null


## ── 技能 ────────────────────────────────────────────

func fire_ring_shotgun() -> void:
	var count: int = 16
	var base_angle: float
	if _player.get_node("MotionController") and _player.get_node("MotionController").get("mobile_mode"):
		base_angle = _player.rotation - PI * 0.5
	else:
		var mouse_pos := _player.get_global_mouse_position()
		base_angle = _player.global_position.angle_to_point(mouse_pos)
	var perp: Vector2 = Vector2(-sin(base_angle), cos(base_angle))
	var engine_offset: Vector2 = Vector2.from_angle(base_angle) * 24
	var damage: int = GameState.get_bullet_damage(_player.peer_id) + 2
	var bloom := ScatterBloom.new()
	get_tree().current_scene.add_child(bloom)
	bloom.launch(_player.global_position + engine_offset + perp * 8.0, base_angle, count)
	for i in range(count):
		var a: float = base_angle + i * TAU / count
		var offset: Vector2 = perp * 8.0 + Vector2(cos(a), sin(a)) * 4.0
		_spawn_bullet(_player.global_position + engine_offset + offset, a, damage, true, 5, 500.0, true)


func fire_laser() -> void:
	var count: int = 3
	var damage := GameState.get_laser_damage(_player.peer_id)
	var priority_target := _find_priority_enemy()
	var base_angle: float = _player.rotation - PI * 0.5
	if priority_target != null:
		base_angle = _player.global_position.angle_to_point(priority_target.global_position)
	var online := NetworkManager.is_online()
	var spawn_locally := not online or multiplayer.is_server()
	var battle := get_tree().current_scene
	for i in range(count):
		var angle: float = base_angle + (i - 1) * 0.15
		var pos: Vector2 = _player.global_position + Vector2.from_angle(angle) * 28
		if spawn_locally:
			var bolt := _laser_scene.instantiate()
			battle.add_child(bolt)
			bolt.setup(pos, angle, damage, _player.peer_id)
		if online and battle.has_method("register_laser_spawn"):
			battle.register_laser_spawn(pos, angle, damage, _player.peer_id)
	SFX.play_laser()


func show_calibration_flash() -> void:
	var ring := Line2D.new()
	ring.position = Vector2(0, -23)
	ring.default_color = Palette.CARD_STYLE
	ring.width = 2.5
	ring.closed = true
	ring.points = PackedVector2Array([Vector2(0, -7), Vector2(7, 0), Vector2(0, 7), Vector2(-7, 0)])
	ring.z_index = 2
	_player.add_child(ring)
	var tween := ring.create_tween().set_parallel()
	tween.tween_property(ring, "scale", Vector2.ONE * 2.5, 0.38)
	tween.tween_property(ring, "modulate:a", 0.0, 0.38)
	tween.chain().tween_callback(ring.queue_free)


func _draw_ports() -> void:
	var size := Vector2.ONE * (0.74 if _ports.size() > 4 else 1.0)
	for port in _ports:
		_port_flashes.draw_set_transform(Vector2(port.x, port.y), port.z, size)
		_port_flashes.draw_texture(PORT_FLARE, Vector2(-16, -23))


func _show_muzzle_flash() -> void:
	var muzzle_flash := _player.get_node_or_null("MuzzleFlash") as Sprite2D
	if not muzzle_flash:
		return
	if _muzzle_tween:
		_muzzle_tween.kill()
	_port_flashes.queue_redraw()
	muzzle_flash.modulate.a = 1.0
	muzzle_flash.show()
	_muzzle_tween = create_tween()
	_muzzle_tween.tween_property(muzzle_flash, "modulate:a", 0.0, 0.072)
	_muzzle_tween.tween_callback(muzzle_flash.hide)


func _consume_actions() -> void:
	if not _action_router:
		return
	var actions: Array[String] = _action_router.consume_actions()
	for action in actions:
		match action:
			"skill":
				GameState.use_skill(_player.peer_id)
			"laser":
				GameState.use_laser(_player.peer_id)


func _on_skill_used(peer_id: int) -> void:
	if peer_id != _player.peer_id or _player.is_downed:
		return
	fire_ring_shotgun()


func _on_laser_used(peer_id: int) -> void:
	if peer_id != _player.peer_id or _player.is_downed:
		return
	fire_laser()


## ── 追踪导弹 ────────────────────────────────────────

func _get_missile_tier() -> int:
	var level: int = GameState.get_shoot_level(_player.peer_id)
	return mini(level / 5, 5)

func _get_missile_damage() -> int:
	var tier: int = _get_missile_tier()
	var dmg: int = (GameState.get_bullet_damage(_player.peer_id) + 2) * int(pow(1.5, tier - 1))
	return dmg

func _get_missile_interval() -> float:
	var tier: int = _get_missile_tier()
	return 1.5 / tier

func _build_missile_pods() -> void:
	var tier: int = _get_missile_tier()
	if tier <= _missile_pod_built:
		return
	while _missile_pods.size() > 0:
		var p: Node2D = _missile_pods.pop_back()
		p.queue_free()
	_missile_pod_built = tier
	for i in range(tier):
		var pod := Sprite2D.new()
		pod.texture = SEEKER_POD
		pod.z_index = -1
		_player.add_child(pod)
		_missile_pods.append(pod)

func _update_missile_pods() -> void:
	var tier: int = _get_missile_tier()
	if tier != _missile_pod_built:
		_build_missile_pods()
	var rear: Vector2 = Vector2.RIGHT.rotated(_player.rotation + PI) * 48
	var perp: Vector2 = Vector2.UP.rotated(_player.rotation)
	var spacing: float = 18.0
	var start: float = -(tier - 1) * spacing * 0.5
	var charge := clampf(_missile_timer / _get_missile_interval(), 0.0, 1.0) if tier > 0 else 0.0
	for i in range(tier):
		if i < _missile_pods.size():
			_missile_pods[i].global_position = _player.global_position + rear + perp * (start + i * spacing)
			_missile_pods[i].modulate = Color("#5992be").lerp(Color.WHITE, charge)

func _spawn_homing_missiles(delta: float) -> void:
	var tier: int = _get_missile_tier()
	if tier <= 0:
		return
	_update_missile_pods()
	_missile_timer += delta
	if _missile_timer < _get_missile_interval():
		return
	_missile_timer = 0.0
	var priority_target := _find_priority_enemy()
	for i in range(tier):
		if i < _missile_pods.size():
			var pos: Vector2 = _missile_pods[i].global_position
			var angle: float = _player.rotation + PI + (i - (tier - 1) * 0.5) * 0.15
			if priority_target != null:
				angle = pos.angle_to_point(priority_target.global_position) + (i - (tier - 1) * 0.5) * 0.08
			var missile := _missile_scene.instantiate()
			get_tree().current_scene.add_child(missile)
			missile.setup(pos, angle, _get_missile_damage(), _player.peer_id)

func _find_priority_enemy() -> Node2D:
	var enemies := get_tree().get_nodes_in_group("enemies")
	var best_priority: Node2D = null
	var best_priority_dist: float = INF
	var best_any: Node2D = null
	var best_any_dist: float = INF
	for e in enemies:
		if not (e is Node2D) or not is_instance_valid(e):
			continue
		var node := e as Node2D
		var d: float = _player.global_position.distance_squared_to(node.global_position)
		if _is_priority_enemy(node):
			if d < best_priority_dist:
				best_priority_dist = d
				best_priority = node
		elif d < best_any_dist:
			best_any_dist = d
			best_any = node
	return best_priority if best_priority != null else best_any

func _is_priority_enemy(node: Node) -> bool:
	return node.is_in_group("boss") or node.has_method("get_network_shield")


## ── 自动拾取 ────────────────────────────────────────

func update_pickup_radius() -> void:
	_pickup_radius = 420.0
	var pickup_area: Area2D = _player.get_node("PickupArea") as Area2D if _player.has_node("PickupArea") else null
	if pickup_area and pickup_area.get_child_count() > 0:
		pickup_area.get_child(0).shape.radius = _pickup_radius

func _try_pickup_nearby() -> void:
	_pickup_frame_skip += 1
	if _pickup_frame_skip % 4 != 0:
		return
	var powerups := get_tree().get_nodes_in_group("powerups")
	for pu in powerups:
		if pu.is_inside_tree() and _player.global_position.distance_to(pu.global_position) < _pickup_radius:
			if pu.has_method("start_magnet"):
				pu.start_magnet(_player)
