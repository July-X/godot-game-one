extends Node
## 穿过正式物理碰撞，检查同帧多弹和撞击的互斥结算。
const MAIN := preload("res://scenes/main.tscn")
const ROCK := preload("res://scenes/entities/asteroid.tscn")
const SHOT := preload("res://scenes/entities/bullet.tscn")
const TARGET := Vector2(386, 293)
var _battle: Node2D
var _passed := 0
var _failed := 0

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	seed(1707)
	_battle = MAIN.instantiate()
	_battle.capture_mouse_on_entry = false
	get_tree().root.add_child(_battle)
	get_tree().current_scene = _battle
	_battle._wave_director._cooldown = 1000
	_battle._asteroid_timer = 1000
	_battle._player._combat._shoot_timer = 1000
	var a: Area2D = _battle._spawn_asteroid()
	a.position = TARGET
	a.set_physics_process(false)
	var b := _ghost(50, 100, 560)
	var c := _ghost(20, 40, 720)
	var d := _ghost(50, 44, 880)
	_check("independent_shapes", a.get_node("CollisionShape2D").shape != c.get_node("CollisionShape2D").shape
		and b.get_node("CollisionShape2D").shape.radius == 25 and c.get_node("CollisionShape2D").shape.radius == 10
		and a.get_node("CollisionShape2D").shape.radius == a._size * .5)
	_check("durability_follows_diameter", c.get_network_max_health() == 40 and b.get_network_max_health() == 100
		and a.get_network_health() == 2 * a._size)
	_check("matching_surface", b.get_node("Sprite2D").texture == d.get_node("Sprite2D").texture)
	seed(156)
	var roll := randi()
	seed(156)
	var texture := SpriteFactory._asteroid_rock(46)
	_check("no_shared_rng", texture != null and randi() == roll)
	_check("recovered_damage", d._cracks() == 2 and d._flash == null)
	d.apply_network_health(92, 100)
	_check("late_hp_cannot_heal", d.get_network_health() == 44)
	_fire(b.position, 150)
	_fire(TARGET, 2)
	await _frames(14)
	_check("first_hit", a._cracks() == 1)
	_check("ghost_never_awards", b.get_network_health() == 100 and GameState.score == 0)
	_fire(TARGET, a._size)
	await _frames(14)
	_check("fork", a._cracks() == 2)
	_fire(TARGET, ceili(a._size * .5))
	await _frames(14)
	_check("core", a._cracks() == 3 and a.get_network_health() > 0)
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_check("capture", get_viewport().get_texture().get_image().save_png(args[0]) == OK)
	for i in 5:
		_fire(TARGET, 150)
	await _frames(16)
	_check("same_tick_score_once", not is_instance_valid(a) and GameState.score == 50 and GameState.total_kills == 0)
	var crash: Area2D = _battle._spawn_asteroid()
	crash.global_position = _battle._player.global_position
	crash.set_physics_process(false)
	var before := GameState.get_current_health(1)
	await _frames(8)
	_check("collision_only_damages", not is_instance_valid(crash) and GameState.get_current_health(1) < before
		and GameState.score == 50)
	print("[ROCK] SUMMARY pass=%d failed=%d" % [_passed, _failed])
	await preload("res://tests/audio_drain.gd").finish(get_tree())
	get_tree().quit(int(_failed > 0))

func _ghost(diameter: int, hp: int, x: float) -> Area2D:
	var rock := ROCK.instantiate()
	rock.setup_ghost(diameter, .4, hp)
	rock.position = Vector2(x, TARGET.y)
	_battle.add_child(rock)
	return rock

func _fire(at: Vector2, damage: int) -> void:
	var shot := Pool.acquire("bullet", SHOT)
	_battle.add_child(shot)
	shot.setup(at + Vector2.DOWN * 90, -PI / 2, damage, true, 1, 660, 1)

func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame

func _check(label: String, passed: bool) -> void:
	print("[ROCK] ", label, " pass=", passed)
	_passed += int(passed)
	_failed += int(not passed)
