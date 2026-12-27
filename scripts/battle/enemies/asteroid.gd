extends Area2D
## 房主裁决命中，加入端只播放自转、裂纹和击碎效果。
const MIN_SIZE := 20
const MAX_SIZE := 50
const HEALTH_PER_PIXEL := 2
const PLAYER_COLLISION_DAMAGE := 5
const BREAK_SCORE := 50
const EXPLOSION := preload("res://scenes/effects/explosion.tscn")
const VEINS := [
	[Vector2(-6, -5), Vector2(-2, -4), Vector2(-3, -1), Vector2.ZERO],
	[Vector2.ZERO, Vector2(2, 1), Vector2(1, 4), Vector2(5, 5)],
	[Vector2.ZERO, Vector2(3, -3), Vector2(4, -2), Vector2(6, -4)],
]

var entity_id := 0
var _is_network_ghost := false
var _speed := 0.0
var _direction := Vector2.DOWN
var _rotation_speed := 0.0
var _size := 0
var _health := 0
var _flash: Tween

func get_entity_id() -> int:
	return entity_id

func setup_ghost(diameter: int, spin: float, hp: int) -> void:
	_is_network_ghost = true
	_size = clampi(diameter, MIN_SIZE, MAX_SIZE)
	_rotation_speed = spin
	_health = clampi(hp, 1, get_network_max_health())

func _ready() -> void:
	if not _is_network_ghost:
		_size = randi_range(MIN_SIZE, MAX_SIZE)
		_health = get_network_max_health()
		_speed = randf_range(30.0, 100.0)
		_rotation_speed = randf_range(-3.0, 3.0)
		_direction = Vector2.from_angle(randf_range(0.0, TAU))
		body_entered.connect(_on_body_entered)
	$CollisionShape2D.shape.radius = _size * 0.5
	add_to_group("asteroids")
	SpriteFactory.apply_asteroid_texture($Sprite2D, _size)
	area_entered.connect(_on_area_entered)

func _physics_process(delta: float) -> void:
	rotation += _rotation_speed * delta
	if _is_network_ghost:
		return
	global_position += _direction * _speed * delta
	var arena := Rect2(Vector2.ZERO, NetworkManager.battle_size(self)).grow(80)
	if not arena.has_point(global_position):
		_retire(false)

func get_network_health() -> int:
	return _health

func get_network_max_health() -> int:
	return _size * HEALTH_PER_PIXEL

func apply_network_health(hp: float, _maximum: float) -> void:
	# 小行星不能自愈，无序的旧血量包不能让裂纹消失。
	if hp >= _health or not _is_network_ghost:
		return
	_health = maxi(0, int(hp))
	_show_damage()

func _show_damage() -> void:
	if _flash and _flash.is_valid():
		_flash.kill()
	$Sprite2D.modulate = Color(1.9, 1.7, 1.2)
	_flash = create_tween()
	_flash.tween_property($Sprite2D, "modulate", Color.WHITE, .12)
	queue_redraw()

func _cracks() -> int:
	var maximum := get_network_max_health()
	if _health >= maximum:
		return 0
	if _health * 4 <= maximum:
		return 3
	return 2 if _health * 2 <= maximum else 1

func _draw() -> void:
	var stage := _cracks()
	var scale_px := _size / 22.0
	for i in stage:
		var line := PackedVector2Array()
		for p: Vector2 in VEINS[i]:
			line.append((p * scale_px).round())
		draw_polyline(line, Color("#141933"), 3.0)
		draw_polyline(line, Color("#8ae4ff") if stage >= 2 else Color("#5796b7"), 1.3)
	if stage == 3:
		draw_rect(Rect2(-3, -2, 6, 4), Color("#52b6da"))
		draw_rect(Rect2(-1, -2, 2, 4), Color("#deffff"))

func play_death_feedback() -> void:
	var explosion := EXPLOSION.instantiate()
	get_tree().current_scene.add_child(explosion)
	explosion.global_position = global_position
	SFX.play_explosion()

func _retire(shattered: bool) -> void:
	# 先标记离场，再交给计分与视效。同一物理帧可能有多枚弹或机体撞上。
	queue_free()
	if NetworkManager.is_online() and multiplayer.is_server():
		get_parent()._on_network_enemy_died(entity_id, shattered)
	if shattered:
		play_death_feedback()

func _on_body_entered(body: Node2D) -> void:
	if is_queued_for_deletion() or not GameState.game_running:
		return
	if body.is_in_group("player") and body.has_method("take_damage"):
		_retire(true)
		GameState.death_message = "撞上小行星 遭受重创"
		body.take_damage(PLAYER_COLLISION_DAMAGE)

func _on_area_entered(area: Area2D) -> void:
	if is_queued_for_deletion() or area.is_queued_for_deletion() or not GameState.game_running:
		return
	if not area.is_in_group("player_bullets"):
		return
	var damage := maxi(1, roundi(area._damage))
	var shooter: int = area.owner_peer_id
	Pool.release(area)
	Pool.spawn_hit(global_position, Pool.Impact.LEGACY)
	if _is_network_ghost:
		return
	_health = maxi(0, _health - damage)
	if _health == 0:
		_retire(true)
		GameState.add_score(BREAK_SCORE, shooter)
	else:
		_show_damage()
