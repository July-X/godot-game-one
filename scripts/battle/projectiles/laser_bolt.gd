extends Area2D

const Palette = preload("res://scripts/visuals/palette.gd")
const LANCE_Z := -1
const TRAIL_SAMPLES := 11

var _direction: Vector2 = Vector2.ZERO
var _speed: float = 1200.0
var _damage: float = 5.0
var _lifetime: float = 0.6
var _chain_max: int = 4
var LightningLine = preload("res://scripts/visuals/lightning_line.gd")
var _line_points: PackedVector2Array = PackedVector2Array()
var _has_bounced: bool = false
var _target: Node2D = null
var _is_network_ghost: bool = false
var owner_peer_id: int = -1
## 寻敌角度（两条射线宽度 × 2，即 0.15×2×2 = 0.6 弧度）
const HOMING_ANGLE: float = 0.6
const HOMING_SPEED: float = 4.0

func _ready() -> void:
	## 与 bullet.gd 同理：高速抛射物关物理插值，避免渲染位置与命中判定错开半帧
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_to_group("player_bullets")
	connect("body_entered", _on_body_entered)

func setup(pos: Vector2, angle: float, damage: float, owner_id: int = -1) -> void:
	global_position = pos
	_direction = Vector2.from_angle(angle)
	rotation = angle
	_damage = damage
	_target = null
	set_bounced(false)
	z_index = LANCE_Z
	_line_points.clear()
	_line_points.append(pos)
	queue_redraw()
	owner_peer_id = owner_id

func set_bounced(value: bool) -> void:
	if value == _has_bounced:
		return
	_has_bounced = value
	z_index = Palette.FRIENDLY_RICOCHET_Z if value else LANCE_Z
	_line_points.clear()
	queue_redraw()


func set_network_ghost(v: bool) -> void:
	_is_network_ghost = v

func _physics_process(delta: float) -> void:
	## 自动寻敌：在锥形范围内找最近敌人
	_find_target_in_cone()

	if _target != null and is_instance_valid(_target):
		var to_target: Vector2 = global_position.direction_to(_target.global_position)
		var angle_diff: float = abs(_direction.angle_to(to_target))
		if angle_diff < HOMING_ANGLE:
			_direction = _direction.lerp(to_target, HOMING_SPEED * delta).normalized()
			rotation = _direction.angle()
			_speed = 900.0  # 寻敌时减速

	global_position += _direction * _speed * delta
	_lifetime -= delta
	if not _has_bounced:
		if _line_points.size() >= TRAIL_SAMPLES:
			_line_points.remove_at(0)
		_line_points.append(global_position)
		queue_redraw()

	if _lifetime <= 0:
		queue_free()

	var screen := NetworkManager.battle_size(self)
	if not _has_bounced:
		var bounced: bool = false
		if global_position.x < 20:
			_direction.x = abs(_direction.x); bounced = true
		elif global_position.x > screen.x - 20:
			_direction.x = -abs(_direction.x); bounced = true
		if global_position.y < 20:
			_direction.y = abs(_direction.y); bounced = true
		elif global_position.y > screen.y - 20:
			_direction.y = -abs(_direction.y); bounced = true
		if bounced:
			set_bounced(true)
			_direction = _direction.normalized()
			rotation = _direction.angle()
			_speed = 1200.0
	# 反弹后或超出更远距离再回收
	var margin: float = 120.0 if _has_bounced else 80.0
	if global_position.x < -margin or global_position.x > screen.x + margin \
		or global_position.y < -margin or global_position.y > screen.y + margin:
		queue_free()

func _find_target_in_cone() -> void:
	if _target != null and is_instance_valid(_target):
		return
	var best_priority: Node2D = null
	var best_priority_dist: float = INF
	var best: Node2D = null
	var best_dist: float = INF
	var enemies := get_tree().get_nodes_in_group("enemies")
	for e in enemies:
		if not (e is Node2D) or not is_instance_valid(e):
			continue
		var node := e as Node2D
		var to_e: Vector2 = global_position.direction_to(node.global_position)
		var diff: float = abs(_direction.angle_to(to_e))
		if diff >= HOMING_ANGLE and not _is_priority_enemy(node):
			continue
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

func _draw() -> void:
	if _has_bounced:
		# _draw 坐标已经随弹体转向，尾迹从局部 -X 伸出。
		draw_line(Vector2(-11.0, 0.0), Vector2.ZERO, Palette.FRIENDLY_RICOCHET, 2.0, true)
		return
	# 弹头始终在局部 +X。光痕按真实位置衰减，不提前照亮还没经过的路段。
	if _line_points.size() >= 2:
		_draw_wake(global_transform.affine_inverse() * _line_points)
	var wings := PackedVector2Array([Vector2(8, 0), Vector2(-5, -6), Vector2(-22, -8),
		Vector2(-16, 0), Vector2(-22, 8), Vector2(-5, 6)])
	draw_colored_polygon(wings, Color("#734dffbf"))
	for side in [-1, 1]:
		var edge := PackedVector2Array([Vector2(-26, 8 * side), Vector2(-6, 4 * side), Vector2(7, 0)])
		draw_polyline(edge, Color("#5fe9ff"), 2.0)
		draw_line(Vector2(-13, 6 * side), Vector2(-18, 9 * side), Color("#82cfff"), 1.0)
	draw_colored_polygon(PackedVector2Array([Vector2(8, 0), Vector2(-7, -3),
		Vector2(-27, 0), Vector2(-7, 3)]), Color("#f5ffff"))


func _draw_wake(points: PackedVector2Array) -> void:
	var halo := PackedColorArray()
	var plasma := PackedColorArray()
	var core := PackedColorArray()
	for i in points.size():
		var t := float(i) / (points.size() - 1)
		halo.append(Color(0.45, 0.26, 1.0, 0.2 * t))
		plasma.append(Color("#7d41ff00").lerp(Color("#524cfff5"), t))
		core.append(Color("#be79ff00").lerp(Color("#d7fdff"), t))
		if i > 0 and i % 2 == 0:
			var tangent := (points[i] - points[i - 1]).normalized()
			var normal := tangent.orthogonal() * (12.0 - 5.0 * t)
			var offset := points[i] + normal * (-1 if i % 4 else 1)
			draw_line(offset, offset - tangent * 10.0, core[i], 1.5)
	draw_polyline_colors(points, halo, 12.0)
	draw_polyline_colors(points, plasma, 6.0)
	draw_polyline_colors(points, core, 2.4)

func _on_body_entered(body: Node2D) -> void:
	if not GameState.game_running:
		return
	if NetworkManager.is_online() and _is_network_ghost:
		return
	if body.is_in_group("enemies") and body.has_method("take_damage"):
		var impact := Pool.contact_for(body)
		_apply_or_report_enemy_damage(body, _damage)
		Pool.spawn_hit(global_position, impact)
		_chain_lightning(body, _is_server_authority())
		queue_free()

func _chain_lightning(hit_body: Node2D, can_apply_local_damage: bool) -> void:
	var chained: Array = [hit_body]
	var from: Node2D = hit_body
	var remaining: int = _chain_max - 1
	for i in range(remaining):
		var next := _find_nearest_enemy(from, chained)
		if next == null:
			break
		var chain_dmg: float = _damage * 0.5 * pow(0.7, i)
		if can_apply_local_damage:
			next.take_damage(chain_dmg, owner_peer_id)
		else:
			_report_enemy_hit(next, chain_dmg)
		_draw_lightning_bolt(from.global_position, next.global_position)
		chained.append(next)
		from = next

func _find_nearest_enemy(origin: Node2D, exclude: Array) -> Node2D:
	var best: Node2D = null
	var best_dist: float = 240.0
	var enemies := get_tree().get_nodes_in_group("enemies")
	for e in enemies:
		if e in exclude or not is_instance_valid(e):
			continue
		var d: float = origin.global_position.distance_squared_to(e.global_position)
		if d < best_dist * best_dist:
			best_dist = sqrt(d)
			best = e
	return best

func _draw_lightning_bolt(from: Vector2, to: Vector2) -> void:
	var line := LightningLine.new()
	get_tree().current_scene.add_child(line)
	line.setup(from, to)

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
