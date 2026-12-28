extends CanvasLayer

const SafeArea := preload("res://scripts/ui/battle_safe_area.gd")
const RouteRules := preload("res://scripts/battle/trials/rift_route_rules.gd")

@export var show_opening_choices_on_entry := false

@onready var _menu: VBoxContainer = $Menu
@onready var _hero: VBoxContainer = $Hero
@onready var _scores: VBoxContainer = $Scores
@onready var _trial_hub: VBoxContainer = $TrialHub
@onready var _trial_choices: VBoxContainer = $TrialChoices
@onready var _opening_choices: VBoxContainer = $OpeningChoices
@onready var _rift_choices: VBoxContainer = $RiftChoices
var _active_menu: VBoxContainer
var _departing := false
var _quit_before_scores := true
var _closing_scores := false

func _enter_tree() -> void:
	# 两个入口如果已经就绪，首屏排版就能与战场读取重叠。预览不参与换场。
	if Engine.get_process_frames() == 0 and get_tree().current_scene == self:
		FlightLaunch.poll_title()

func _ready() -> void:
	BGM.play_title()
	if NetworkManager.uses_bluetooth():
		$Menu/BtnMultiplayer.detail = "蓝牙直连 · 无需 Wi-Fi"
	var station := FlightPaint.station
	$Menu/BtnOutpost.detail = "等级 %d · 机组 %d/6 · 电池 %d" % [station.rank(), station.posts.size(), station.cells]
	$Menu/BtnOutpost.pressed.connect(_start_game.bind("res://scenes/ui/outpost.tscn"))
	$Menu/BtnScores.pressed.connect(_show_scores)
	$Scores/Back.pressed.connect(_back)
	_scores.minimum_size_changed.connect(_layout_title)
	var records := Leaderboard.get_entries()
	if not records.is_empty():
		$Menu/BtnScores.detail = "最高总分  %d  ·  查看前 10 名" % records[0].score
	if FlightPaint.paint_count() > 0:
		$Menu/BtnPaint.show()
		$Menu/BtnPaint.pressed.connect(_change_paint)
		_update_paint()
	else:
		$Menu/BtnSingle.detail = "击败首艘母舰解锁日冕涂装"
	GameState.rift_remix = false
	GameState.rift_duo_trial = ""
	if not (OS.has_feature("android") or OS.has_feature("ios")):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	$Menu/BtnSingle.pressed.connect(_start_game)
	$Menu/BtnMultiplayer.pressed.connect(_on_multiplayer_pressed)
	# 约定同一条固定航线时，在选号前即可核对版本。
	$TrialHub/Title.text += "   v%s" % ProjectSettings.get_setting("application/config/version")
	$Menu/BtnTrials.pressed.connect(_show_menu.bind(_trial_hub))
	$TrialHub/BtnFirstCard.pressed.connect(_show_menu.bind(_trial_choices))
	_number_badge($TrialHub/BtnFirstCard, "01")
	_bind_trial($TrialHub/BtnOffenseWindow, "02B")
	$TrialHub/BtnOpeningTrial.pressed.connect(_show_menu.bind(_opening_choices))
	_number_badge($TrialHub/BtnOpeningTrial, "03 / 04")
	_bind_trial($TrialHub/BtnLaserTrial, "05")
	$TrialHub/BtnRiftRoute.pressed.connect(_show_menu.bind(_rift_choices))
	$RiftChoices/Original.text = RouteRules.ORIGINAL
	$RiftChoices/Remix.text = RouteRules.REMIX
	$RiftChoices/Original.pressed.connect(_start_rift.bind(false))
	$RiftChoices/Remix.pressed.connect(_start_rift.bind(true))
	_bind_paired($RiftChoices/DualIntercept, GameState.TrialRoutes.DUAL)
	_bind_paired($RiftChoices/Escort, GameState.TrialRoutes.ESCORT)
	_bind_trial($TrialChoices/A, "01A")
	_bind_trial($TrialChoices/B, "01B")
	_bind_trial($OpeningChoices/Start, "03B")
	_bind_trial($OpeningChoices/Classic, "03A")
	_bind_trial($OpeningChoices/A, "04A")
	_bind_trial($OpeningChoices/B, "04B")
	for panel: VBoxContainer in [_trial_hub, _trial_choices, _opening_choices, _rift_choices]:
		panel.get_node("Back").pressed.connect(_back)
	get_viewport().size_changed.connect(_layout_title)
	# 只有移动系统栏会在窗口大小没变时调整安全区。桌面焦点不能覆盖已排好的边距。
	if OS.has_feature("android") or OS.has_feature("ios"):
		get_window().focus_entered.connect(_layout_title)
	_show_menu(_opening_choices if show_opening_choices_on_entry else _menu)
	for button: Button in _menu.get_children():
		button.gui_input.connect(_track_pointer.bind(button))
		button.focus_entered.connect(_preview_route.bind(button))
	# Only the main scene starts before the first frame. Returning from a flight
	# or lobby must not reload the splash texture or cover the menu.
	if Engine.get_process_frames() == 0 and get_tree().current_scene == self:
		add_child(preload("res://scripts/ui/launch_veil.gd").new())
		FlightLaunch.poll_title()
		# 无窗口回放从这里开始，启动图与哨所图集不能在两个线程同时申请贴图。
		FlightLaunch.prepare()

func _bind_paired(button: Button, number: String) -> void:
	button.text = RouteRules.PAIRED[number].room + " · 仅双人"
	button.pressed.connect(_on_multiplayer_pressed.bind(number))
	_number_badge(button, number)

func _bind_trial(button: Button, number: String) -> void:
	button.pressed.connect(_start_game.bind(GameState.TrialRoutes.SOLO[number]))
	_number_badge(button, number)

func _number_badge(button: Button, number: String) -> void:
	var badge := Label.new()
	badge.name = "RouteNumber"
	badge.text = number
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_theme_font_size_override("font_size", 18)
	badge.add_theme_color_override("font_color", Color("#88e7f0"))
	button.add_child(badge)
	badge.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	badge.offset_left = -96
	badge.offset_right = -18

func _change_paint() -> void:
	if _departing:
		return
	FlightPaint.next()
	_update_paint()
	SFX.play_ui_confirm()

func _update_paint() -> void:
	$Menu/BtnPaint.text = "涂装 · %s" % FlightPaint.NAMES[FlightPaint.selected]
	$Menu/BtnPaint.detail = "切换机翼与尾焰 · %s" % ("本次有效" if FlightPaint.save_error
		else "已解锁 %d / %d" % [FlightPaint.paint_count(), FlightPaint.NAMES.size() - 1])
	$Menu/BtnPaint.queue_redraw()
	$Space.update_paint()

func _track_pointer(event: InputEvent, button: Button) -> void:
	if event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION and not button.has_focus():
		button.grab_focus()

func _preview_route(button: Button) -> void:
	$Space.formation = button == $Menu/BtnMultiplayer
	SFX.play_ui_select()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and is_node_ready():
		_layout_title.call_deferred()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and is_node_ready() and _active_menu == _scores:
		_back()

func _exit_tree() -> void:
	if _active_menu == _scores:
		get_tree().quit_on_go_back = _quit_before_scores

func _show_scores() -> void:
	if _departing or _active_menu != _menu:
		return
	_quit_before_scores = get_tree().quit_on_go_back
	get_tree().quit_on_go_back = false
	$Scores/Panel/Content/Table.refresh()
	_show_menu(_scores, $Scores/Back)

func _show_menu(active: VBoxContainer, focus: Button = null) -> void:
	if _departing:
		return
	_active_menu = active
	for menu: VBoxContainer in [_menu, _scores, _trial_hub, _trial_choices, _opening_choices, _rift_choices]:
		menu.visible = menu == active
	_layout_title()
	if focus == null:
		for child in active.get_children():
			if child is Button:
				focus = child
				break
	if focus:
		focus.grab_focus()

func _back() -> void:
	if _active_menu == _scores:
		if _closing_scores:
			return
		_closing_scores = true
		# 系统在通知之后还会发根窗口信号，下一帧再恢复首页的退出设置。
		await get_tree().process_frame
		if not is_inside_tree():
			return
		get_tree().quit_on_go_back = _quit_before_scores
		_closing_scores = false
		_show_menu(_menu, $Menu/BtnScores)
	elif _active_menu == _trial_hub:
		_show_menu(_menu, $Menu/BtnTrials)
	elif _active_menu == _trial_choices:
		_show_menu(_trial_hub, $TrialHub/BtnFirstCard)
	elif _active_menu == _opening_choices:
		_show_menu(_trial_hub, $TrialHub/BtnOpeningTrial)
	elif _active_menu == _rift_choices:
		_show_menu(_trial_hub, $TrialHub/BtnRiftRoute)

func _layout_title() -> void:
	_layout_in_safe_area(SafeArea.for_viewport(get_viewport()))

func _layout_in_safe_area(safe: Rect2) -> void:
	if not is_instance_valid(_active_menu):
		return
	var content := safe.grow(-SafeArea.MENU_MARGIN)
	var poster := content.size.x >= 790.0 and _active_menu in [_menu, _trial_hub]
	$Space.show_flyby(poster and _active_menu == _menu)
	if _active_menu == _scores:
		_hero.hide()
		_scores.size = Vector2(minf(806.0, content.size.x), 0)
		_scores.scale = Vector2.ONE * minf(1.0, minf(content.size.x / _scores.size.x, content.size.y / _scores.size.y))
		_scores.position = (content.get_center() - _scores.size * _scores.scale * .5).round()
		return
	var width := minf(416.0, content.size.x * 0.43) if poster else minf(430.0, content.size.x)
	_active_menu.size = Vector2(width, 0)
	var center := content.get_center()
	if poster:
		center.x = content.position.x + content.size.x * 0.255
	var logo_width := minf(content.size.x * 0.395, 536.0) if poster else width
	var gap := 34.0 if _active_menu == _menu else 16.0
	var available := content.size.y - _active_menu.size.y - gap
	_hero.visible = available >= 88.0
	_hero.size = Vector2(logo_width, clampf(available, 88.0, logo_width * 0.317 + 35.0))
	var hero_height := _hero.size.y + gap if _hero.visible else 0.0
	var top := center.y - (_active_menu.size.y + hero_height) * 0.5
	_hero.position = Vector2(center.x - logo_width * 0.5, top).round()
	_active_menu.position = Vector2(center.x - width * 0.5, top + hero_height).round()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not _menu.visible:
		_back()
		get_viewport().set_input_as_handled()
		return
	if _menu.visible and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_W or (event.keycode == KEY_ENTER and get_viewport().gui_get_focus_owner() == null):
			_start_game()

func _start_game(scene_path := FlightLaunch.BATTLE, remix := false, duo_trial := "") -> void:
	if _departing or not is_inside_tree():
		return
	_departing = true
	# 触摸转成的鼠标事件可能在同一次输入分发中继续访问标题按钮。
	# 等下一帧再移除标题场景，期间只接受第一次选择。
	await get_tree().process_frame
	if not is_inside_tree():
		return
	# 试飞同样引用主战场，预载途中直接同步读这些依赖会让标题动画停住。
	if FlightLaunch.waiting_for(scene_path):
		var heading := _active_menu.get_node_or_null("Title") as Label
		var detail: String = heading.text if heading else $Menu/BtnSingle.detail
		if heading:
			heading.text = "正在准备试飞…"
		elif scene_path == FlightLaunch.BATTLE:
			$Menu/BtnSingle.detail = "正在准备战机…"
		while FlightLaunch.waiting_for(scene_path):
			await get_tree().process_frame
			if not is_inside_tree():
				return
		if heading:
			heading.text = detail
		else:
			$Menu/BtnSingle.detail = detail
	HarmonyBridge.stop_all()
	NetworkManager.disconnect_network()
	GameState.rift_remix = remix
	GameState.rift_duo_trial = duo_trial
	var result := get_tree().change_scene_to_file(scene_path)
	if result != OK:
		_departing = false
		push_error("无法进入 %s：%s" % [scene_path, error_string(result)])

func _start_rift(remix: bool) -> void:
	_start_game("res://scenes/rift_route_trial.tscn", remix)

func _on_multiplayer_pressed(duo_trial := "") -> void:
	_start_game("res://scenes/ui/lobby.tscn", false, duo_trial)
