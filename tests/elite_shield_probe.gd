extends Node2D
## 验证转动和呼吸只更新角度与颜色，圆弧无需重画。取图模式也能在旧版运行。
const Shield := preload("res://scripts/visuals/shield_circle.gd")
const GOLD := Color(0.88, 0.62, 0.1, 0.45)
const HIT := Color(1.0, 0.9, 0.5, 0.9)

var _failed := 0
var _passed := 0
var _draws := [0, 0, 0]

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_check("isolated", FlightPaint._file.is_empty() and Leaderboard._file.is_empty())
	if args.size() == 2 and args[0] == "capture":
		_check("output", DisplayServer.get_name() != "headless" and DirAccess.dir_exists_absolute(args[1]))
		if not _failed:
			await _capture(args[1])
	else:
		await _reuse()
	print("[SHIELD] SUMMARY pass=%d failed=%d" % [_passed, _failed])
	get_tree().quit(int(_failed != 0))

func _reuse() -> void:
	var ring := Shield.new()
	ring.setup(80.0, GOLD)
	add_child(ring)
	ring.set_process(false)
	_check("two_layers", ring.has_node("Plates/Glints"))
	if _failed:
		return
	var plates := ring.get_node("Plates") as Node2D
	var glints := ring.get_node("Plates/Glints") as Node2D
	ring.draw.connect(func(): _draws[0] += 1)
	plates.draw.connect(func(): _draws[1] += 1)
	glints.draw.connect(func(): _draws[2] += 1)
	await get_tree().process_frame
	await get_tree().process_frame
	_check("first_draw", _draws == [1, 1, 1])
	for tick in 60:
		ring._process(1.0 / 60.0)
		ring.set_color(Color(GOLD, 0.25 + 0.25 * absf(sin(tick * 0.05))))
		await get_tree().process_frame
	_check("rotation", is_equal_approx(plates.rotation, 0.28) and is_zero_approx(ring.rotation))
	_check("shared_axis", glints.global_transform.is_equal_approx(plates.global_transform))
	ring.setup(80.0, HIT)
	await get_tree().process_frame
	_check("flash", ring.self_modulate == HIT and plates.self_modulate == HIT)
	_check("rim", glints.self_modulate.is_equal_approx(Color(HIT.lerp(Color("#fff3c1"), 0.44), HIT.a)))
	_check("kept_geometry", _draws == [1, 1, 1])
	ring.setup(62.0, GOLD, 15.0)
	await get_tree().process_frame
	_check("new_radius", _draws == [2, 2, 2])
	ring.set_color(Color.TRANSPARENT)
	_check("fully_clear", ring.self_modulate.a == 0 and plates.self_modulate.a == 0 and glints.self_modulate.a == 0)
	ring.hide()
	ring._process(0.5)
	_check("hidden", not glints.is_visible_in_tree() and is_equal_approx(plates.rotation, 0.28))
	ring.set_color(GOLD)
	ring.show()
	ring._process(0.5)
	_check("return", glints.is_visible_in_tree() and is_equal_approx(plates.rotation, 0.42))
	ring.queue_free()
	await get_tree().process_frame
	_check("released", not is_instance_valid(plates) and not is_instance_valid(glints))

func _capture(folder: String) -> void:
	RenderingServer.set_default_clear_color(Color("#0a1020"))
	var rings: Array[Node2D] = []
	for i in 12:
		var ship := Sprite2D.new()
		ship.texture = SpriteFactory.create_elite_sprite()
		ship.position = Vector2(160 + i % 4 * 320, 120 + floori(i / 4.0) * 240)
		ship.scale = Vector2.ONE * [1.0, 0.75, 1.16][floori(i / 4.0)]
		add_child(ship)
		var ring := Shield.new()
		ship.add_child(ring)
		ring.z_index = -1
		ring.set_process(false)
		rings.append(ring)
	for step in 32:
		for i in rings.size():
			var ring = rings[i]
			var ship := ring.get_parent() as Sprite2D
			ship.rotation = (step * 0.07 + i * 0.39)
			ship.reset_physics_interpolation()
			ring.visible = step != 18
			ring.setup(62.0 if step == 29 else 80.0, [GOLD, Color(0.98, 0.77, 0.1, 0.25), HIT, Color.TRANSPARENT][i % 4])
			ring._process(0.0 if step == 0 else 0.17)
		await RenderingServer.frame_post_draw
		var picture := get_viewport().get_texture().get_image()
		_check("frame_%d" % step, picture.save_png(folder.path_join("shield-%02d.png" % step)) == OK)
		await get_tree().process_frame

func _check(name: String, passed: bool) -> void:
	if passed:
		_passed += 1
	else:
		_failed += 1
		print("[SHIELD] FAIL ", name, " draws=", _draws)
