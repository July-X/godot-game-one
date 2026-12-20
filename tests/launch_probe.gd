extends "res://scripts/ui/title_screen.gd"
## 继承真实标题场景，在引擎第一帧前启动，覆盖从别的场景跳入标题无法触发的分支。

const Veil := preload("res://scripts/ui/launch_veil.gd")
var _failures := 0


func _ready() -> void:
	super()
	var veil := _cover(self)
	_check("cold_start", veil != null and veil.texture != null and veil.material is ShaderMaterial)
	await get_tree().process_frame
	await get_tree().process_frame
	if OS.get_cmdline_user_args().has("touch"):
		_check("still_opening", is_instance_valid(veil) and veil.visible)
		var at: Vector2 = $Menu/BtnTrials.get_global_rect().get_center()
		for pressed in [true, false]:
			var event := InputEventScreenTouch.new()
			event.position = get_viewport().get_final_transform() * at
			event.pressed = pressed
			Input.parse_input_event(event)
			Input.flush_buffered_events()
			await get_tree().process_frame
		_check("first_tap_opens_trials", _trial_hub.visible)
	else:
		await get_tree().create_timer(Veil.DURATION + 0.1).timeout
		_check("menu_ready", _menu.visible)
	_check("cover_released", not is_instance_valid(veil))
	var returned := preload("res://scenes/ui/title_screen.tscn").instantiate()
	add_child(returned)
	_check("no_replay", _cover(returned) == null)
	returned.queue_free()
	await preload("res://tests/audio_drain.gd").finish(get_tree())
	print("[LAUNCH] failed=", _failures)
	get_tree().quit(int(_failures > 0))


func _cover(title: Node) -> TextureRect:
	for child in title.get_children():
		if child is Veil:
			return child
	return null


func _check(label: String, ok: bool) -> void:
	print("[LAUNCH] ", label, " pass=", ok)
	_failures += int(not ok)
