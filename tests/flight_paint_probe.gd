extends Node
## Exercise the actual boss signal and title controls against a throwaway local profile.
const MAIN := preload("res://scenes/main.tscn")
const TITLE := preload("res://scenes/ui/title_screen.tscn")
const Profile := preload("res://scripts/persistence/flight_paint.gd")
var _passed := 0
var _failed := 0

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var path := OS.get_cache_dir().path_join("flight-%d-%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()])
	await _frames(2)
	FlightPaint.open_profile(path)
	var battle := _fly()
	var pilot: Node2D = battle._player
	var interval: float = GameState.get_shoot_cooldown()
	_check("blank_profile", FlightPaint.unlocked == 0 and pilot.get_node("Sprite2D").material == null)
	battle._spawn_boss(5)
	var enemy: Node2D = battle._boss
	enemy._stop_entry_motion()
	enemy.position = Vector2(640, 130)
	await _frames(4)
	_check("entry_cannot_unlock", FlightPaint.unlocked == 0 and battle._jobs.clears == 0)
	enemy.die()
	var jobs: Node2D = battle._jobs
	var saved: Dictionary = jobs.checkpoint()
	jobs.clear_stage()
	jobs.restore(saved)
	_check("one_finish_one_unlock", FlightPaint.unlocked == 1 and jobs.clears == 1 and "日冕" in jobs.message()
		and FlightPaint.selected == 0 and not FlightPaint.save_error)
	_check("one_manifest", FlightPaint.station.cores == 1 and FlightPaint.station.ore == 12
		and FlightPaint.station.cells == 7 and FlightPaint.station.posts.size() == 2)
	await _frames(30)
	_check("clear_takes_quiet_interval", battle._first_boss_aftermath_left > 0 and jobs._strip.visible
		and not jobs.visible and jobs.left == saved.left)
	await _frames(40)
	_check("notice_survives_aftermath", jobs._clear_left > 0 and jobs._strip.visible)
	await _capture("clear")
	battle.free()
	var title := TITLE.instantiate()
	get_tree().root.add_child(title)
	get_tree().current_scene = title
	await _frames(6)
	var button: Button = title.get_node("Menu/BtnPaint")
	_check("paint_fits", button.is_visible_in_tree() and get_viewport().get_visible_rect().encloses(button.get_global_rect())
		and not button.get_global_rect().intersects(title.get_node("Menu/BtnTrials").get_global_rect()))
	button.pressed.emit()
	await _frames(7)
	var reopened := Profile.new()
	reopened.open_profile(path)
	_check("reopen_selection", "日冕" in button.text and reopened.unlocked == 1 and reopened.selected == 1
		and reopened.color() == FlightPaint.color())
	await _capture("paint")
	reopened.free()
	title.free()
	battle = _fly()
	await _frames(20)
	pilot = battle._player
	var hull: Sprite2D = pilot.get_node("Sprite2D")
	var material := hull.material as ShaderMaterial
	_check("wings_and_trail", material and material.get_shader_parameter("lacquer") == FlightPaint.color()
		and pilot._feedback._wake._ink == FlightPaint.color())
	_check("no_extra_stats", GameState.level == 1 and GameState.score == 0 and battle._jobs.clears == 0
		and is_equal_approx(GameState.get_shoot_cooldown(), interval))
	await _capture("wings")
	pilot._feedback.set_downed_visual(true)
	_check("downed_replaces_paint", hull.material != material)
	pilot._feedback.set_downed_visual(false)
	_check("revive_restores_paint", hull.material == material)
	_check("second_reward", FlightPaint.earn() == "碧潮")
	_check("bounded_unlocks", FlightPaint.earn() == "蔷薇" and FlightPaint.earn().is_empty() and FlightPaint.unlocked == 3)
	_check("fourth_boss_still_pays", FlightPaint.station.cores == 4 and FlightPaint.station.posts.size() == 5)
	for i in 3:
		FlightPaint.next()
	_check("can_choose_stock", FlightPaint.selected == 0 and not FlightPaint.save_error)
	_check("profile_cleanup", DirAccess.remove_absolute(path) == OK)
	print("[PAINT] SUMMARY pass=%d failed=%d" % [_passed, _failed])
	await preload("res://tests/audio_drain.gd").finish(get_tree())
	get_tree().quit(int(_failed > 0))

func _fly() -> Node2D:
	var scene := MAIN.instantiate()
	scene.capture_mouse_on_entry = false
	get_tree().root.add_child(scene)
	get_tree().current_scene = scene
	scene._wave_director._cooldown = 1000
	scene._asteroid_timer = 1000
	return scene

func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame

func _capture(label: String) -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var path := args[0].path_join(label + ".png")
	_check("capture_" + label, get_viewport().get_texture().get_image().save_png(path) == OK)

func _check(label: String, condition: bool) -> void:
	_passed += int(condition)
	_failed += int(not condition)
	print("[PAINT] ", label, " pass=", condition)
