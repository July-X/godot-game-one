extends Area2D

enum MissileState { SEARCH, HOMING, DYING }
const TRAIL_SAMPLES := 15

var _speed: float = 400.0
var _damage: float = 3.0
var _lifetime: float = 5.0
var _target: Node2D = null
var _trail_points: PackedVector2Array = PackedVector2Array()
var owner_peer_id: int = -1

## 寻敌阶段最大飞行距离
var _search_distance: float = 300.0
var _search_traveled: float = 0.0
var _state: int = MissileState.SEARCH
var _dying_timer: float = 0.15

func _ready() -> void:
	## 与 bullet.gd 同理：导弹速度高且会突然转向，关插值避免半帧错位
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_to_group("player_bullets")
	connect("body_entered", _on_body_entered)
	connect("area_entered", _on_area_entered)

func setup(pos: Vector2, angle: float, damage: float, owner_id: int = -1) -> void:
	global_position = pos
	rotation = angle + PI * 0.5
	_damage = damage
	owner_peer_id = owner_id
	_state = MissileState.SEARCH
	_search_traveled = 0.0
	_trail_points.clear()

func _physics_process(delta: float) -> void:
	_lifetime -= delta
	if _trail_points.size() >= TRAIL_SAMPLES:
		_trail_points.remove_at(0)
	_trail_points.append(global_position)

	match _state:
		MissileState.SEARCH:
			_search_traveled += _speed * delta
			_find_target()
			if is_instance_valid(_target):
				_state = MissileState.HOMING
			elif _search_traveled >= _search_distance or _lifetime <= 0:
				_state = MissileState.DYING
				_dying_timer = 0.15
			else:
				var forward: Vector2 = Vector2.RIGHT.rotated(rotation - PI * 0.5)
				global_position += forward * _speed * delta

		MissileState.HOMING:
			if is_instance_valid(_target):
				var dir: Vector2 = global_position.direction_to(_target.global_position)
				rotation = lerp_angle(rotation, dir.angle() + PI * 0.5, 3.0 * delta)
				global_position += dir * _speed * delta
			else:
				_state = MissileState.DYING
				_dying_timer = 0.15

		MissileState.DYING:
			_dying_timer -= delta
			scale = scale.lerp(Vector2.ZERO, 6.0 * delta)
			modulate.a = max(modulate.a - delta * 4.0, 0.0)
			if _dying_timer <= 0.0:
				queue_free()
				return
			var dying_dir: Vector2 = Vector2.RIGHT.rotated(rotation - PI * 0.5)
			global_position += dying_dir * _speed * delta * 0.5

	if _state != MissileState.DYING:
		var screen := NetworkManager.battle_size(self)
		if global_position.x < -30 or global_position.x > screen.x + 30 or global_position.y < -30 or global_position.y > screen.y + 30:
			queue_free()
			return

	queue_redraw()

func _draw() -> void:
	# 只连经过的轨迹。转向时船头会稍微滞后，不能把尾流当作随船转动的直线。
	var count := _trail_points.size()
	if count < 2:
		return
	var pts := global_transform.affine_inverse() * _trail_points
	pts.append(Vector2.ZERO)
	var halo := PackedColorArray()
	var colors := PackedColorArray()
	for i in pts.size():
		var t := float(i) / count
		halo.append(Color(0.28, 1.0, 0.94, 0.20 * t))
		colors.append(Color("#4479ff00").lerp(Color("#6fffd6ee"), t))
		if i % 3 == 1 and i < count - 1:
			var offset := (pts[i + 1] - pts[i]).orthogonal().normalized()
			var chip := pts[i] + offset * (8.0 - 5.0 * t) * (-1 if i % 2 else 1)
			draw_rect(Rect2(chip, Vector2(2, 2)), colors[i])
	draw_polyline_colors(pts, halo, 6.0)
	draw_polyline_colors(pts, colors, 2.0)
	var length := 17.0 + 3.0 * sin(_lifetime * 59.0)
	draw_colored_polygon(PackedVector2Array([Vector2(-2, 6), Vector2(2, 6),
		Vector2(0, length)]), Color("#c3fff6"))


func _find_target() -> void:
	if is_instance_valid(_target):
		return
	var enemies := get_tree().get_nodes_in_group("enemies")
	var best_priority: Node2D = null
	var best_priority_dist: float = INF
	var best: Node2D = null
	var best_dist: float = INF
	for e in enemies:
		if not (e is Node2D) or not is_instance_valid(e):
			continue
		var node := e as Node2D
		var d: float = global_position.distance_squared_to(node.global_position)
		if _is_priority_enemy(node):
			if d < best_priority_dist:
				best_priority_dist = d
				best_priority = node
		elif d < best_dist:
			best_dist = d
			best = node
	_target = best_priority if best_priority != null else best

func _is_priority_enemy(node: Node) -> bool:
	return node.is_in_group("boss") or node.has_method("get_network_shield")

func _on_body_entered(body: Node2D) -> void:
	if not GameState.game_running or _state == MissileState.DYING:
		return
	if body.is_in_group("enemies") and body.has_method("take_damage"):
		var impact := Pool.contact_for(body)
		_apply_or_report_enemy_damage(body, _damage)
		Pool.spawn_hit(global_position, impact)
		queue_free()

func _on_area_entered(area: Area2D) -> void:
	if not GameState.game_running or _state == MissileState.DYING:
		return
	if area.is_in_group("enemy_hitbox") and area.get_parent().has_method("take_damage"):
		var impact := Pool.contact_for(area.get_parent())
		_apply_or_report_enemy_damage(area.get_parent(), _damage)
		Pool.spawn_hit(global_position, impact)
		queue_free()

func _is_server_authority() -> bool:
	return (not NetworkManager.is_online()) or multiplayer.is_server()

func _normalized_damage(damage: float) -> int:
	return maxi(1, int(round(damage)))

func _report_enemy_hit(enemy: Node2D, damage: float) -> void:
	if not enemy.has_method("get_entity_id"):
		return
	var attacker_peer := owner_peer_id
	if attacker_peer <= 0 and multiplayer.has_multiplayer_peer():
		attacker_peer = NetworkManager.local_player_id()
	GameState._rpc_report_enemy_hit.rpc_id(1, enemy.get_entity_id(), _normalized_damage(damage), attacker_peer)

func _apply_or_report_enemy_damage(enemy: Node2D, damage: float) -> void:
	if _is_server_authority():
		enemy.take_damage(damage, owner_peer_id)
	else:
		_report_enemy_hit(enemy, damage)
