extends Node
## 开发窗口只提供输入与开场布阵。战斗、受击和选卡由正式场景处理。
const MAIN := preload("res://scenes/main.tscn")
const SEED := 47681
const LOOP_TICKS := 60 * 72
const READ_CARD_TICKS := 72
enum Mode { AUTO, DESKTOP, TOUCH }
var _battle
var _pilot
var _demo_target: Node2D
var _stick
var _tick := 0
var _shown_draft := -1
var _choose_at := 0
var _mode := Mode.AUTO
var _muted := true

func _ready() -> void:
	if OS.has_feature("release"):
		get_tree().quit(1)
		return
	var args := OS.get_cmdline_user_args()
	_muted = not args.has("sound")
	if args.has("touch"):
		_mode = Mode.TOUCH
	elif args.has("desktop"):
		_mode = Mode.DESKTOP
	AudioServer.set_bus_mute(0, _muted)
	get_tree().scene_changed.connect(_follow_restart)
	_start.call_deferred()
	if args.has("watch"):
		# 真正的候选窗口完成启动检查，避免每次保存都重复加载一次战场。
		for frame in 20:
			await get_tree().physics_frame
		if is_instance_valid(_pilot) and _pilot.is_inside_tree():
			print("[LIVE] checked")
		else:
			push_error("试飞未能生成玩家")

func _start(mode: Mode = _mode) -> void:
	# 直到切场时才改变模式，防止旧场景在最后一个物理帧读取新模式的输入节点。
	_mode = mode
	# 重试按钮可能已经重载了正式场景，始终只保留一场战斗。
	var last := get_tree().current_scene
	if last != self and is_instance_valid(last):
		last.free()
	Engine.time_scale = 1.0
	_tick = 0
	_shown_draft = -1
	seed(SEED)
	_battle = MAIN.instantiate()
	_battle.capture_mouse_on_entry = _mode == Mode.DESKTOP
	if _mode != Mode.DESKTOP:
		# 与手机一样，在挂载 HUD 和机师前放好摇杆，使用正式的信号连接。
		_battle._spawn_mobile_controls()
	get_tree().root.add_child(_battle)
	get_tree().current_scene = _battle
	_battle._wave_director._rng.seed = SEED
	UpgradeDraft._rng.seed = SEED
	_pilot = _battle._player
	if _mode == Mode.AUTO:
		_battle._jobs._rng.seed = SEED
		_pilot.set_process_unhandled_input(false)
		_stick = _battle.get_node("MobileControls")
		_battle._wave_director._cooldown = 4.5
		_battle._asteroid_timer = 5.0
		var width: float = get_viewport().get_visible_rect().size.x
		for i in 7:
			var foe = _battle._spawn_enemy_at([2, 1, 0, 1, 0, 2, 2][i],
				Vector2(width * (i + 1) / 8.0, 175 + (i % 2) * 88),
				0, true, false, i == 1 or i == 5)
			foe._shoot_timer = 0.86 + 0.18 * (i % 3)
			if i == 5:
				_demo_target = foe
	_update_title()

func _follow_restart() -> void:
	# 结算页通过引擎重载 main.tscn，重新挂上桌面模拟的触屏。
	var current := get_tree().current_scene
	if not is_instance_valid(current):
		return
	if current.scene_file_path == "res://scenes/ui/title_screen.tscn":
		# 从标题主动开局应由本人接手，演示用的摇杆随旧战场一同销毁。
		_battle = null
		_pilot = null
		_stick = null
		_demo_target = null
		if _mode == Mode.AUTO:
			_mode = Mode.DESKTOP
			_update_title()
		return
	if current == _battle or current.scene_file_path != MAIN.resource_path:
		return
	_battle = current
	_pilot = _battle._player
	if _mode == Mode.TOUCH:
		_battle.capture_mouse_on_entry = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_battle._spawn_mobile_controls()
		_battle.get_node("MobileControls").move_input.connect(_pilot._motion.handle_mobile_move)
		_pilot._motion.mobile_mode = true
		_battle._hud._layout_battle_hud()
		_battle._hud._update_platform_hints()
	_update_title()

func _update_title() -> void:
	AudioServer.set_bus_mute(0, _muted)
	print("[LIVE] ready mode=", Mode.keys()[_mode], " muted=", _muted)
	get_window().title = "星环哨站  /  %s     Tab  %s     F6  %s     F7  后期选卡     M  %s     F5  重试" % [
		["自动演示", "键鼠试飞", "按住左半屏拖动"][int(_mode)],
		"自动演示" if _mode == Mode.DESKTOP else "键鼠试飞",
		"自动演示" if _mode == Mode.TOUCH else "模拟触屏", "开启声音" if _muted else "静音"]

func _input(event: InputEvent) -> void:
	if _mode == Mode.TOUCH and event is InputEventMouse and is_instance_valid(_battle) and get_tree().current_scene == _battle:
		_forward_finger(event)
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_SHIFT:
			if _mode != Mode.TOUCH or not is_instance_valid(_pilot):
				return
			_pilot.request_touch_dash()
		KEY_TAB, KEY_F6, KEY_F5:
			var next_mode := _mode
			if event.keycode == KEY_TAB:
				next_mode = Mode.AUTO if _mode == Mode.DESKTOP else Mode.DESKTOP
			elif event.keycode == KEY_F6:
				next_mode = Mode.AUTO if _mode == Mode.TOUCH else Mode.TOUCH
			_start.call_deferred(next_mode)
		KEY_F7:
			_preview_last_choice.call_deferred()
		KEY_M:
			_muted = not _muted
			_update_title()
		_:
			return
	get_viewport().set_input_as_handled()

func _preview_last_choice() -> void:
	_start(Mode.TOUCH)
	# Use the actual growth path to reach the last layer. This scene is excluded from exports.
	for card: Dictionary in UpgradeDraft.CARDS:
		for i in int(card.max_stacks) - int(card.id == "pierce"):
			if GameState.card_gain(1, card.id) <= 0:
				break
			GameState.apply_card(1, card.id)
	GameState.level_up()

func _forward_finger(event: InputEventMouse) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	var finger: InputEvent
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		finger = InputEventScreenTouch.new()
		finger.pressed = event.pressed
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		finger = InputEventScreenDrag.new()
		finger.relative = event.relative
	else:
		return
	finger.position = event.position
	get_viewport().set_input_as_handled()
	# 等本次鼠标事件分发完再送触摸，避免按钮同时收到两种点击。
	get_viewport().push_input.call_deferred(finger, true)

func _physics_process(_delta: float) -> void:
	if _mode != Mode.AUTO or not is_instance_valid(_battle) or get_tree().current_scene != _battle:
		return
	_tick += 1
	if _tick >= LOOP_TICKS or not GameState.game_running:
		_start.call_deferred()
		_tick = 0
		return
	if not is_instance_valid(_pilot):
		return
	var view := get_viewport().get_visible_rect().size
	var t := _tick / 60.0
	var aim := view * Vector2(0.5, 0.66)
	aim += Vector2(285 * sin(1.08 * t), 94 * cos(1.81 * t))
	var axis: Vector2 = (aim - _pilot.position).limit_length(72) / 72
	var jobs: Node2D = _battle._jobs
	if jobs.visible and jobs.kind != jobs.Job.REST:
		var target := 1
		if jobs.kind == jobs.Job.RELAY:
			target = jobs.step
		elif jobs.kind == jobs.Job.POD:
			target = 0 if jobs.hp.x > 0 else 1 if jobs.hp.y > 0 else 2
		axis = _pilot.position.direction_to(jobs.point(target))
		if jobs.kind == jobs.Job.CARGO or (jobs.kind == jobs.Job.POD and target != 2):
			axis *= .45
	elif is_instance_valid(_battle._elite):
		var flank := Vector2(_battle._elite.position.x + 18 * sin(3 * t), view.y * .75 + 53 * cos(2 * t))
		axis = (flank - _pilot.position).limit_length(60) / 60
	elif is_instance_valid(_demo_target) and _demo_target.is_interceptable():
		axis = _pilot.position.direction_to(_demo_target.position) * 0.42
	# 失焦会松开摇杆，恢复后重新落指。另一根手指按正式技能按钮。
	if _stick._move_touch_id < 0:
		_touch(0, Vector2(152, view.y - 144), true)
	var drag := InputEventScreenDrag.new()
	drag.position = _stick._joystick_center + axis * _stick.joystick_radius
	get_viewport().push_input(drag, true)
	match _tick % 420:
		146: _press_skill("dash")
		212: _press_skill("laser")
		314: _press_skill("skill")
	if UpgradeDraft.has_draft(1):
		# 从每批卡出现时开始计时，避免奖励刚亮起就被固定节拍选掉。
		var draft_id := int(UpgradeDraft.get_draft(1).id)
		if draft_id != _shown_draft:
			_shown_draft = draft_id
			_choose_at = _tick + READ_CARD_TICKS
		elif _tick >= _choose_at:
			UpgradeDraft.choose_card(1, 0, "key")

func _press_skill(action: String) -> void:
	for slot in _battle._hud._skill_slots:
		if slot.data.action == action:
			var at: Vector2 = slot.button.get_global_rect().get_center()
			_touch(1, at, true)
			_touch(1, at, false)
			return

func _touch(index: int, at: Vector2, pressed: bool) -> void:
	var touch := InputEventScreenTouch.new()
	touch.index = index
	touch.position = at
	touch.pressed = pressed
	get_viewport().push_input(touch, true)
