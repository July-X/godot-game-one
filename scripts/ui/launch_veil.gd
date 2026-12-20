extends TextureRect
## 与引擎共用启动图。菜单从第一帧起就能接收输入，返回时不再加载这张图。

const DURATION := 0.95


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	expand_mode = EXPAND_IGNORE_SIZE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	texture_filter = TEXTURE_FILTER_LINEAR
	texture = load(ProjectSettings.get_setting("application/boot_splash/image")) as Texture2D
	var reveal := ShaderMaterial.new()
	reveal.shader = preload("res://scripts/ui/launch_veil.gdshader")
	reveal.set_shader_parameter("night", ProjectSettings.get_setting("application/boot_splash/bg_color"))
	material = reveal
	var tween := create_tween()
	tween.tween_method(func(t: float): reveal.set_shader_parameter("progress", t), 0.0, 1.0, DURATION)
	tween.tween_callback(queue_free)


func _input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo():
		# 不消费事件，首击仍能出击。
		hide()
		queue_free()
