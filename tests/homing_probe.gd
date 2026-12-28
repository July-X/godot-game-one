extends Node2D
## 同一个物理帧内改变阵型。参考算法逐弹查询场景树，保持距离、顺序和浮点运算一致。
const SHOT := preload("res://scenes/entities/bullet.tscn")
const STEP := 1.0 / 60.0
var _shot
var _passed := 0
var _failed := 0

func _ready() -> void:
	_run.call_deferred()

func _target(at: Vector2) -> Node2D:
	var enemy := Node2D.new()
	add_child(enemy)
	enemy.position = at
	enemy.add_to_group(&"enemies")
	return enemy

func _expected() -> Vector2:
	var origin: Vector2 = _shot.global_position
	var best_d := 420.0
	var best: Node2D
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Node2D
		if not enemy:
			continue
		var distance := origin.distance_to(enemy.global_position)
		if distance < best_d and not _shot._pierced.has(enemy):
			best = enemy
			best_d = distance
	var direction: Vector2 = _shot._direction
	if best:
		direction = direction.lerp(origin.direction_to(best.global_position), _shot._homing_strength * STEP).normalized()
	return direction

func _check(label: String) -> void:
	var expected := _expected()
	_shot._steer_to_nearest_enemy(STEP)
	if _shot._direction == expected:
		_passed += 1
	else:
		if _failed < 5:
			print("[HOMING] ", label, " pass=false got=", _shot._direction, " expected=", expected)
		_failed += 1

func _run() -> void:
	_shot = SHOT.instantiate()
	add_child(_shot)
	_shot.setup(Vector2.ZERO, -PI / 2.0, 1, true)
	_shot.set_physics_process(false)
	_shot._homing_strength = 1.8
	_check("empty")
	var left := _target(Vector2(-420, 0))
	_check("exact_range")
	left.position.x += 0.01
	_check("within_range")
	_shot._pierced.append(left)
	_check("only_target_pierced")
	_shot._pierced.clear()
	left.position.x = -420.01
	_check("outside_range")
	left.position.x = -419.99
	var right := _target(-left.position)
	_check("tie")
	move_child(right, left.get_index())
	_check("order_changed")
	left.position = Vector2(-10, 5)
	_check("moved_since_previous_shot")
	_shot._pierced.append(left)
	_check("pierced")
	_shot._pierced.clear()
	left.queue_free()
	_check("still_in_tree")
	await get_tree().physics_frame
	await get_tree().process_frame
	_check("left_tree")
	right.free()
	var replacement := _target(Vector2(-50, -100))
	_check("same_count_new_node")
	var reserve := _target(Vector2(20, 50))
	reserve.remove_from_group(&"enemies")
	_check("reserve")
	replacement.remove_from_group(&"enemies")
	reserve.add_to_group(&"enemies")
	_check("same_count_substitution")
	replacement.add_to_group(&"enemies")
	var marker := Node.new()
	add_child(marker)
	marker.add_to_group(&"enemies")
	_check("ignore_non_spatial")
	reserve.remove_from_group(&"enemies")
	replacement.remove_from_group(&"enemies")
	_check("only_non_spatial")
	reserve.add_to_group(&"enemies")
	replacement.add_to_group(&"enemies")
	_check("formation_restored_in_same_step")
	var rng := RandomNumberGenerator.new()
	rng.seed = 122801
	var fleet: Array[Node2D] = [replacement, reserve]
	for i in 18:
		fleet.append(_target(Vector2(rng.randf_range(-600, 600), rng.randf_range(-400, 220))))
	for i in 400:
		_shot.position = Vector2(rng.randf_range(-500, 500), rng.randf_range(-350, 350))
		fleet[i % fleet.size()].position += Vector2(5.0, 8.0)
		_shot._pierced.assign(fleet.slice(0, i % 4))
		if i % 40 == 0:
			move_child(fleet[i % 19], 1)
			await get_tree().physics_frame
		_check("flight_%d" % i)
	print("[HOMING] SUMMARY pass=", _passed, " failed=", _failed)
	preload("res://tests/audio_drain.gd").quit_after_scene(get_tree(), int(_failed > 0))
