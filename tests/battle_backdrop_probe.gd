extends Node
## 出生、抽卡与受击的轨迹可在同种子下逐行比较。
const MAIN = preload("res://scenes/main.tscn")
const BULLET = preload("res://scenes/entities/bullet.tscn")
const RUN_SEED := 1121
var _failed := 0
var _checks := 0
var _start := 0
var _game

func _ready() -> void:
	process_priority = 100
	call_deferred("_run")

func _process(_delta: float) -> void:
	# 轨迹按固定物理帧比较。受击仍扣血，墙钟驱动的定格在夹具中收口。
	if is_instance_valid(_game):
		_game._hitstop_left = 0.0
		Engine.time_scale = 1.0

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
		get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
		get_window().content_scale_size = Vector2i(1600, 720)
	var game = MAIN.instantiate()
	_game = game
	var backdrop = game.get_node("Backdrop")
	if OS.get_cmdline_user_args().has("seams"):
		game.remove_child(backdrop)
		game.free()
		add_child(backdrop)
		await _check_seams(backdrop)
		_finish()
		return

	seed(RUN_SEED)
	var next_random := randi()
	get_tree().root.add_child(game)
	get_tree().current_scene = game
	if OS.get_cmdline_user_args().has("passage"):
		# 零方向输入下照常开火、出怪，让背景提供全部前进感。
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
		game._player.set_process_unhandled_input(false)
		game._player._motion.mobile_mode = true
		game._wave_director._rng.seed = RUN_SEED
		var start_y: float = game._player.position.y
		await get_tree().create_timer(20.0).timeout
		_check("flight_without_input", GameState.game_running and is_equal_approx(game._player.position.y, start_y))
		_finish()
		return
	# GameState 的开局和其他场景初始化和测试隔离，只包住背景的 _ready、换图和滚动。
	var extra = MAIN.instantiate()
	var spare = extra.get_node("Backdrop")
	extra.remove_child(spare)
	extra.free()
	seed(RUN_SEED)
	add_child(spare)
	_check_flight(spare)
	spare.set_boss_mode(true)
	spare.scroll(1000.0)
	spare.set_boss_mode(false)
	_check("background_does_not_draw_game_randomness", randi() == next_random)
	spare.free()

	var view := get_viewport().get_visible_rect()
	var panorama: TextureRect = backdrop.get_node("Panorama")
	var cruise := panorama.texture
	backdrop.set_boss_mode(true)
	var rift := panorama.texture
	backdrop.scroll(backdrop.FADE_SECONDS * 0.25)
	var old: TextureRect = backdrop._previous
	_check("cruise_fades_above_rift", old.visible and old.texture == cruise and is_equal_approx(old.modulate.a, 0.75))
	backdrop.set_boss_mode(true)
	_check("repeat_snapshot_keeps_fade", is_equal_approx(old.modulate.a, 0.75))
	_check("both_stage_textures_cover_canvas", cruise != rift and panorama.get_global_rect().encloses(view))
	_check("rift_center_is_dark", rift.get_image().get_pixel(400, 225 + int(backdrop.RIFT_START)).get_luminance() < 0.08)
	backdrop.set_boss_mode(false)
	_check("reversed_fade_is_continuous", old.texture == rift and is_equal_approx(old.modulate.a, 0.25))
	backdrop.scroll(59.0)
	_check("settled_panorama_has_one_visible_layer", not old.visible and panorama.texture == cruise)
	var far: Sprite2D = backdrop._far_stars
	var near: Sprite2D = backdrop._near_stars
	_check("two_parallax_layers_wrap_without_gaps", backdrop.get_child_count() == 4
		and far.position != near.position and _covers(far, view) and _covers(near, view))

	if OS.get_cmdline_user_args().has("hidden"):
		backdrop.hide()
	seed(RUN_SEED)
	game._wave_director._rng.seed = RUN_SEED
	UpgradeDraft._rng.seed = RUN_SEED
	_start = Engine.get_physics_frames()
	game._player._combat._shoot_timer = 120.0
	get_tree().node_added.connect(_on_birth)
	UpgradeDraft.draft_opened.connect(func(_peer, cards): print("[TRACE] draft ", cards))
	UpgradeDraft.card_chosen.connect(func(_peer, card, _index): print("[TRACE] choice ", card))
	UpgradeDraft.open_draft(1)
	UpgradeDraft.choose_card(1, 1)
	await get_tree().physics_frame
	var start_hp := GameState.get_current_health()
	var bullet = Pool.acquire("bullet", BULLET)
	game.add_child(bullet)
	bullet.setup(game._player.global_position - Vector2(0, 30), PI / 2.0, 1, false, 1, 480.0)
	while Engine.get_physics_frames() - _start < 540:
		await get_tree().physics_frame
	var hp := GameState.get_current_health()
	print("[TRACE] result hp=%d/%d kills=%d cards=%s" % [hp, start_hp, GameState.total_kills, GameState.get_card_stacks(1)])
	_check("play_path_had_collision", hp < start_hp)
	_finish()

func _finish() -> void:
	print("[BACKDROP] SUMMARY pass=%d failed=%d" % [_checks - _failed, _failed])
	# 轨迹回放结束时仍在交火。先停下战场再交还音频，录影模式保留原片长。
	if get_tree().node_added.is_connected(_on_birth):
		get_tree().node_added.disconnect(_on_birth)
		preload("res://tests/audio_drain.gd").quit_after_scene(get_tree(), int(_failed > 0))
	else:
		get_tree().quit(int(_failed > 0))

func _check_flight(sky) -> void:
	sky.scroll(1.0, 2.0)
	var station = sky._station
	var left: MeshInstance2D = station.get_child(1)
	var right: MeshInstance2D = station.get_child(3)
	var port: Vector3 = left.material.get_shader_parameter(&"flight")
	var starboard: Vector3 = right.material.get_shader_parameter(&"flight")
	_check("station_staggered_on_shared_mesh", left.mesh == right.mesh
		and is_equal_approx(absf(port.y - starboard.y), station.SPACING * 0.5))
	_check("station_lateral_motion_stays_in_bounds", port.z > 0.9 and port.z <= 1.0
		and port.z == starboard.z and is_equal_approx(port.x, get_viewport().get_visible_rect().size.x * 0.5))
	var material: ShaderMaterial = sky._panorama.material
	var offsets: Vector2 = material.get_shader_parameter(&"scroll_px")
	_check("visible_motion_at_four_depths", offsets.x > 0 and offsets.x < offsets.y
		and offsets.y < sky._far_stars.position.y and sky._far_stars.position.y < sky._near_stars.position.y)
	sky.set_boss_mode(true)
	sky.scroll(sky.FADE_SECONDS)
	_check("station_dims_for_laser", station.modulate.a < 0.25)
	var parked: float = sky._cruise_y
	var start: Vector2 = material.get_shader_parameter(&"scroll_px")
	sky.scroll(1.0)
	var next: Vector2 = material.get_shader_parameter(&"scroll_px")
	_check("rift_moves_and_cruise_waits", next.x > start.x and next.y > start.y and sky._cruise_y == parked)
	sky.set_boss_mode(false)
	var resumed: Vector2 = material.get_shader_parameter(&"scroll_px")
	# 着色器使用单精度，按实际提交给渲染器的坐标检查。
	_check("cruise_resumes_on_same_pixel", resumed == Vector2(sky._cloud_y, parked))
	sky.scroll(86400.0, -2.0)
	var after: Vector3 = left.material.get_shader_parameter(&"flight")
	_check("station_restores_and_wraps", is_equal_approx(station.modulate.a, 1.0)
		and after.y >= 0 and after.y < station.SPACING and is_equal_approx(after.z, -1.0))
	_check("bounded_after_a_day", sky._cruise_y >= 0 and sky._cruise_y < sky.cruise_texture.get_height()
		and sky._rift_y >= 0 and sky._rift_y < sky.rift_texture.get_height()
		and sky._cloud_y >= 0 and sky._cloud_y < sky.drift_texture.get_height())

func _check_seams(sky) -> void:
	if DisplayServer.get_name() == "headless":
		_check("seams_require_renderer", false)
		return
	# 隐藏快速星点，单独检查天体与星云的真实渲染结果。每次只走一帧跨过循环点。
	sky._near_stars.hide()
	sky._far_stars.hide()
	for mode in ["cruise", "drift", "station_left", "station_right", "rift"]:
		var remaining: float = (sky.cruise_texture.get_height() - sky._cruise_y) / sky.CRUISE_SPEED
		if mode == "drift":
			remaining = (sky.drift_texture.get_height() - sky._cloud_y) / sky.CLOUD_SPEED
		elif mode.begins_with("station_"):
			# 取已经传给显卡的航程，精确跨过当前侧哨站前后两份几何交接的帧。
			var side: MeshInstance2D = sky._station.get_child(1 if mode == "station_left" else 3)
			var flight: Vector3 = side.material.get_shader_parameter(&"flight")
			remaining = (sky._station.SPACING - flight.y) / sky._station.SPEED
		elif mode == "rift":
			sky.set_boss_mode(true)
			remaining = (sky.rift_texture.get_height() - sky._rift_y) / sky.RIFT_SPEED
		sky.scroll(remaining - 1.0 / 120)
		await RenderingServer.frame_post_draw
		var before := get_viewport().get_texture().get_image()
		sky.scroll(1.0 / 60)
		await RenderingServer.frame_post_draw
		var after := get_viewport().get_texture().get_image()
		sky.scroll(1.0)
		await RenderingServer.frame_post_draw
		var later := get_viewport().get_texture().get_image()
		var step := _mean_change(before, after)
		var flight := _mean_change(after, later)
		print("[BACKDROP] ", mode, " wrap=", step, " second=", flight)
		_check(mode + "_continuous_motion", step < 0.006 and flight > 0.003 and flight > step * 2)

func _mean_change(a: Image, b: Image) -> float:
	var total := 0.0
	var samples := 0
	for y in range(0, a.get_height(), 6):
		for x in range(0, a.get_width(), 6):
			total += absf(a.get_pixel(x, y).get_luminance() - b.get_pixel(x, y).get_luminance())
			samples += 1
	return total / samples

func _covers(tile: Sprite2D, view: Rect2) -> bool:
	return Rect2(tile.position + tile.offset, tile.region_rect.size).encloses(view)

func _on_birth(node: Node) -> void:
	if node.scene_file_path in ["res://scenes/entities/enemy.tscn", "res://scenes/entities/asteroid.tscn"]:
		print("[TRACE] birth %d %s %s" % [Engine.get_physics_frames() - _start, node.scene_file_path, node.position])

func _check(name: String, ok: bool) -> void:
	print("[BACKDROP] %s pass=%s" % [name, ok])
	_checks += 1
	_failed += int(not ok)
