extends RefCounted
## 先走真实双端的合体、解体与倒地流程，停在同一帧后只切换 FlightWake 的混色。
const Bullet := preload("res://scenes/entities/bullet.tscn")
const Palette := preload("res://scripts/visuals/palette.gd")

func run(probe: Node) -> void:
	var main: Node = probe._main
	var local := NetworkManager.local_player_id()
	var other: int = probe._guest if probe.host else 1
	var wing: Node = main._players[other]
	var wake: Node2D = wing.get_node("FlightWake")
	var own: Node2D = main._player.get_node("FlightWake")
	probe._check("local_slot", local == main._player.peer_id and other != local, str(local))
	probe._check("local_only", own.self_modulate.a == 1.0 and wake.self_modulate.a == 0.5, "")
	if not await probe._encounter("compare"):
		return
	await _pair(probe, "crossfire", wing)
	await probe._join("shared", true)
	probe._check("one_wake", main._players[1].get_node("FlightWake").self_modulate.a == 1.0
		and main._players[probe._guest].get_node("FlightWake")._poses.is_empty(), "")
	await _pair(probe, "merged", wing)
	if probe.host:
		probe.link.finish()
	if not probe._require("split", await probe._wait_until(func(): return not probe.link.active and probe.link.epoch > 0, 3)):
		return
	await probe._wait_seconds(.24)
	probe._check("split_restores_local_only", own.self_modulate.a == 1.0 and wake.self_modulate.a == .5
		and wing.visible and main._player.visible, "")
	await _pair(probe, "split", wing)
	if probe.host:
		main._players[1].force_kill()
	if not probe._require("rescue", await probe._wait_until(func(): return GameState.rescue_peer_id == 1, 3)):
		return
	await probe._wait_seconds(.21)
	probe._check("faint_wake_stops_on_down", main._players[1].get_node("FlightWake")._poses.is_empty()
		and main._players[1].is_downed and GameState.rescue_position != Vector2.ZERO, "")
	await _pair(probe, "rescue", wing)
	await probe._barrier("complete")
	await probe._wait_seconds(.2)
	NetworkManager.disconnect_network()
	probe.get_tree().current_scene = null
	main.queue_free()
	# 正常离场先送完退出消息，计时器触发后才释放连接。
	await probe.get_tree().create_timer(NetworkManager.DEPARTURE_FLUSH_SECONDS + .05).timeout
	await preload("res://tests/audio_drain.gd").finish(probe.get_tree())

func _pair(probe: Node, label: String, wing: Node2D) -> void:
	var main: Node = probe._main
	var tree := probe.get_tree()
	var wake: Node2D = wing.get_node("FlightWake")
	var original := wake.self_modulate
	var body: Sprite2D = wing.get_node("Sprite2D")
	var glow: Sprite2D = wing.get_node("EngineGlow")
	tree.paused = true
	await probe._barrier(label + "_freeze")
	# 倒地后 Main._player 会改指仍在飞行的射击目标，只有槽位能代表本机。
	var home: Node = main._players[NetworkManager.local_player_id()]
	var before := [body.modulate, body.self_modulate, glow.modulate, main._players.size()]
	var saved := {}
	for pilot: Node2D in main._players.values():
		if pilot.visible and not pilot.is_downed:
			saved[pilot] = pilot.global_transform
			if label == "crossfire":
				# 让两股尾迹都落在弹幕里，避开右下方的合体邀请。
				pilot.global_position.y = 461
			_trace(pilot)
	# 实际炮口预警和弹体只为截图摆位，恢复后不加入伤害、同步或计分。
	var boss: Node2D = main._boss
	var previous: Dictionary = boss._pulse
	boss._pulse = {"stamp": previous.stamp, "phase": probe.LOCK, "from": boss.global_position,
		"to": Vector2(647, 713), "slot": 1}
	boss.queue_redraw()
	var shots := _crossfire(main)
	probe._check(label + "_fixture", shots.size() == 63 and boss._pulse.phase == probe.LOCK
		and (wing.is_downed or not wing.visible or wake._poses.size() >= 10), "")
	await probe._capture(label + "-half")
	var viewport := wing.get_viewport() as Viewport
	var half := viewport.get_texture().get_image() if not probe._evidence.is_empty() else null
	wake.self_modulate = Color.WHITE
	await probe._capture(label + "-full")
	if half:
		var full := viewport.get_texture().get_image()
		var differs := full.get_data() != half.get_data()
		var visible: bool = wing.visible and not wing.is_downed and not probe.link.active
		probe._check(label + "_pixels", differs == visible, str(differs))
		# 看两张原始图的尾迹区域以外是否逐像素相同，包含本机、预警和倒地圈。
		var transform: Transform2D = viewport.get_final_transform() * wing.get_global_transform_with_canvas()
		var region := Rect2i(transform * Rect2(-38, -18, 121, 154)).intersection(Rect2i(Vector2i.ZERO, half.get_size()))
		full.fill_rect(region, Color.BLACK)
		half.fill_rect(region, Color.BLACK)
		probe._check(label + "_no_other_changes", full.get_data() == half.get_data(), str(region))
	wake.self_modulate = original
	probe._check(label + "_isolation", before == [body.modulate, body.self_modulate, glow.modulate, main._players.size()]
		and home.get_node("FlightWake").self_modulate.a == 1.0, str(home.peer_id))
	for shot in shots:
		shot.queue_free()
	boss._pulse = previous
	boss.queue_redraw()
	for pilot: Node2D in saved:
		pilot.global_transform = saved[pilot]
		pilot.reset_physics_interpolation()
	await probe._barrier(label + "_resume")
	tree.paused = false

func _trace(pilot: Node2D) -> void:
	var end := pilot.global_position
	var wake: Node2D = pilot.get_node("FlightWake")
	pilot.rotation = 0
	pilot.global_position = end + Vector2(39, 87)
	wake.ignite()
	for i in range(1, 13):
		pilot.global_position = end + Vector2(39, 87) * (1.0 - i / 12.0)
		wake._physics_process(1.0 / 120.0)
	pilot.reset_physics_interpolation()

func _crossfire(main: Node) -> Array:
	var shots := []
	for row in 3:
		for i in 21:
			var shot := Bullet.instantiate()
			main.add_child(shot)
			var point := Vector2(192 + i * 44 + row * 6, 325 + row * 91 + 46 * sin(i * .8))
			shot.setup(point, PI / 2 + sin(i * .8) * .4, .3, false, 1, 430.0)
			shot.modulate = Palette.ENEMY_BULLET_SLOW
			shots.append(shot)
	return shots
