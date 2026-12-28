extends Area2D

signal card_effect(card: String, target: Node2D)
const Palette = preload("res://scripts/visuals/palette.gd")
const HOMING_RANGE := 420.0
## 子弹 — 支持对象池复用

var _direction: Vector2 = Vector2.ZERO
var _speed: float = 600.0
var _damage: float = 1.0
var _is_player_bullet: bool = true
var _lifetime: float = 4.0
var _has_bounced: bool = false
var _level: int = 1
## 构筑：贯穿剩余次数。0 = 普通子弹（一击即消），>0 = 还能再打穿 N 个目标。
## 记录已命中的目标是为了避免同一颗子弹在同一帧对同一个敌人反复结算伤害。
var _pierce_left: int = 0
var _pierced: Array = []
var _splash_radius: float = 0.0
var _homing_strength: float = 0.0
var _pooled: bool = false
var _is_network_ghost: bool = false
var owner_peer_id: int = -1
var ordinary_enemy_round := 0
# 只有主战场普通机的预告弹使用这条曲线。负数表示匀速弹。
const LAUNCH_TIME := 0.28
const LAUNCH_RATIO := 0.30
var _launch_age := -1.0

@onready var _sprite: Sprite2D = $Sprite2D

func _ready() -> void:
	## 子弹速度可达数百 px/s，物理 60Hz 时单个物理帧位移接近 10px。
	## 开物理插值后引擎会在两个物理帧之间补位置，对高速抛射物而言
	## 命中判定与渲染位置会错开半帧（视觉上像"打偏"），因此显式关闭。
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if not is_connected("body_entered", _on_body_entered):
		body_entered.connect(_on_body_entered)
	if not is_connected("area_entered", _on_area_entered):
		area_entered.connect(_on_area_entered)

## 从对象池取出后调用此方法替代第二次 _ready
func reset() -> void:
	_direction = Vector2.ZERO
	_speed = 600.0
	_damage = 1.0
	_has_bounced = false
	_level = 1
	_lifetime = 4.0
	_is_network_ghost = false
	owner_peer_id = -1
	ordinary_enemy_round = 0
	if _launch_age >= 0.0:
		_launch_age = -1.0
		queue_redraw()
	_pierce_left = 0
	_pierced.clear()
	_splash_radius = 0.0
	_homing_strength = 0.0
	remove_from_group("player_bullets")
	remove_from_group("enemy_bullets")
	_apply_bullet_appearance()


## 从持有者的构筑读取行为开关。每颗子弹生成时取一次，之后不再查——
## 子弹可能存活好几秒，构筑在这期间不会变，查了也没用。
func apply_owner_cards(pid: int) -> void:
	if not _is_player_bullet:
		return
	_pierce_left = GameState.get_bullet_pierce(pid)
	_splash_radius = GameState.get_splash_radius(pid) if GameState.get_bullet_splash(pid) else 0.0
	_homing_strength = 1.8 if GameState.get_bullet_homing(pid) else 0.0
	_speed += GameState.get_bullet_speed_bonus(pid)


## 命中一个敌人。返回 true 表示子弹应该被消耗掉。
##
## 贯穿不依赖 Area2D 的 monitoring 开关：area_entered 只在"进入"时触发一次，
## 子弹停在敌人身上不会重复上报，靠 _pierced 去重就够了。
## 额外去重 monitoring 反而有风险（关了忘开 / 开了忘关）。
func _resolve_hit(target: Node) -> bool:
	if _pierced.has(target):
		return false
	_pierced.append(target)
	if _pierced.size() == 2 and card_effect.has_connections():
		card_effect.emit("pierce", target)
	if _splash_radius > 0.0:
		_splash_damage(get_tree().get_nodes_in_group("enemies"), target)
	if _pierce_left > 0:
		_pierce_left -= 1
		return false
	return true


## 溅射：对半径内的其他敌人造成一半伤害。直接伤害已在调用方结算过。
func _splash_damage(enemies: Array, excluded: Node = null) -> void:
	var origin: Vector2 = global_position
	for e: Node in enemies:
		if e == excluded or not is_instance_valid(e) or not e.has_method("take_damage"):
			continue
		if e is Node2D and (e as Node2D).global_position.distance_to(origin) <= _splash_radius:
			var impact := _impact_for(e)
			var observed := card_effect.has_connections() and not _pierced.has(e) and e.is_in_group("ordinary_enemies")
			var before: int = e.health if observed else 0
			e.take_damage(_damage * 0.5, owner_peer_id)
			if observed and e.health < before:
				card_effect.emit("splash", e)
			Pool.spawn_hit((e as Node2D).global_position, impact)

func setup(pos: Vector2, angle: float, damage: float, is_player: bool, level: int = 1, speed: float = 600.0, owner_id: int = -1) -> void:
	global_position = pos
	_direction = Vector2.from_angle(angle)
	rotation = angle + PI * 0.5
	_damage = damage
	_is_player_bullet = is_player
	# 第 3 层是普通敌机和精英。第 1 层有战机与母舰，敌我两种子弹都保留。
	set_collision_mask_value(3, is_player)
	_has_bounced = false
	_level = level
	_speed = speed
	owner_peer_id = owner_id
	remove_from_group("player_bullets")
	remove_from_group("enemy_bullets")
	if is_player:
		add_to_group("player_bullets")
	else:
		add_to_group("enemy_bullets")
	_apply_bullet_appearance()

func set_network_ghost(v: bool) -> void:
	_is_network_ghost = v

func _exit_tree() -> void:
	remove_from_group("player_bullets")
	remove_from_group("enemy_bullets")

## 折返点和重连快照走同一条显示路径；快照里的速度已包含反弹变化。
func set_bounced(value: bool) -> void:
	if value == _has_bounced:
		return
	_has_bounced = value
	_apply_bullet_appearance()


func _apply_bullet_appearance() -> void:
	z_index = Palette.FRIENDLY_RICOCHET_Z if _is_player_bullet and _has_bounced else 0
	# 玩家直射与散射只把图像降一层，在交叉处让敌弹保持完整轮廓。
	_sprite.z_index = -1 if _is_player_bullet and not _has_bounced else 0
	_sprite.offset = Vector2.ZERO
	if _is_player_bullet and _has_bounced:
		_sprite.texture = SpriteFactory.create_ricochet_sprite()
		_sprite.scale = Vector2.ONE
		_sprite.modulate = Palette.FRIENDLY_RICOCHET
	elif _is_player_bullet:
		# 最高外形沿用第四档，射速和伤害仍使用原始等级。光尾只向弹芯后方延伸。
		_sprite.texture = SpriteFactory.create_bullet_sprite(true, mini(_level, 4))
		_sprite.offset.y = maxf(0.0, (_sprite.texture.get_height() - 32.0) * 0.5)
		var scale_val: float = (0.6 + min(_damage * 0.08, 0.6)) * 0.55
		_sprite.scale = Vector2(scale_val, scale_val)
		_sprite.modulate = Palette.PLAYER_BULLET
	else:
		_sprite.texture = SpriteFactory.create_bullet_sprite(false, 1)
		## 敌弹视觉尺寸比玩家弹略大：弹幕游戏里"看起来更大"会被读成
		## "更难躲"，能提前给玩家心理准备。判定框不变，不影响实际难度。
		_sprite.scale = Vector2(0.78, 0.78)
		_sprite.modulate = Color.WHITE


## 「追踪回路」卡的转向：朝最近敌人缓慢修正方向。
## 强度刻意做得很低（1.8 rad/s）——卡面写的是"轻微追踪"，
## 追踪太强就变成自动瞄准，玩家不需要走位了，构筑反而破坏手感。
func _steer_to_nearest_enemy(delta: float) -> void:
	var tree := get_tree()
	var count := tree.get_node_count_in_group(&"enemies")
	if count == 0:
		return
	var origin := global_position
	var aim: Vector2
	if count == 1:
		# 母舰独自在场时，数百发子弹无需分别复制名单。援军入场后立即恢复逐架比较。
		var only := tree.get_first_node_in_group(&"enemies") as Node2D
		if not only or _pierced.has(only):
			return
		aim = only.get_global_position()
		if origin.distance_to(aim) >= HOMING_RANGE:
			return
	else:
		var best: Node2D
		var best_d := HOMING_RANGE
		for enemy: Node2D in Pool.homing_targets():
			# 直接调用引擎方法，避免逐架查属性。每发仍读最新坐标。
			var d := origin.distance_to(enemy.get_global_position())
			if d < best_d and not _pierced.has(enemy):
				best_d = d
				best = enemy
		if best == null:
			return
		aim = best.get_global_position()
	var want := origin.direction_to(aim)
	_direction = _direction.lerp(want, clampf(_homing_strength * delta, 0.0, 1.0)).normalized()
	rotation = _direction.angle() + PI * 0.5

func begin_ordinary_flight(round_id: int) -> void:
	ordinary_enemy_round = round_id
	_launch_age = 0.0
	queue_redraw()


## 对 smoothstep 速度积分，结果乘巡航速度就是从炮口起算的路程。
## 跨过加速终点的那一帧也只走实际应走的距离。
static func launch_travel_time(age: float) -> float:
	var u := minf(age / LAUNCH_TIME, 1.0)
	return age - LAUNCH_TIME * (1.0 - LAUNCH_RATIO) * u * (1.0 - u * u * (1.0 - 0.5 * u))


func _draw() -> void:
	if _launch_age < 0.0:
		return
	# +Y 指向弹尾，颜色继承弹体。只延长透明尾焰，实心弹头和判定不缩放。
	var ratio := lerpf(LAUNCH_RATIO, 1.0, smoothstep(0.0, LAUNCH_TIME, _launch_age))
	var tip := 5.0 + minf(15.0, _speed * ratio * 0.016)
	draw_colored_polygon([Vector2(-3, 2), Vector2(3, 2), Vector2(0, tip)], Color(1, 1, 1, 0.24))
	draw_colored_polygon([Vector2(-1.5, 2), Vector2(1.5, 2), Vector2(0, tip * 0.78)], Color(1, 1, 1, 0.55))


func _physics_process(delta: float) -> void:
	if _homing_strength > 0.0:
		_steer_to_nearest_enemy(delta)
	var travel := delta
	if _launch_age >= 0.0 and _launch_age < LAUNCH_TIME:
		var previous := _launch_age
		_launch_age += delta
		travel = launch_travel_time(_launch_age) - launch_travel_time(previous)
		queue_redraw()
	var at := global_position + _direction * _speed * travel
	_lifetime -= delta

	## 屏幕外裁剪：超出屏幕一定距离后回收
	var screen := NetworkManager.battle_size(self)
	var margin: float = 60.0

	if _is_player_bullet and not _has_bounced:
		var b_margin: float = 10.0
		var bounced: bool = false
		if at.x < b_margin:
			at.x = b_margin
			_direction.x = absf(_direction.x)
			bounced = true
		elif at.x > screen.x - b_margin:
			at.x = screen.x - b_margin
			_direction.x = -absf(_direction.x)
			bounced = true
		if at.y < b_margin:
			at.y = b_margin
			_direction.y = absf(_direction.y)
			bounced = true
		elif at.y > screen.y - b_margin:
			at.y = screen.y - b_margin
			_direction.y = -absf(_direction.y)
			bounced = true
		if bounced:
			_speed *= 1.3
			_direction = _direction.normalized()
			rotation = _direction.angle() + PI * 0.5
			set_bounced(true)

	global_position = at
	if at.x < -margin or at.x > screen.x + margin \
		or at.y < -margin or at.y > screen.y + margin:
		_recycle()
		return

	if _lifetime <= 0:
		_recycle()

func _recycle() -> void:
	Pool.release(self)

func _on_body_entered(body: Node2D) -> void:
	if not GameState.game_running:
		return
	if NetworkManager.is_online() and _is_network_ghost:
		return
	if _is_player_bullet:
		## 多人：Client 子弹击中本地幽灵敌人 → 报告 Host
		if body.is_in_group("enemies") and body.has_method("take_damage"):
			var impact := _impact_for(body)
			var steady := _needs_steady_camera(body, impact)
			if NetworkManager.is_online() and not multiplayer.is_server():
				if body.has_method("get_entity_id"):
					var attacker_peer := owner_peer_id
					if attacker_peer <= 0:
						attacker_peer = NetworkManager.local_player_id()
					GameState._rpc_report_enemy_hit.rpc_id(1, body.get_entity_id(), maxi(1, int(round(_damage))), attacker_peer)
				_spawn_hit(impact, steady)
				_recycle()
			else:
				_apply_direct_damage(body)
				_spawn_hit(impact, steady)
				if _resolve_hit(body):
					_recycle()
	else:
		if body.is_in_group("player") and body.has_method("take_damage"):
			## 多人：Client 端玩家中弹 → 报告 Host
			if NetworkManager.is_online() and not multiplayer.is_server():
				var pid: int = body.peer_id
				GameState._rpc_report_player_hit.rpc_id(1, maxi(1, int(round(_damage))), pid)
				_spawn_hit(Pool.Impact.LEGACY)
				_recycle()
			else:
				var source: String = "弹幕子弹"
				if _damage >= 0.45:
					source = "狙击子弹"
				elif _damage >= 0.25:
					source = "散弹子弹"
				GameState.death_message = "被 " + source + " 击落"
				body.take_damage(_damage)
				_spawn_hit(Pool.Impact.LEGACY)
				_recycle()

func _on_area_entered(area: Area2D) -> void:
	if not GameState.game_running:
		return
	if NetworkManager.is_online() and _is_network_ghost:
		return
	if _is_player_bullet:
		if area.is_in_group("enemy_hitbox") and area.get_parent().has_method("take_damage"):
			var enemy := area.get_parent()
			var impact := _impact_for(enemy)
			var steady := _needs_steady_camera(enemy, impact)
			if NetworkManager.is_online() and not multiplayer.is_server():
				if enemy.has_method("get_entity_id"):
					var attacker_peer := owner_peer_id
					if attacker_peer <= 0:
						attacker_peer = NetworkManager.local_player_id()
					GameState._rpc_report_enemy_hit.rpc_id(1, enemy.get_entity_id(), maxi(1, int(round(_damage))), attacker_peer)
				_spawn_hit(impact, steady)
				_recycle()
			else:
				_apply_direct_damage(enemy)
				_spawn_hit(impact, steady)
				if _resolve_hit(enemy):
					_recycle()

func _apply_direct_damage(target: Node2D) -> void:
	if _pierced.has(target):
		return
	if target.has_method("has_projectile_flank_window") and target.has_projectile_flank_window():
		target.take_projectile_damage(_damage, owner_peer_id, global_position)
	else:
		target.take_damage(_damage, owner_peer_id)

func _impact_for(target: Node) -> Pool.Impact:
	if not target.is_in_group("boss") and target.has_method("has_impact_shield") and target.has_impact_shield():
		return Pool.Impact.SHIELD
	return Pool.contact_for(target)

# Capture before damage: the hit may break the shield, finish the attack or kill the boss.
func _needs_steady_camera(target: Node, impact: Pool.Impact) -> bool:
	if impact != Pool.Impact.BOSS_SHIELD and impact != Pool.Impact.BOSS_HULL:
		return false
	return target.has_method("uses_steady_hit_feedback") and target.uses_steady_hit_feedback()

func _spawn_hit(impact: Pool.Impact, steady_camera: bool = false) -> void:
	## 日常命中的反馈：极轻的震屏 + 命中音。
	## 这里最容易犯的错是给太重——自动射击每秒钟能命中十几次，
	## 一旦每次都震，连击时画面会持续抖，弹幕反而看不清。
	## 所以强度压到 0.06，并把"手感"主要交给命中音的连击升调。
	var scene := get_tree().current_scene
	if scene != null and scene.has_method("emit_hit_feedback"):
		var audible := _is_player_bullet and not Pool.is_shield_contact(impact)
		if not steady_camera:
			scene.emit_hit_feedback(scene.SHAKE_HIT, 0.0, audible)
		else:
			scene.add_boss_laser_hit_bump()
			if audible:
				SFX.play_hit_confirm(scene.SHAKE_HIT)
	Pool.spawn_hit(global_position, impact)
	if _is_player_bullet and NetworkManager.is_online() and multiplayer.is_server():
		if scene and scene.has_method("register_projectile_impact"):
			scene.register_projectile_impact(global_position, impact)
