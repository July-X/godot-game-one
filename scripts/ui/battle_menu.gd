extends CanvasLayer
## 单人暂停只由打开菜单的一方解除。联机时继续收包，重连暂停由 LanRecovery 管理。
const TITLE := "res://scenes/ui/title_screen.tscn"
const THEME := preload("res://scenes/ui/entry_theme.tres")
const TRIGGER_SIZE := Vector2(68, 64)
const PANEL_SIZE := Vector2(540, 248)
const DETAIL_SIZE := Vector2(540, 410)
const GOLD := Color("#ffca67")
var trigger := Button.new()
var shade := ColorRect.new()
var panel := Panel.new()
var resume := Button.new()
var home := Button.new()
var diagnostics := Button.new()
var recorder: Node
var _detail: Label
var _keys: Label
var _safe: Rect2
var _showing_diagnostics := false
var heading := Label.new()
var explanation := Label.new()
var departing := false
var _battle: Node
var _owns_pause := false
var _previous_quit := true
var _owns_back := false
var _mouse_mode := Input.MOUSE_MODE_VISIBLE
var _last_toggle := -1
var _confirming := false
var _entered_at := 0
var _touch := -1
var _pressed_button: Button
var _steering_pilot: Node

func _ready() -> void:
	name = "BattleMenu"
	layer = 45
	process_mode = Node.PROCESS_MODE_ALWAYS
	var hud = get_parent()
	_battle = hud.get_parent()
	if not NetworkManager.is_online():
		take_system_back()

	trigger.name = "Menu"
	trigger.size = TRIGGER_SIZE
	trigger.focus_mode = Control.FOCUS_NONE
	trigger.tooltip_text = "战斗菜单  P"
	trigger.add_theme_stylebox_override("normal", hud._surface(Color("#08182ee6"), Color("#517794")))
	trigger.add_theme_stylebox_override("hover", hud._surface(Color("#203957"), GOLD))
	trigger.add_theme_stylebox_override("pressed", hud._surface(Color("#294359"), GOLD))
	trigger.draw.connect(_draw_trigger)
	add_child(trigger)
	_wire(trigger, toggle)

	shade.name = "Shade"
	shade.color = Color("#010819aa")
	shade.hide()
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.size = PANEL_SIZE
	panel.theme = THEME
	panel.add_theme_stylebox_override("panel", hud._surface(Color("#08162b"), Color("#5487aa")))
	shade.add_child(panel)
	var stripe := ColorRect.new()
	stripe.color = GOLD
	stripe.position = Vector2(238, 0)
	stripe.size = Vector2(64, 4)
	panel.add_child(stripe)
	_label(heading, 26, 31, Color("#fff3da"))
	_label(explanation, 88, 19, Color("#b6d2e9"))
	for button: Button in [resume, home]:
		panel.add_child(button)
		button.size = Vector2(230, 66)
		button.position = Vector2(32 if button == resume else 278, 152)
		button.add_theme_font_size_override("font_size", 23)
	resume.add_theme_stylebox_override("normal", hud._surface(GOLD, GOLD))
	resume.add_theme_stylebox_override("hover", hud._surface(Color("#ffe1a0"), GOLD))
	resume.add_theme_stylebox_override("pressed", hud._surface(Color("#efae42"), GOLD))
	for key in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color"]:
		resume.add_theme_color_override(key, Color("#101828"))
	diagnostics.name = "Diagnostics"
	diagnostics.position = Vector2(422, 23)
	diagnostics.size = Vector2(94, 60)
	diagnostics.add_theme_font_size_override("font_size", 20)
	diagnostics.add_theme_stylebox_override("normal", hud._surface(Color("#102337"), Color("#456887")))
	diagnostics.add_theme_stylebox_override("hover", hud._surface(Color("#203957"), GOLD))
	diagnostics.add_theme_stylebox_override("pressed", hud._surface(Color("#294359"), GOLD))
	panel.add_child(diagnostics)
	_wire(diagnostics, _toggle_diagnostics)
	_wire(resume, _resume)
	_wire(home, _request_end)

## 联机时由 NetworkManager 接管系统返回。搭档在结算页离开后，菜单接手到换场为止。
func take_system_back() -> void:
	if not _owns_back:
		_owns_back = true
		_previous_quit = get_tree().quit_on_go_back
		get_tree().quit_on_go_back = false

func _label(label: Label, top: int, font_size: int, ink: Color) -> void:
	label.size = Vector2(PANEL_SIZE.x, 54)
	label.position.y = top
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", ink)
	panel.add_child(label)

func _draw_trigger() -> void:
	var ink := Color("#d1f1ff")
	for y in [11, 18, 25]:
		trigger.draw_rect(Rect2(21, y, 26, 3), ink)
	trigger.draw_string(trigger.get_theme_default_font(), Vector2(0, 52), "菜单",
		HORIZONTAL_ALIGNMENT_CENTER, TRIGGER_SIZE.x, 18, ink)

func layout(safe: Rect2, left_edge: float) -> void:
	_safe = safe
	trigger.position = Vector2(left_edge, safe.position.y + 14)
	_layout_panel()

func _layout_panel() -> void:
	panel.size = DETAIL_SIZE if _showing_diagnostics else PANEL_SIZE
	panel.scale = Vector2.ONE * minf(1.0, minf((_safe.size.x - 32) / panel.size.x, (_safe.size.y - 32) / panel.size.y))
	panel.position = (_safe.get_center() - panel.size * panel.scale * .5).round()
	resume.position.y = panel.size.y - 96
	home.position.y = resume.position.y

func _wire(button: Button, action: Callable) -> void:
	button.pressed.connect(action)
	enable_touch(button)

## 试飞按钮已有键鼠回调。另一指按住摇杆时，仍走同一个 pressed 信号及其延迟换场。
func enable_touch(button: Button) -> void:
	button.gui_input.connect(_on_touch.bind(button))

func _on_touch(event: InputEvent, button: Button) -> void:
	# 第二指可独立打开菜单。按下和抬起都在同一按钮内才确认，滑走或系统取消不执行。
	if event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION:
		button.accept_event()
	if not event is InputEventScreenTouch or event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	button.accept_event()
	if event.pressed and not event.canceled and not button.disabled and _touch < 0:
		_touch = event.index
		_pressed_button = button
	elif event.index == _touch and (not event.pressed or event.canceled):
		_touch = -1
		if _pressed_button == button and not event.canceled and not button.disabled \
				and Rect2(Vector2.ZERO, button.size).has_point(event.position):
			button.pressed.emit()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and is_node_ready():
		toggle()
	elif what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		_touch = -1

func _input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	if event.pressed and not event.echo and (event.keycode == KEY_P or (event.keycode == KEY_ESCAPE and
			(shade.visible or not GameState.game_running or not _battle.capture_mouse_on_entry))):
		toggle()
	elif shade.visible:
		if event.pressed and not event.echo:
			match event.keycode:
				KEY_TAB:
					if home.has_focus() and diagnostics.visible:
						diagnostics.grab_focus()
					else:
						(home if resume.has_focus() else resume).grab_focus()
				KEY_LEFT, KEY_RIGHT:
					(resume if home.has_focus() else home).grab_focus()
				KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
					if diagnostics.has_focus():
						_toggle_diagnostics()
					elif home.has_focus():
						_request_end()
					else:
						_resume()
	else:
		return
	get_viewport().set_input_as_handled()

func toggle() -> void:
	if departing or _last_toggle == Engine.get_process_frames():
		return
	_last_toggle = Engine.get_process_frames()
	_touch = -1
	if shade.visible:
		_cancel()
		return
	if not GameState.game_running or _battle._fallback_in_progress:
		return_home()
		return
	_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var stick := _battle.get_node_or_null("MobileControls")
	if stick:
		stick.cancel_move_touch()
	var pilot = _battle._player
	if is_instance_valid(pilot):
		pilot._motion.clear_steering()
		# 联机世界还在跑。后生成的本机飞船比菜单先收到方向键，暂时让它交出输入。
		if pilot.is_processing_input():
			_steering_pilot = pilot
			pilot.set_process_input(false)
	trigger.hide()
	shade.show()
	_show_choices(false)
	if NetworkManager.recovery.battle != _battle and not get_tree().paused:
		_entered_at = Time.get_ticks_msec()
		_owns_pause = true
		get_tree().paused = true

func _show_choices(confirm: bool) -> void:
	_confirming = confirm
	_showing_diagnostics = false
	diagnostics.visible = not confirm
	diagnostics.text = "诊断"
	explanation.show()
	if _detail:
		_detail.hide()
		_keys.hide()
	_layout_panel()
	# 两步的离场按钮错开，双击原位置只会回到菜单。键盘焦点同样落在安全选项上。
	resume.position.x = 278 if confirm else 32
	home.position.x = 32 if confirm else 278
	resume.text = "取消" if confirm else "继续战斗"
	home.text = "结束并返回主界面" if confirm else "结束本局"
	resume.grab_focus()
	var linked: bool = NetworkManager.recovery.battle == _battle
	if confirm:
		heading.text = "确定结束本局？"
		if not GameState.normal_growth_enabled:
			explanation.text = "本次试飞将结束，试飞成绩不计入战绩。"
		elif linked:
			explanation.text = "本局不计分，搭档将切换到单人模式。"
		else:
			explanation.text = "本局不计分，已获得的物资和涂装会保留。"
	else:
		heading.text = "联机战斗仍在继续" if linked else "战斗暂停"
		if NetworkManager.recovery.deadline > 0:
			heading.text = "正在等待重连"
		explanation.text = "结束本局将返回主界面。" if not GameState.normal_growth_enabled \
			else "结束本局将返回主界面，本局不计分。"

func _toggle_diagnostics() -> void:
	if _showing_diagnostics:
		_show_choices(false)
		return
	# 不使用诊断的对局无需载入采样器。和原来的离场确认共用一套触摸、焦点和返回处理。
	if not recorder:
		recorder = load("res://scripts/battle/flight_diagnostics.gd").new()
		add_child(recorder)
		_keys = Label.new()
		_detail = Label.new()
		for line: Label in [_keys, _detail]:
			_label(line, 92, 19, Color("#83b9d4") if line == _keys else Color("#f0f8ff"))
			line.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			line.position.x = 32
			line.size = Vector2(104, 198)
			line.add_theme_constant_override("line_spacing", 4)
	_showing_diagnostics = true
	diagnostics.text = "返回"
	heading.text = "本机诊断" if not NetworkManager.is_online() else "诊断 · 战斗继续中"
	explanation.hide()
	_refresh_report()
	_layout_panel()

func _refresh_report() -> void:
	var readings: bool = recorder.recording or recorder.frames.total > 0
	diagnostics.visible = recorder.recording
	_keys.visible = readings
	_keys.text = "本次飞行\n帧间隔\n摇杆处理\n%s\n电池温度\n蓝牙峰值" % ("进程内存" if recorder.is_pss else "引擎内存")
	_detail.position.x = 148 if readings else 32
	_detail.size.x = 360 if readings else 476
	_detail.text = recorder.report()
	_detail.show()
	resume.text = "继续记录" if recorder.recording else ("重新记录" if recorder.frames.total else "开始记录")
	home.text = "停止记录" if recorder.recording else "返回菜单"
	resume.grab_focus()

func _resume() -> void:
	if _showing_diagnostics:
		if not recorder.recording:
			recorder.start()
		close()
	else:
		_cancel()

func _cancel() -> void:
	if _confirming or _showing_diagnostics:
		_show_choices(false)
	else:
		close()

func _request_end() -> void:
	if _showing_diagnostics:
		if recorder.recording:
			recorder.stop()
			_refresh_report()
		else:
			_show_choices(false)
	elif _confirming:
		return_home()
	else:
		_show_choices(true)

func close() -> void:
	# 重连开始时也会调用。丢弃中断前尚未松开的试飞按钮。
	_touch = -1
	if not shade.visible:
		return
	shade.hide()
	trigger.show()
	if is_instance_valid(_steering_pilot):
		_steering_pilot.set_process_input(true)
	_steering_pilot = null
	if _owns_pause:
		GameState.extend_graze_time(Time.get_ticks_msec() - _entered_at)
		get_tree().paused = false
		_owns_pause = false
	if GameState.game_running and not departing and NetworkManager.recovery.deadline == 0:
		Input.mouse_mode = _mouse_mode

func return_home(destination: String = TITLE) -> void:
	if departing or not is_inside_tree():
		return
	departing = true
	# 等本次触摸及其合成鼠标事件都分发完，再卸下场景。
	await get_tree().process_frame
	if not is_inside_tree():
		return
	close()
	if NetworkManager.recovery.battle == _battle or NetworkManager.is_online():
		NetworkManager.disconnect_network()
	GameState.stop_game()
	UpgradeDraft.clear_drafts()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var error := get_tree().change_scene_to_file(destination)
	if error != OK:
		departing = false
		push_error("无法返回 %s，%s" % [destination, error_string(error)])

func _exit_tree() -> void:
	if _owns_pause:
		get_tree().paused = false
	if _owns_back:
		get_tree().quit_on_go_back = _previous_quit
