extends CanvasLayer
const Palette = preload("res://scripts/visuals/palette.gd")
const SafeArea = preload("res://scripts/ui/battle_safe_area.gd")
const SkillButton = preload("res://scripts/ui/skill_button.gd")
## HUD 控制器 — 动态技能条 + 像素风 UI

@onready var _score_label: Label = $ScoreLabel
@onready var _level_label: Label = $LevelLabel
@onready var _phase_label: Label = $PhaseLabel
@onready var _local_pilot: Control = $LocalPilot
@onready var _wingman: Control = $Wingman
@onready var _player_scores_label: Label = $PlayerScoresLabel
@onready var _powerup_display: VBoxContainer = $PowerupDisplay
@onready var _graze_label: Label = $GrazeLabel
@onready var _draft_panel: VBoxContainer = $DraftPanel
@onready var _draft_title: Label = $DraftPanel/Heading/DraftTitle
@onready var _draft_clock: Label = $DraftPanel/Heading/Countdown
@onready var _draft_time_bar: ProgressBar = $DraftPanel/TimeBar
@onready var _draft_row: HBoxContainer = $DraftPanel/CardRow
@onready var _evolution_label: Label = $EvolutionLabel
@onready var _downed_label: Label = $DownedLabel
@onready var _controls_label: Label = $ControlsLabel
@onready var _fps_label: Label = $FpsLabel
@onready var _score_rows: Array[Label] = [_score_label, _level_label, _phase_label, _player_scores_label, _fps_label]
@onready var _game_over_panel: Panel = $GameOverPanel
@onready var _final_score_label: Label = $GameOverPanel/VBox/FinalScoreLabel
@onready var _final_level_label: Label = $GameOverPanel/VBox/FinalLevelLabel
@onready var _restart_button: Button = $GameOverPanel/VBox/Actions/Restart
@onready var _outpost_button: Button = $GameOverPanel/VBox/Actions/Outpost
@onready var _home_button: Button = $GameOverPanel/VBox/Actions/Home
@onready var _perm_leaderboard_entries = $GameOverPanel/VBox/LeaderboardEntries
@onready var _skill_bar: Control = $SkillBar
var menu := preload("res://scripts/ui/battle_menu.gd").new()

var _damage_flash: ColorRect

## 技能槽数据（新增技能只需在这里加一条）
## {name, action, key, touch_offset, bar_color}
var _skill_data: Array[Dictionary] = []
## 运行时生成的技能槽节点列表
var _skill_slots: Array[Dictionary] = []
class PowerBar extends HBoxContainer:
	var background := ColorRect.new()
	var fill := ColorRect.new()
	var value := Label.new()

var _power_bars: Dictionary[String, PowerBar] = {}
var _cached_spread_level: int = -1
var _cached_speed_level: int = -1
var _cached_power_level: int = -1
var _cached_extra_bullet_count: int = -1
var _cached_extra_damage_bonus: int = -1
var _cached_laser_cd_bonus: float = -1.0
var _cached_move_speed_bonus: float = -1.0
var _cached_score: int = -1
var _cached_player_scores_signature: String = ""
var _fps_accum: float = 0.0
var _active_pickup_toasts: Array = []
var _boss_status_root: Control = null
var _boss_status_fill: ColorRect = null
var _boss_shield_fill: ColorRect = null
var _boss_status_label: Label = null
var _boss_status_phase: Label = null
var _boss_attack_label: Label = null
var _boss_shield_release_left := 0.0
var _alert_label: Label
var _alert_tween: Tween
var _safe_rect := Rect2()
var _draft_cards: Array = []
var _draft_batch := -1
var _draft_owned: Dictionary = {}
var _draft_prompt := ""
var _recommends_first := false
var _job_bonus := false
var _rejected_action := ""
var _rejected_until := 0
var first_boss_bonus_presentation := false
var _first_boss_laser_pending := false
var _first_boss_laser_tween: Tween
var _first_boss_laser_icon: TextureRect
const BOSS_BAR_SIZE := Vector2(520, 54)
const EDGE_MARGIN := 18.0
const SIDE_WIDTH := 264.0
var _side_width := SIDE_WIDTH
const SCORE_CORNER_INSET := Vector2(40.0, 32.0)
const POWERUP_BAR_WIDTH: int = 136
const POWERUP_BAR_HEIGHT: int = 22
const BOSS_BONUS_LASER_CD_MAX: float = 5.0
const BOSS_BONUS_BULLET_COUNT_MAX: float = 4.0
const BOSS_BONUS_DAMAGE_MAX: float = 20.0
const BOSS_BONUS_MOVE_SPEED_MAX: float = 0.5
const SKILL_SLOT_DESKTOP: Vector2 = Vector2(96, 100)
const TOUCH_SKILL_SIZE := 106.0
const TOUCH_DASH_SIZE := 128.0
## 原尺寸下，从安全区右下角到技能组包围框两角的距离。
const TOUCH_GROUP_ORIGIN := Vector2(297, 297)
const TOUCH_SKILL_INSET := Vector2(44, 48)

## 图标资源缺失时的字形兜底（见 _create_skill_slot）
const SKILL_GLYPH: Dictionary = {
	"laser": "L", "skill": "S", "dash": "»",
}

func _ready() -> void:
	layer = 20
	_game_over_panel.visible = false
	_fps_label.visible = OS.get_cmdline_user_args().has("--fps")
	for child in get_children():
		_set_control_ignore_input(child)
	for label in _score_rows:
		label.set_anchors_preset(Control.PRESET_TOP_LEFT)
		label.minimum_size_changed.connect(_on_score_size_changed)
	_wingman.resized.connect(_on_score_size_changed)
	_draft_panel.minimum_size_changed.connect(_position_draft_panel)
	_draft_panel.visibility_changed.connect(_position_draft_panel)
	for detail in [_graze_label, _evolution_label]:
		detail.visibility_changed.connect(_layout_powerups)
	_powerup_display.resized.connect(_layout_powerups)
	add_child(menu)
	# 结算按钮需要重新接收触摸，其余信息仍允许穿透。
	for action in [_restart_button, _outpost_button, _home_button]:
		action.mouse_filter = Control.MOUSE_FILTER_STOP
	_restart_button.pressed.connect(Callable(get_parent(), "_restart"), CONNECT_DEFERRED)
	_restart_button.gui_input.connect(_on_restart_touch)
	_outpost_button.pressed.connect(_return_to_outpost)
	_home_button.pressed.connect(menu.return_home)
	$GameOverPanel/VBox.minimum_size_changed.connect(_layout_result)
	_setup_damage_flash()
	_update_platform_hints()
	_draft_time_bar.max_value = UpgradeDraft.DRAFT_TIMEOUT_SECONDS
	_draft_time_bar.add_theme_stylebox_override("background", _surface(Color("#243244")))
	_draft_time_bar.add_theme_stylebox_override("fill", _surface(Color("#ffc45e")))
	_setup_skill_bar()
	_layout_battle_hud()
	get_viewport().size_changed.connect(_layout_battle_hud)
	get_window().focus_entered.connect(_layout_battle_hud)

	GameState.score_changed.connect(_on_score_changed)
	GameState.level_changed.connect(_on_level_changed)
	GameState.powerup_collected.connect(_on_powerup_collected)
	GameState.player_scores_changed.connect(_on_player_scores_changed)
	GameState.laser_used.connect(_on_first_boss_reward_laser_used)
	UpgradeDraft.draft_opened.connect(_on_draft_opened)
	_update_score(0)
	_update_level(1)
	_update_pilots()
	_update_player_scores(GameState.get_all_player_scores(), GameState.score)
	_update_powerup_display()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and is_node_ready():
		_layout_battle_hud.call_deferred()

func _process(_delta: float) -> void:
	_boss_shield_release_left = maxf(_boss_shield_release_left - _delta, 0.0)
	_update_pilots()
	_refresh_score_if_needed()
	_update_level(GameState.level)
	_update_cooldowns()
	_refresh_powerup_display_if_needed()
	_update_graze_display()
	_update_draft_panel()
	_update_evolution_display()
	_update_downed_display()
	_update_fps(_delta)


func _update_downed_display() -> void:
	var visible := NetworkManager.is_online() and GameState.game_running
	if visible != _downed_label.visible:
		_downed_label.visible = visible
		_position_draft_panel()
	if not visible:
		return
	var text := "救援 %d/%d" % [GameState.rescues_left, GameState.RESCUE_LIMIT]
	var downed := GameState.rescue_peer_id
	if downed > 0:
		text = "%s 倒地 · %d 秒 · 入圈%s" % [_peer_label(downed), GameState.rescue_seconds, text]
	elif GameState.flight.is_escort():
		text = "队友" + text
	if _downed_label.text != text:
		_downed_label.text = text
		var warn := downed > 0 and GameState.rescue_seconds <= GameState.RESCUE_WARNING_SECONDS
		_downed_label.add_theme_color_override("font_color", Palette.DOWNED_CRITICAL if warn else Palette.DOWNED_SAFE)


## 同一排 Button 显示常规三选一和试飞的四张卡，确认仍由 UpgradeDraft 处理。
var _draft_card_buttons: Array[Button] = []

func _on_draft_opened(pid: int, _cards: Array) -> void:
	if pid != _local_peer_id():
		return
	_update_draft_panel()

func _update_draft_panel() -> void:
	var my_pid := _local_peer_id()
	if not GameState.game_running or not UpgradeDraft.has_draft(my_pid):
		_draft_panel.visible = false
		_draft_batch = -1
		return
	var draft := UpgradeDraft.get_draft(my_pid)
	var cards: Array = draft.cards
	_draft_panel.visible = true
	var recommends_first := bool(draft.get("recommends_first", false))
	var job_bonus := bool(draft.get("from_job", false))
	# 同样的三张卡也可能属于下一批，重连还可能先刷新卡层。倒计时变化不重排按钮。
	var owned := GameState.get_card_stacks(my_pid)
	if draft.id != _draft_batch or owned != _draft_owned or cards != _draft_cards \
			or _recommends_first != recommends_first or job_bonus != _job_bonus:
		_draft_batch = draft.id
		_draft_owned = owned.duplicate()
		_job_bonus = job_bonus
		_draft_cards = cards.duplicate()
		_recommends_first = recommends_first
		_populate_draft(cards)
		_layout_draft_cards()
	var left := float(draft.left)
	_draft_time_bar.value = left
	_draft_clock.text = "%02d 秒" % ceili(left)

func _populate_draft(cards: Array) -> void:
	while _draft_card_buttons.size() < cards.size():
		var icon := Control.new()
		icon.name = "Icon"
		icon.set_script(preload("res://scripts/ui/card_icon.gd"))
		var card_name := _label(22, Vector2.ZERO, Vector2.ZERO)
		card_name.name = "CardName"
		var description := _label(18, Vector2.ZERO, Vector2.ZERO)
		description.name = "Description"
		description.add_theme_color_override("font_color", Color("#d1e0ed"))
		var button := Button.new()
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_filter = Control.MOUSE_FILTER_PASS
		button.add_child(icon)
		button.add_child(card_name)
		button.add_child(description)
		button.add_child(preload("res://scripts/ui/card_evolution.gd").new())
		var index := _draft_card_buttons.size()
		button.pressed.connect(_on_draft_card_pressed.bind(index))
		button.gui_input.connect(_on_draft_card_touch.bind(button, index))
		_draft_row.add_child(button)
		_set_control_ignore_input(icon)
		_draft_card_buttons.append(button)
	for i in _draft_card_buttons.size():
		var button := _draft_card_buttons[i]
		button.visible = i < cards.size()
		if not button.visible:
			continue
		var card := UpgradeDraft.card_by_id(str(cards[i]))
		var tint := Palette.CARD_STYLE if card.kind == "style" else Palette.CARD_STAT
		var card_name: Label = button.get_node("CardName")
		card_name.text = "%d  %s" % [i + 1, card.name]
		card_name.add_theme_color_override("font_color", tint)
		var description := UpgradeDraft.description(card, _local_peer_id())
		if i == 0 and _recommends_first and GameState.card_gain(_local_peer_id(), card.id) > 0:
			description = "推荐 · 缩短主炮开火间隔"
		button.get_node("Icon").setup(card.icon, tint)
		button.get_node("Evolution").refresh(card.id, _local_peer_id(), description)
	_update_draft_title()

func set_draft_prompt(text: String) -> void:
	_draft_prompt = text
	# 教学保留紧凑面板的热区。普通局只有真正的卡片按钮接收新触摸。
	_draft_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE if text.is_empty() else Control.MOUSE_FILTER_STOP
	_update_draft_title()
	if not _draft_cards.is_empty():
		_layout_draft_cards()

func _update_draft_title() -> void:
	var keys := ["按 1", "按 1 / 2", "按 1 / 2 / 3"]
	var action: String = "点选卡片" if _is_touch_platform() else keys[clampi(_draft_cards.size(), 1, 3) - 1]
	var fallback := "超时选推荐" if _recommends_first else "超时取第一张"
	var source := "本机升级"
	if GameState.normal_growth_enabled:
		source = "星章加选" if _job_bonus else "升级补盾"
	_draft_title.text = "%s · %s · %s" % [source, action, fallback] if _draft_prompt.is_empty() else _draft_prompt

func _on_draft_card_pressed(index: int) -> void:
	UpgradeDraft.choose_card(_local_peer_id(), index, "tap")

func _on_draft_card_touch(event: InputEvent, button: Button, index: int) -> void:
	if _accept_touch_press(event, button):
		_on_draft_card_pressed(index)

func _accept_touch_press(event: InputEvent, button: Button) -> bool:
	if event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION:
		button.accept_event()
	if event is InputEventScreenTouch and event.device != InputEvent.DEVICE_ID_EMULATION and event.pressed and not event.canceled:
		button.accept_event()
		return true
	return false

func _is_touch_platform() -> bool:
	return OS.has_feature("android") or OS.has_feature("ios") or get_parent().has_node("MobileControls")


## 已激活的组合进化提示。玩家看不到自己解锁了什么，
## 组合进化就只是"数值莫名变强"，构筑感建立不起来。
func _update_evolution_display() -> void:
	if _evolution_label == null:
		return
	var evos: Array = GameState.get_active_evolutions(_local_peer_id())
	if evos.is_empty():
		_evolution_label.visible = false
		return
	_evolution_label.visible = true
	var names: Array = []
	for evo: Dictionary in evos:
		names.append(str(evo.get("name", "")))
	_evolution_label.text = "进化：%s" % " · ".join(PackedStringArray(names))


func _local_peer_id() -> int:
	if NetworkManager.is_online() and multiplayer != null \
			and multiplayer.has_multiplayer_peer():
		return NetworkManager.local_player_id()
	return 1


## 擦弹层数指示。**必须有这个提示**：擦弹是"主动贴着子弹飞"的机制，
## 玩家不知道它存在、也看不到收益，就永远不会去尝试。
## 层数归零时隐藏而不是显示 0，避免常驻一行没用的字。
func _update_graze_display() -> void:
	if _graze_label == null:
		return
	var stacks: int = GameState.get_graze_stacks()
	if stacks <= 0:
		_graze_label.visible = false
		return
	_graze_label.visible = true
	var bonus: int = int(round(GameState.get_graze_fire_rate_bonus() * 100.0))
	_graze_label.text = "擦弹 ×%d  射速 +%d%%" % [stacks, bonus]


## ── 动态技能条 ──────────────────────────────────────────────
## 桌面保持横排，触屏以安全区右下角为基准排出拇指弧。
func _setup_skill_bar() -> void:
	_skill_data = [
		{
			"name": "激光",
			"action": "laser", "key": KEY_Q,
			"touch_offset": Vector2(149, 244),
			"bar_color": Color("#9999ff"),
		},
		{
			"name": "散射",
			"action": "skill", "key": KEY_W,
			"touch_offset": Vector2(244, 148),
			"bar_color": Color("#ffb85a"),
		},
		{
			"name": "闪避",
			"action": "dash", "key": KEY_SHIFT,
			"touch_offset": Vector2(108, 112),
			"bar_color": Color("#55cfe6"),
		},
	]

	for data in _skill_data:
		_create_skill_slot(data)
	GameState.cast_rejected.connect(_on_cast_rejected)

func _create_skill_slot(data: Dictionary) -> void:
	var btn := SkillButton.new()
	btn.mouse_filter = Control.MOUSE_FILTER_PASS
	btn.focus_mode = Control.FOCUS_NONE
	btn.accent = (data.bar_color as Color).lightened(0.25)
	_style_desktop_skill_button(btn)
	btn.pressed.connect(_on_skill_slot_pressed.bind(data))
	btn.gui_input.connect(_on_skill_slot_touch.bind(btn, data))
	_skill_bar.add_child(btn)

	var icon := TextureRect.new()
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex_path: String = "res://assets/sprites/ui/skill_%s.png" % data.action
	if ResourceLoader.exists(tex_path):
		icon.texture = load(tex_path)
	else:
		var fallback := _label(23, Vector2.ZERO, Vector2(36, 32), HORIZONTAL_ALIGNMENT_CENTER)
		fallback.text = SKILL_GLYPH.get(str(data.action), "?")
		icon.add_child(fallback)
	btn.add_child(icon)

	var key_label := _label(15, Vector2(6, 2), Vector2(42, 19))
	key_label.text = OS.get_keycode_string(data.key)
	key_label.add_theme_color_override("font_color", Color("#cbdef2"))
	btn.add_child(key_label)
	var action_label := _label(19, Vector2.ZERO, Vector2.ZERO, HORIZONTAL_ALIGNMENT_CENTER)
	action_label.text = data.name
	btn.add_child(action_label)
	var cooldown := _label(16, Vector2.ZERO, Vector2.ZERO, HORIZONTAL_ALIGNMENT_CENTER)
	cooldown.add_theme_color_override("font_outline_color", Color("#071024"))
	btn.add_child(cooldown)
	var progress := ColorRect.new()
	progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	progress.color = data.bar_color
	btn.add_child(progress)

	_skill_slots.append({
		"data": data, "button": btn, "icon": icon, "key": key_label,
		"name": action_label, "progress": progress, "cd_label": cooldown,
	})

func _style_desktop_skill_button(btn: Button) -> void:
	btn.add_theme_stylebox_override("normal", _surface(Color("#09162bed"), Color("#425878")))
	btn.add_theme_stylebox_override("hover", _surface(Color("#20374bdc"), Palette.CARD_STYLE))
	btn.add_theme_stylebox_override("pressed", _surface(Color("#2a455de8"), Palette.CARD_STYLE))

func _layout_battle_hud() -> void:
	_layout_in_safe_area(SafeArea.for_viewport(get_viewport()))

func _layout_in_safe_area(safe: Rect2) -> void:
	_safe_rect = safe
	# 两侧为机师留位。即使队友还未连接，中间也留出母舰状态条的位置。
	_side_width = clampf(floorf((safe.size.x - BOSS_BAR_SIZE.x) * 0.5) - EDGE_MARGIN - 8, 192, SIDE_WIDTH)
	var compact := _side_width < 240
	for panel: Control in [_local_pilot, _wingman]:
		panel.custom_minimum_size = Vector2(_side_width, 84.0 if compact else 96.0)
		panel.get_node("Rows/Callsign").add_theme_font_size_override("font_size", 16 if compact else 18)
		panel.get_node("Rows/Readout").add_theme_font_size_override("font_size", 16 if compact else 20)
		panel.size = panel.custom_minimum_size
	var left := safe.position.x + EDGE_MARGIN
	var right := safe.end.x - EDGE_MARGIN - _side_width
	var top := safe.position.y + 12.0
	menu.layout(safe, left + _side_width + 8.0)
	var local_left := _local_peer_id() == 1
	var local_x := left if local_left else right
	var other_x := right if local_left else left
	_local_pilot.position = Vector2(local_x, top)
	_wingman.position = Vector2(other_x, top)
	_graze_label.position = Vector2(local_x, _local_pilot.get_rect().end.y + 3)
	_evolution_label.position.x = local_x
	_evolution_label.size = Vector2(_side_width, 48)
	_controls_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_controls_label.position = Vector2(left, safe.end.y - 38)
	_controls_label.size = Vector2(310, 26)
	_layout_skill_bar()
	_layout_result()
	if not _draft_cards.is_empty():
		_layout_draft_cards()
	_layout_top_rows()

func _layout_result() -> void:
	if not _game_over_panel.visible or not _safe_rect.has_area():
		return
	var content: VBoxContainer = $GameOverPanel/VBox
	content.size = Vector2(768, 0)
	_game_over_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_game_over_panel.size = content.size + Vector2(48, 36)
	var room := (_safe_rect.size - Vector2(32, 32)) / _game_over_panel.size
	_game_over_panel.scale = Vector2.ONE * minf(1.0, minf(room.x, room.y))
	_game_over_panel.position = (_safe_rect.get_center() - _game_over_panel.size * _game_over_panel.scale * .5).round()

func _layout_powerups() -> void:
	# 只在发生遮挡时暂收次要读数，选卡结束自动恢复。
	var y := _graze_label.position.y + (28.0 if _graze_label.visible else 0.0)
	_evolution_label.position.y = y
	if _evolution_label.visible:
		y += _evolution_label.size.y
	var x := _local_pilot.position.x
	if _local_peer_id() != 1:
		x += _side_width - _powerup_display.size.x
	_powerup_display.position = Vector2(x, y + 6.0)
	_powerup_display.visible = not _covered_by_draft(_powerup_display)
	for detail in [_graze_label, _evolution_label]:
		detail.self_modulate.a = 0.0 if _covered_by_draft(detail) else 1.0

func _covered_by_draft(item: Control) -> bool:
	return _draft_panel.visible and item.get_rect().grow(6).intersects(_draft_panel.get_rect())

func _on_score_size_changed() -> void:
	if _safe_rect.has_area():
		_layout_score_rows()

func _layout_score_rows() -> void:
	var on_right := _local_peer_id() == 1
	var touch := _is_touch_platform()
	var y := _safe_rect.position.y + 12.0
	if NetworkManager.is_online():
		y = _wingman.get_rect().end.y + 6.0
	elif _safe_rect.size.y < 420.0:
		# 矮屏的警报和血条可以临时占用积分区上半行。
		for banner: Control in [_boss_status_root, _alert_label]:
			if is_instance_valid(banner) and banner.visible and banner.get_global_rect().end.x > _safe_rect.end.x - EDGE_MARGIN - _side_width:
				y = maxf(y, banner.get_global_rect().end.y + 2.0)
	var edge := _safe_rect.end.x - EDGE_MARGIN if on_right else _safe_rect.position.x + EDGE_MARGIN
	if touch:
		# 有切口时与矩形安全区取交集，圆角余量不会重复叠加。
		var canvas := get_viewport().get_visible_rect()
		y = maxf(y, canvas.position.y + SCORE_CORNER_INSET.y)
		edge = minf(edge, canvas.end.x - SCORE_CORNER_INSET.x) if on_right else maxf(edge, canvas.position.x + SCORE_CORNER_INSET.x)
	# 极长总分需避开居中的母舰条；普通分数始终用大字。
	var room := absf(edge - _safe_rect.get_center().x) - BOSS_BAR_SIZE.x * 0.5 - 8
	var score_size := 24
	var font := _score_label.get_theme_font("font")
	while score_size > 18 and font.get_string_size(_score_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, score_size).x > maxf(room, _side_width):
		score_size -= 1
	if score_size != _score_label.get_theme_font_size("font_size"):
		_score_label.add_theme_font_size_override("font_size", score_size)
	for i in _score_rows.size():
		var label := _score_rows[i]
		var minimum := label.get_combined_minimum_size()
		var width := maxf(_side_width, minimum.x)
		label.size = Vector2(width, minimum.y)
		label.position = Vector2(edge - width if on_right else edge, y)
		label.self_modulate.a = 0.0 if _covered_by_draft(label) else 1.0
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if on_right else HORIZONTAL_ALIGNMENT_LEFT
		if label.visible:
			y += label.size.y + 2.0

func _layout_top_rows() -> void:
	var center := _safe_rect.get_center().x
	var rescue_width := minf(460.0, _safe_rect.size.x - EDGE_MARGIN * 2.0)
	_downed_label.position = Vector2(center - rescue_width * 0.5, menu.trigger.get_rect().end.y + 2)
	_downed_label.size = Vector2(rescue_width, 30)
	if is_instance_valid(_boss_status_root):
		layout_banner(_boss_status_root, BOSS_BAR_SIZE.x)
	if is_instance_valid(_alert_label):
		layout_banner(_alert_label, _alert_label.size.x)
	_position_draft_panel()

## 优先居中。遇到平板或刘海时先挪开菜单，再按可用宽度压缩。
func layout_banner(banner: Control, width: float) -> void:
	var left := menu.trigger.get_rect().end.x + 8.0
	var right := _safe_rect.end.x - EDGE_MARGIN - _side_width - 8.0
	var top := _safe_rect.position.y + 12.0
	if _safe_rect.size.y < 420.0 and not NetworkManager.is_online():
		# 矮屏不能再向下堆一行，否则选卡会压住右手的激光键。
		right = _safe_rect.end.x - EDGE_MARGIN
		if banner == _alert_label:
			width = maxf(1.0, banner.get_combined_minimum_size().x)
			banner.size.x = width
	elif right - left < width * .8:
		left = _safe_rect.position.x + EDGE_MARGIN
		right = _safe_rect.end.x - EDGE_MARGIN
		top = _local_pilot.get_rect().end.y + 6.0
	var span := minf(right - left, width)
	banner.scale = Vector2.ONE * (span / width)
	banner.position = Vector2(clampf(_safe_rect.get_center().x - span * .5, left, right - span), top).round()

func _layout_draft_cards() -> void:
	var compact := not _draft_prompt.is_empty()
	var short_view := not compact and _is_touch_platform() and _safe_rect.size.y < 420.0
	var columns := _draft_cards.size()
	var gap := 8.0 if compact else 12.0
	var width := floorf(minf(232.0 if compact else 300.0,
		(_safe_rect.size.x - EDGE_MARGIN * 2.0 - gap * (columns - 1)) / columns))
	var height := 62.0 if compact else 148.0 if width < 148.0 else 136.0
	if short_view:
		height = 80.0
	var narrow := width < 188.0
	_draft_row.add_theme_constant_override("separation", int(gap))
	_draft_panel.add_theme_constant_override("separation", 3 if compact else 4 if short_view else 8)
	_draft_title.add_theme_font_size_override("font_size", 16 if compact else 17 if short_view else 22)
	_draft_clock.add_theme_font_size_override("font_size", 18 if compact or short_view else 22)
	_draft_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_draft_title.add_theme_color_override("font_outline_color", Color("#0b1324"))
	_draft_title.add_theme_constant_override("outline_size", 4)
	for i in columns:
		var button := _draft_card_buttons[i]
		button.custom_minimum_size = Vector2(width, height)
		var icon := button.get_node("Icon") as Control
		var title := button.get_node("CardName") as Label
		var desc := button.get_node("Description") as Label
		# 识别色只占上沿，保留穿过卡面的弹道。
		var tint := title.get_theme_color("font_color")
		var face := _surface(Color("#0b182ed9" if compact else "#07122580"), Color(tint, 0.68))
		face.border_width_top = 2
		button.add_theme_stylebox_override("normal", face)
		button.add_theme_stylebox_override("hover", _surface(Color("#203651e8" if compact else "#20365190"), Color("#ffcc75")))
		button.add_theme_stylebox_override("pressed", _surface(Color("#2c455de8" if compact else "#2c455d9c"), tint))
		for label in [title, desc]:
			label.add_theme_color_override("font_outline_color", Color("#0b1324"))
			label.add_theme_constant_override("outline_size", 0 if compact else 4)
		icon.position = Vector2(8, 6) if compact else Vector2(12, 5 if short_view else 12)
		icon.size = Vector2(37, 38) if compact else Vector2.ONE * (28 if short_view else 40)
		icon.visible = not narrow
		var title_x := 12.0 if narrow else 50.0 if compact else 60.0
		title.position = Vector2(title_x, 5 if compact else 2 if short_view else 14)
		title.add_theme_font_size_override("font_size", 17 if compact or width < 128.0 else 19 if short_view else 21 if narrow else 26)
		title.size = Vector2(width - title_x - 10.0, 24 if compact else 28 if short_view else 34)
		var desc_x := title_x if compact else 8.0 if short_view else 14.0
		var description_top := 31.0 if compact else 32.0 if short_view else 58.0
		desc.position = Vector2(desc_x, description_top)
		desc.autowrap_mode = TextServer.AUTOWRAP_OFF if compact else TextServer.AUTOWRAP_WORD_SMART
		desc.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS if compact else TextServer.OVERRUN_NO_TRIMMING
		desc.add_theme_font_size_override("font_size", 15 if compact or short_view else 17 if narrow else 20)
		desc.add_theme_constant_override("line_spacing", 0 if short_view else 3)
		desc.size = Vector2(width - desc_x - 12.0, 24 if compact else height - description_top - (2 if short_view else 7))
		button.get_node("Evolution").arrange(desc, width, height, compact, short_view)
	_draft_panel.size = Vector2(width * columns + gap * (columns - 1), 0)
	_position_draft_panel()

func _position_draft_panel() -> void:
	if not _draft_panel.visible:
		_layout_powerups()
		_layout_score_rows()
		return
	_draft_panel.size.y = _draft_panel.get_combined_minimum_size().y
	var top := _safe_rect.position.y + 12.0
	var boss_visible := is_instance_valid(_boss_status_root) and _boss_status_root.visible
	var alert_visible := is_instance_valid(_alert_label) and _alert_label.visible
	if boss_visible:
		top = _boss_status_root.get_global_rect().end.y + 6.0
	elif alert_visible:
		top = _alert_label.get_global_rect().end.y + 6.0
	if _downed_label.visible:
		top = maxf(top, _downed_label.position.y + _downed_label.size.y + 6.0)
	var y := maxf(top, _safe_rect.get_center().y - _draft_panel.size.y * 0.5)
	if not _draft_prompt.is_empty():
		y = maxf(top, _local_pilot.get_rect().end.y + 16.0)
	if _is_touch_platform() and _draft_prompt.is_empty():
		y = maxf(top, minf(y, _skill_bar.position.y - _draft_panel.size.y - 8.0))
	_draft_panel.position = Vector2(_safe_rect.get_center().x - _draft_panel.size.x * 0.5, y)
	_layout_powerups()
	_layout_score_rows()

func _layout_skill_bar() -> void:
	var touch := _is_touch_platform()
	var dock_scale := clampf(minf(_safe_rect.size.x / 680.0, _safe_rect.size.y / 540.0), 0.65, 1.0)
	# 矮屏将圆弧展开，保留按钮直径和可触摸的间距。
	var shallow := touch and _safe_rect.size.y < 420.0
	var origin := Vector2(409, 225) if shallow else TOUCH_GROUP_ORIGIN
	var shallow_offsets := [Vector2(238, 172), Vector2(356, 104), Vector2(108, 112)]
	if shallow:
		dock_scale = minf(dock_scale, _safe_rect.size.x / 825.0)
	var bounds := Vector2.ZERO
	for i in _skill_slots.size():
		var slot := _skill_slots[i]
		var btn: SkillButton = slot.button
		var dash: bool = slot.data.action == "dash"
		if btn.circular != touch:
			btn.set_circular(touch)
			if not touch:
				_style_desktop_skill_button(btn)
		var slot_size := SKILL_SLOT_DESKTOP
		if touch:
			slot_size = Vector2.ONE * (TOUCH_DASH_SIZE if dash else TOUCH_SKILL_SIZE) * dock_scale
			var offset: Vector2 = shallow_offsets[i] if shallow else slot.data.touch_offset
			btn.position = (origin - offset) * dock_scale - slot_size * 0.5
		else:
			btn.position = Vector2(i * (slot_size.x + 8), 0)
		btn.custom_minimum_size = slot_size
		btn.size = slot_size
		bounds = bounds.max(btn.position + slot_size)
		slot.key.visible = not touch
		slot.cd_label.visible = not (touch and dash)
		var icon_size := (64.0 if dash else 56.0) * dock_scale if touch else 48.0
		slot.icon.size = Vector2.ONE * icon_size
		slot.icon.position = (slot_size - slot.icon.size) * 0.5 - Vector2(0, 11 * dock_scale) if touch else Vector2(30, 4)
		slot.name.add_theme_font_size_override("font_size", maxi(14, roundi(19 * dock_scale)) if touch else 19)
		slot.name.position = Vector2(0, slot_size.y - 36 * dock_scale if touch else 48)
		slot.name.size = Vector2(slot_size.x, 26 * dock_scale if touch else 25)
		# 手机上冷却数字压在图标中央，名称始终可读。
		slot.cd_label.add_theme_font_size_override("font_size", roundi(26 * dock_scale) if touch else 16)
		slot.cd_label.add_theme_constant_override("outline_size", 5 if touch else 2)
		slot.cd_label.position = Vector2(0, slot_size.y * 0.5 - 28 * dock_scale if touch else 74)
		slot.cd_label.size = Vector2(slot_size.x, 34 * dock_scale if touch else 22)
		slot.progress.position = Vector2(4, slot_size.y - 3)
	_skill_bar.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_skill_bar.size = bounds
	var inset := Vector2.ONE * EDGE_MARGIN
	if touch:
		inset = TOUCH_SKILL_INSET * dock_scale
		# 矮画布把整组下移，为选卡留足纵向空间。
		inset.y = lerpf(22.0, inset.y, smoothstep(380.0, 500.0, _safe_rect.size.y))
	_skill_bar.position = _safe_rect.end - _skill_bar.size - inset

func _get_design_canvas_size() -> Vector2:
	return get_viewport().get_visible_rect().size

func _on_skill_slot_pressed(data: Dictionary) -> void:
	_request_player_action(data.action)

func _on_skill_slot_touch(event: InputEvent, button: SkillButton, data: Dictionary) -> void:
	if not _accept_touch_press(event, button):
		return
	if not button.circular:
		_on_skill_slot_pressed(data)
		return
	var player := _resolve_local_player()
	if not player or not GameState.game_running or player.trial_draft_movement_only:
		return
	button.flash_press()
	if data.action == "dash":
		player.request_touch_dash()
	else:
		player.request_action(data.action)

func _on_cast_rejected(action: String) -> void:
	_rejected_action = action
	_rejected_until = Time.get_ticks_msec() + 550

func _update_cooldowns() -> void:
	var touch := _is_touch_platform()
	for slot in _skill_slots:
		var cd := 0.0
		var cd_max := 0.0
		var action: String = slot.data.action
		match action:
			"skill":
				cd = GameState.get_skill_cooldown()
				cd_max = GameState.SKILL_COOLDOWN_MAX
			"laser":
				cd = GameState.get_laser_cooldown()
				cd_max = GameState.get_laser_cooldown_max()
			"dash":
				var pl := _resolve_local_player()
				if pl and pl.has_method("get_dash_cooldown_ratio"):
					cd_max = preload("res://scripts/player/motion_controller.gd").DASH_COOLDOWN
					cd = float(pl.get_dash_cooldown_ratio()) * cd_max
		var progress: float = clampf(1.0 - cd / cd_max, 0.0, 1.0) if cd_max > 0.0 else 1.0
		var pending := GameState.is_cast_pending(action)
		var rejected := _rejected_action == action and Time.get_ticks_msec() < _rejected_until
		var ready := cd <= 0.0 and not pending and not rejected
		slot.progress.visible = not touch
		slot.icon.modulate = Color.WHITE if ready else Color("#8794a6")
		if touch:
			slot.button.update_touch_state(0.0 if pending else progress, ready, rejected)
			slot.cd_label.text = "×" if rejected else "…" if pending else str(ceili(cd)) if cd > 0.0 else ""
		else:
			slot.progress.size = Vector2((slot.button.size.x - 8.0) * progress, 2.0)
			slot.cd_label.text = "未释放" if rejected else "确认中" if pending else "就绪" if ready else "%.1fs" % (ceilf(cd * 10.0) / 10.0)
			slot.cd_label.add_theme_color_override("font_color", Palette.DASH_READY if ready else Color("#abb7c5"))

## 点技能时仍可用方向键走位。只有玩家按 Esc 才切回鼠标驾驶。
func _request_player_action(action: String) -> void:
	var player := _resolve_local_player()
	if player and player.has_method("request_action"):
		player.request_action(action)
	elif player and player.has_node("ActionRouter"):
		var router := player.get_node("ActionRouter")
		if router and router.has_method("request_action"):
			router.request_action(action)

func _resolve_local_player() -> Node:
	var players := get_tree().get_nodes_in_group("player")
	for p in players:
		if not is_instance_valid(p):
			continue
		if not NetworkManager.is_online():
			return p
		if p.has_method("get") and multiplayer.has_multiplayer_peer() and multiplayer.multiplayer_peer != null:
			var maybe_peer: Variant = p.get("peer_id")
			if typeof(maybe_peer) == TYPE_INT and int(maybe_peer) == NetworkManager.local_player_id():
				return p
		if p.has_method("is_multiplayer_authority") and p.is_multiplayer_authority():
			return p
	return null

## ── 信号响应 ────────────────────────────────────────────────

func _on_score_changed(new_score: int) -> void:
	_update_score(new_score)

func _on_level_changed(new_level: int) -> void:
	_update_level(new_level)

func _on_player_scores_changed(scores: Dictionary, total_score: int) -> void:
	_update_player_scores(scores, total_score)

func _on_game_over(final_score: int, final_level: int) -> void:
	if _game_over_panel.visible or menu.departing or get_parent()._fallback_in_progress:
		return
	menu.close()
	menu.trigger.hide()
	_skill_bar.hide()
	_game_over_panel.visible = true
	hide_boss_status()
	if is_instance_valid(_alert_label):
		_alert_label.hide()
	_draft_panel.hide()
	_update_platform_hints()
	_final_score_label.text = "得分  %d" % final_score
	_final_level_label.text = "等级  %d" % final_level
	var jobs := get_parent().get_node_or_null("StarJobs")
	_outpost_button.visible = jobs != null and not NetworkManager.is_online()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if jobs and (jobs.clears or jobs.completed):
		_final_level_label.text += "  ·  过关 %d  ·  委托 %d" % [jobs.clears, jobs.completed]
		_final_level_label.text += "\n" + jobs.cargo_summary()
	var ranked := GameState.normal_growth_enabled
	$GameOverPanel/VBox/LeaderboardDivider.visible = ranked
	$GameOverPanel/VBox/LeaderboardTitle.visible = ranked
	_perm_leaderboard_entries.visible = ranked
	if ranked:
		var rank := Leaderboard.add_entry(final_score, final_level, GameState.get_all_player_scores())
		var result := "本局第 %d 名" % rank if rank > 0 else "本局未进入前 10 名"
		$GameOverPanel/VBox/LeaderboardTitle.text = "历史总分前 10 名    ·    " + result
		_perm_leaderboard_entries.refresh(rank)
	_layout_result()

func keep_local_results() -> void:
	menu.take_system_back()
	_update_platform_hints()
	_outpost_button.visible = get_parent().has_node("StarJobs")
	_layout_result()

func _return_to_outpost() -> void:
	if menu.departing or _outpost_button.disabled or not _outpost_button.is_visible_in_tree() or NetworkManager.is_online():
		return
	_restart_button.disabled = true
	_outpost_button.disabled = true
	_home_button.disabled = true
	await get_tree().process_frame
	if not is_inside_tree():
		return
	var error := get_tree().change_scene_to_file("res://scenes/ui/outpost.tscn")
	if error != OK:
		_restart_button.disabled = false
		_outpost_button.disabled = false
		_home_button.disabled = false
		push_error("无法返回哨所 %s" % error_string(error))

func _on_powerup_collected(_type: String) -> void:
	_refresh_powerup_display_if_needed()

func _refresh_powerup_display_if_needed() -> void:
	var spread_level := GameState.get_shoot_level()
	var speed_level := GameState.get_shoot_speed_level()
	var power_level := GameState.get_bullet_power_level()
	var extra_bullet_count := GameState.get_extra_bullet_count()
	var extra_damage_bonus := GameState.get_extra_damage_bonus()
	var laser_cd_bonus := GameState.get_laser_cd_bonus()
	var move_speed_bonus := GameState.get_move_speed_bonus()
	if spread_level == _cached_spread_level \
	and speed_level == _cached_speed_level \
	and power_level == _cached_power_level \
	and extra_bullet_count == _cached_extra_bullet_count \
	and extra_damage_bonus == _cached_extra_damage_bonus \
	and is_equal_approx(laser_cd_bonus, _cached_laser_cd_bonus) \
	and is_equal_approx(move_speed_bonus, _cached_move_speed_bonus):
		return
	_update_powerup_display()

## ── 显示更新 ────────────────────────────────────────────────

func _update_score(score: int) -> void:
	if GameState.flight.is_escort():
		_score_label.text = "航线 " + GameState.flight.number
	elif GameState.flight.is_trial():
		_score_label.text = "航线 %s · %d 分" % [GameState.flight.number, score]
	else:
		_score_label.text = "总分 %d" % score
	_cached_score = score

func _refresh_score_if_needed() -> void:
	var current_score: int = GameState.score
	var current_scores_signature: String = str(GameState.get_all_player_scores())
	if current_score != _cached_score:
		_update_score(current_score)
	if current_scores_signature != _cached_player_scores_signature:
		_cached_player_scores_signature = current_scores_signature
		_update_player_scores(GameState.get_all_player_scores(), current_score)

func _update_level(level: int) -> void:
	_level_label.text = "等级 %d · 击杀 %d/%d" % [level, GameState.kills, GameState.kills_for_next_level]


## 关卡乐句读数：当前拍名 + 章节号 + 本拍进度。
##
## 这行字存在的唯一理由是**让玩家知道自己在哪一拍**——
## 弹幕射击的乐趣来自"熬过浪峰、等来退潮"的预期感，
## 而预期感需要一个可见的进度来源。它是纯显示，不参与任何战斗逻辑。
func set_wave_phase(text: String, color: Color) -> void:
	if _phase_label == null:
		return
	_phase_label.text = text
	_phase_label.add_theme_color_override("font_color", color)

func _update_player_scores(scores: Dictionary, total_score: int) -> void:
	if _player_scores_label == null:
		return
	var rows: Array[String] = []
	var keys: Array = scores.keys()
	keys.sort()
	for key in keys:
		if not String(key).is_valid_int():
			continue
		var pid: int = int(String(key))
		rows.append("%s: %d" % [_peer_label(pid), int(scores[key])])
	if rows.is_empty():
		_player_scores_label.text = "P1: 0  |  P2: 0"
	else:
		_player_scores_label.text = "  |  ".join(rows)
	_player_scores_label.visible = NetworkManager.is_online() and not GameState.flight.is_escort()
	_update_score(total_score)
	_cached_player_scores_signature = str(scores)

func _peer_label(peer_id: int) -> String:
	## ENet 的 Client peer_id 不保证固定为 2；本项目限制 1 个 Client，
	## 因此 UI 层按角色槽位显示：Host=P1，唯一 Client=P2。
	if peer_id == 1:
		return "P1"
	return "P2"

func _update_pilots() -> void:
	_update_pilot(_local_pilot, _local_peer_id(), "本机")
	var peers := NetworkManager.connected_peers
	_wingman.visible = NetworkManager.is_online() and not peers.is_empty()
	if _wingman.visible:
		_update_pilot(_wingman, NetworkManager.slot_for_peer(peers[0]), "队友")

func _update_pilot(panel: Control, peer_id: int, role: String) -> void:
	var tint := Palette.CARD_STYLE if peer_id == 1 else Color("#cfb7ff")
	var callsign: Label = panel.get_node("Rows/Callsign")
	callsign.text = ("P1 ━ " if peer_id == 1 else "P2 ═ ") + role
	callsign.modulate = tint
	var readout: Label = panel.get_node("Rows/Readout")
	var hull: ProgressBar = panel.get_node("Rows/Hull")
	var shield: ProgressBar = panel.get_node("Rows/Shield")
	hull.max_value = GameState.get_max_health(peer_id)
	hull.value = GameState.get_current_health(peer_id)
	shield.max_value = GameState.get_shield_max_hp(peer_id)
	shield.value = GameState.get_shield_layers(peer_id)
	shield.modulate = tint
	readout.text = "机体 %d/%d  护盾 %d/%d" % [hull.value, hull.max_value, shield.value, shield.max_value]

func _update_powerup_display(reset_bonus := false) -> void:
	# 选卡期间也可以拾取掉落。保留触控按钮，只更新实际能拿到的增量。
	if _draft_panel.visible and not _draft_cards.is_empty():
		_populate_draft(_draft_cards)
		_layout_draft_cards()
	var prev_spread_level := _cached_spread_level
	var prev_speed_level := _cached_speed_level
	var prev_power_level := _cached_power_level
	var prev_extra_bullet_count := _cached_extra_bullet_count
	var prev_extra_damage_bonus := _cached_extra_damage_bonus
	var prev_laser_cd_bonus := _cached_laser_cd_bonus
	var prev_move_speed_bonus := _cached_move_speed_bonus

	_cached_spread_level = GameState.get_shoot_level()
	_cached_speed_level = GameState.get_shoot_speed_level()
	_cached_power_level = GameState.get_bullet_power_level()
	_cached_extra_bullet_count = GameState.get_extra_bullet_count()
	_cached_extra_damage_bonus = GameState.get_extra_damage_bonus()
	_cached_laser_cd_bonus = GameState.get_laser_cd_bonus()
	_cached_move_speed_bonus = GameState.get_move_speed_bonus()

	_update_power_bar("扩散", _cached_spread_level, prev_spread_level, GameState.SPREAD_CAP, Color("#94e6c5"), Color("#349c86"))
	_update_power_bar("射速", _cached_speed_level, prev_speed_level, GameState.RATE_CAP, Color("#98d3ff"), Color("#438fc4"))
	_update_power_bar("威力", _cached_power_level, prev_power_level, GameState.POWER_CAP, Color("#ffce81"), Color("#d99142"))

	var bonus_changed := (prev_extra_bullet_count != _cached_extra_bullet_count
		or prev_extra_damage_bonus != _cached_extra_damage_bonus
		or not is_equal_approx(prev_laser_cd_bonus, _cached_laser_cd_bonus)
		or not is_equal_approx(prev_move_speed_bonus, _cached_move_speed_bonus))
	if bonus_changed or reset_bonus:
		for child in _powerup_display.get_children():
			if child.has_meta("boss_bonus_row"):
				child.queue_free()
		_render_boss_bonus_section()
		if bonus_changed and not first_boss_bonus_presentation:
			_pulse_powerup_bonus_lines()


# 三条常驻火力条原位刷新，连续拾取时不打断其他行尚未结束的增长动画。
func _update_power_bar(title: String, level: int, previous: int, cap: int, tint: Color, bar_color: Color) -> void:
	if level == previous:
		return
	var width := int(POWERUP_BAR_WIDTH * float(level) / cap)
	var text := "%d/%d" % [level, cap]
	if not _power_bars.has(title):
		_power_bars[title] = _add_powerup_bar(title, tint, bar_color, width, text)
	var row := _power_bars[title]
	row.visible = level > 0
	row.fill.size.x = clampi(width, 0, POWERUP_BAR_WIDTH)
	row.value.text = text
	if previous >= 0:
		var from := int(POWERUP_BAR_WIDTH * float(previous) / cap)
		_animate_powerup_row(row, row.background, row.fill, row.value, from, width, POWERUP_BAR_HEIGHT, bar_color)


func _render_boss_bonus_section() -> void:
	var has_bullet := _cached_extra_bullet_count > 0
	var has_damage := _cached_extra_damage_bonus > 0
	var has_laser := _cached_laser_cd_bonus > 0.0
	var has_speed := _cached_move_speed_bonus > 0.0
	if not has_bullet and not has_damage and not has_laser and not has_speed:
		return
	_add_boss_bonus_group_header()
	if has_bullet:
		_add_boss_bonus_bar("bullet_count", "弹幕", float(_cached_extra_bullet_count), BOSS_BONUS_BULLET_COUNT_MAX, "+%d/%d" % [_cached_extra_bullet_count, int(BOSS_BONUS_BULLET_COUNT_MAX)], Color(1.0, 0.78, 0.28), Color(1.0, 0.58, 0.16))
	if has_damage:
		_add_boss_bonus_bar("damage", "火力", float(_cached_extra_damage_bonus), BOSS_BONUS_DAMAGE_MAX, "+%d/%d" % [_cached_extra_damage_bonus, int(BOSS_BONUS_DAMAGE_MAX)], Color(1.0, 0.58, 0.32), Color(1.0, 0.35, 0.18))
	if has_laser:
		_add_boss_bonus_bar("laser_cd", "激光", _cached_laser_cd_bonus, BOSS_BONUS_LASER_CD_MAX, "-%.1f/%.1fs" % [_cached_laser_cd_bonus, BOSS_BONUS_LASER_CD_MAX], Color(0.58, 0.86, 1.0), Color(0.25, 0.72, 1.0))
	if has_speed:
		_add_boss_bonus_bar("speed", "移速", _cached_move_speed_bonus, BOSS_BONUS_MOVE_SPEED_MAX, "+%d/%d%%" % [int(round(_cached_move_speed_bonus * 100.0)), int(BOSS_BONUS_MOVE_SPEED_MAX * 100.0)], Color(0.7, 1.0, 0.58), Color(0.32, 0.88, 0.38))

func _add_boss_bonus_bar(reward_type: String, name: String, value: float, max_value: float, value_text: String, name_color: Color, bar_color: Color) -> void:
	var fill_w := int(POWERUP_BAR_WIDTH * clampf(value / max(max_value, 0.001), 0.0, 1.0))
	_add_powerup_bar(name, name_color, bar_color, fill_w, value_text, reward_type)

func _add_boss_bonus_group_header() -> void:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 3)
	spacer.set_meta("boss_bonus_row", true)
	_powerup_display.add_child(spacer)
	var title := Label.new()
	title.text = "Boss强化"
	title.add_theme_color_override("font_color", Color(1.0, 0.74, 0.28, 0.98))
	title.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.88))
	title.add_theme_constant_override("shadow_outline_size", 1)
	title.add_theme_font_size_override("font_size", 17)
	title.set_meta("boss_bonus_row", true)
	title.set_meta("boss_bonus_label", true)
	_powerup_display.add_child(title)

func _add_powerup_bar(name: String, name_color: Color, bar_color: Color, fill_w: int, value_text: String, reward_type: String = "") -> PowerBar:
	var is_boss_bonus := not reward_type.is_empty()
	var row := PowerBar.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	if is_boss_bonus:
		row.set_meta("boss_bonus_row", true)
		row.set_meta("boss_reward_type", reward_type)
	_powerup_display.add_child(row)

	var name_lbl := Label.new()
	name_lbl.text = name + "  "
	name_lbl.add_theme_color_override("font_color", name_color)
	name_lbl.add_theme_font_size_override("font_size", 17)
	name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if is_boss_bonus:
		name_lbl.set_meta("boss_bonus_label", true)
	row.add_child(name_lbl)

	var bg := row.background
	bg.custom_minimum_size = Vector2(POWERUP_BAR_WIDTH, POWERUP_BAR_HEIGHT)
	bg.size = Vector2(POWERUP_BAR_WIDTH, POWERUP_BAR_HEIGHT)
	bg.color = Color("#182741d6")
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(bg)

	var fill := row.fill
	fill.size = Vector2(clampi(fill_w, 0, POWERUP_BAR_WIDTH), POWERUP_BAR_HEIGHT)
	fill.color = bar_color
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if is_boss_bonus:
		fill.set_meta("boss_bonus_fill", true)
	bg.add_child(fill)

	var val_lbl := row.value
	val_lbl.size = Vector2(POWERUP_BAR_WIDTH, POWERUP_BAR_HEIGHT)
	val_lbl.text = value_text
	val_lbl.add_theme_color_override("font_color", Color(1, 1, 1, 0.95))
	val_lbl.add_theme_font_size_override("font_size", 16)
	val_lbl.add_theme_color_override("font_outline_color", Color("#0b1428"))
	val_lbl.add_theme_constant_override("outline_size", 2)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	val_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	val_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if is_boss_bonus:
		val_lbl.set_meta("boss_bonus_label", true)
	bg.add_child(val_lbl)
	return row

func _animate_powerup_row(row: Control, bg: ColorRect, fill: ColorRect, val_lbl: Label, prev_fill_w: int, fill_w: int, bar_h: int, bar_color: Color) -> void:
	row.scale = Vector2(0.98, 0.98)
	row.modulate = Color(1, 1, 1, 0.85)
	fill.modulate = Color(1.35, 1.35, 1.35, 1.0)
	val_lbl.modulate = Color(1, 1, 1, 0.75)
	var row_tween := create_tween().set_parallel(true)
	row_tween.tween_property(row, "scale", Vector2(1, 1), 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	row_tween.tween_property(row, "modulate", Color(1, 1, 1, 1), 0.18)
	var fill_tween := create_tween().set_parallel(true)
	fill_tween.tween_property(fill, "modulate", Color(1, 1, 1, 1), 0.20)
	fill_tween.tween_property(val_lbl, "modulate", Color(1, 1, 1, 1), 0.20)
	if fill_w > prev_fill_w:
		var trail := ColorRect.new()
		trail.mouse_filter = Control.MOUSE_FILTER_IGNORE
		trail.z_index = 3
		trail.color = Color(1.0, 1.0, 1.0, 0.9)
		trail.position = Vector2(max(prev_fill_w - 4, 0), 0)
		trail.size = Vector2(14.0, float(bar_h))
		bg.add_child(trail)
		var trail_tween := create_tween().set_parallel(true)
		trail_tween.tween_property(trail, "position:x", max(fill_w - 10, 0), 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		trail_tween.tween_property(trail, "modulate:a", 0.0, 0.22)
		trail_tween.tween_callback(trail.queue_free)
	else:
		var edge_flash := ColorRect.new()
		edge_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
		edge_flash.z_index = 3
		edge_flash.color = Color(bar_color.r, bar_color.g, bar_color.b, 0.55)
		edge_flash.position = Vector2(max(fill_w - 12, 0), 0)
		edge_flash.size = Vector2(12.0, float(bar_h))
		bg.add_child(edge_flash)
		var flash_tween := create_tween()
		flash_tween.tween_property(edge_flash, "modulate:a", 0.0, 0.16)
		flash_tween.tween_callback(edge_flash.queue_free)

func _pulse_powerup_bonus_lines(reward_type := "") -> void:
	for child in _powerup_display.get_children():
		if not child.is_queued_for_deletion() and (reward_type.is_empty() or child.get_meta("boss_reward_type", "") == reward_type):
			_pulse_boss_bonus_node(child, not reward_type.is_empty())

func _pulse_boss_bonus_node(node: Node, first_reward: bool) -> void:
	if node is Label and bool(node.get_meta("boss_bonus_label", false)):
		var lbl := node as Label
		lbl.scale = Vector2(0.98, 0.98)
		lbl.modulate = Color(1.25, 1.20, 1.10) if first_reward else Color(1.0, 0.95, 0.65, 0.75)
		var tween := create_tween().set_parallel(true)
		tween.tween_property(lbl, "scale", Vector2(1, 1), 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_property(lbl, "modulate", Color.WHITE if first_reward else Color(1.0, 0.85, 0.4, 0.98), 0.18)
	if node is ColorRect and bool(node.get_meta("boss_bonus_fill", false)):
		var rect := node as ColorRect
		rect.modulate = Color(1.35, 1.35, 1.15, 1.0)
		var fill_tween := create_tween()
		fill_tween.tween_property(rect, "modulate", Color(1, 1, 1, 1), 0.22)
	for child in node.get_children():
		_pulse_boss_bonus_node(child, first_reward)

func _setup_damage_flash() -> void:
	_damage_flash = ColorRect.new()
	_damage_flash.color = Color(1.0, 0.0, 0.0, 0.0)
	_damage_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_damage_flash.z_index = 200
	add_child(_damage_flash)
	_damage_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if NetworkManager.is_online():
		## 多人下 GameState.health 是全局共享；避免队友受击触发本地红屏误闪。
		return
	var old_health: int = GameState.get_current_health()
	GameState.health_changed.connect(func(_cur: int, _max: int):
		var new_health: int = GameState.get_current_health()
		if new_health < old_health:
			if _damage_flash and is_instance_valid(_damage_flash):
				var tween := create_tween()
				tween.tween_property(_damage_flash, "color", Color(1.0, 0.0, 0.0, 0.18), 0.05)
				tween.tween_property(_damage_flash, "color", Color(1.0, 0.0, 0.0, 0.0), 0.25)
				tween.tween_callback(func(): _damage_flash.color = Color(1.0, 0.0, 0.0, 0.0))
		old_health = new_health
	)

func _set_control_ignore_input(root: Control) -> void:
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in root.get_children():
		_set_control_ignore_input(child)

func _update_platform_hints() -> void:
	var can_restart := not NetworkManager.is_online() or multiplayer.is_server()
	_restart_button.disabled = not can_restart
	if _is_touch_platform():
		_controls_label.hide()
		_restart_button.text = "重新开始" if can_restart else "等待房主重新开始"
	else:
		_restart_button.text = "重新开始 · R" if can_restart else "等待房主重新开始"
		_controls_label.show()
		update_mouse_hint()

func update_mouse_hint() -> void:
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	_controls_label.text = "方向键移动    P 菜单    Esc " + ("释放鼠标" if captured else "启用鼠标")

func _on_restart_touch(event: InputEvent) -> void:
	if _accept_touch_press(event, _restart_button) and not _restart_button.disabled:
		get_parent().call_deferred("_restart")

func _update_fps(delta: float) -> void:
	if not _fps_label.visible:
		return
	_fps_accum += delta
	if _fps_accum < 0.2:
		return
	_fps_accum = 0.0
	var fps: int = int(Engine.get_frames_per_second())
	if fps <= 0 and delta > 0.0:
		fps = int(round(1.0 / max(delta, 0.0001)))
	_fps_label.text = "FPS: %d" % fps

## 新增技能：追加到 _skill_data 并重建技能条
func add_skill(data: Dictionary) -> void:
	_skill_data.append(data)
	_create_skill_slot(data)
	_layout_skill_bar()

func show_boss_bonus_attribute_feedback(reward_type := "", laser_upgrade_usable := false) -> void:
	if reward_type.is_empty():
		_update_powerup_display()
	else:
		_refresh_powerup_display_if_needed()
	_pulse_powerup_bonus_lines(reward_type)
	if laser_upgrade_usable:
		_first_boss_laser_pending = true

func _on_first_boss_reward_laser_used(slot: int) -> void:
	if not _first_boss_laser_pending or slot != _local_peer_id():
		return
	_first_boss_laser_pending = false
	for skill in _skill_slots:
		if skill.data.action != "laser":
			continue
		_first_boss_laser_icon = skill.icon
		_first_boss_laser_icon.pivot_offset = _first_boss_laser_icon.size * 0.5
		_first_boss_laser_icon.scale = Vector2.ONE * 1.16
		_first_boss_laser_tween = create_tween()
		_first_boss_laser_tween.tween_property(_first_boss_laser_icon, "scale", Vector2.ONE, 0.23)
		_first_boss_laser_tween.finished.connect(func(): _first_boss_laser_tween = null)
		break

func clear_first_boss_reward_flash() -> void:
	if first_boss_bonus_presentation:
		_update_powerup_display(true)
	if _first_boss_laser_tween:
		_first_boss_laser_tween.kill()
		_first_boss_laser_tween = null
		_first_boss_laser_icon.scale = Vector2.ONE

func show_first_boss_warning() -> void:
	var color := Color("#ffbc70")
	show_center_banner("首领接近", 1.55, color, 192.0)

	var frame := Panel.new()
	frame.name = "BossWarningFrame"
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.z_index = -1
	var outline := StyleBoxFlat.new()
	outline.draw_center = false
	outline.set_border_width_all(5)
	outline.set_corner_radius_all(14)
	outline.border_color = color
	frame.add_theme_stylebox_override("panel", outline)
	add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.offset_left = 8.0
	frame.offset_top = 8.0
	frame.offset_right = -8.0
	frame.offset_bottom = -8.0
	frame.modulate.a = 0.0

	var pulse := frame.create_tween()
	pulse.tween_property(frame, "modulate:a", 0.62, 0.16)
	pulse.tween_property(frame, "modulate:a", 0.13, 0.25)
	pulse.tween_property(frame, "modulate:a", 0.49, 0.18)
	pulse.tween_property(frame, "modulate:a", 0.0, 0.48)
	pulse.tween_callback(frame.queue_free)
	SFX.play_boss_approach()

func show_center_banner(text: String, hold: float = 2.0, color: Color = Color(1.0, 0.3, 0.2, 1.0),
		width: float = BOSS_BAR_SIZE.x) -> void:
	if is_instance_valid(_boss_status_root) and _boss_status_root.visible:
		return
	if not is_instance_valid(_alert_label):
		_alert_label = _label(26, Vector2.ZERO, BOSS_BAR_SIZE, HORIZONTAL_ALIGNMENT_CENTER)
		_alert_label.add_theme_color_override("font_shadow_color", Color("#050b18"))
		_alert_label.add_theme_constant_override("shadow_outline_size", 2)
		add_child(_alert_label)
	if _alert_tween:
		_alert_tween.kill()
	_alert_label.text = text
	_alert_label.size.x = width
	_alert_label.add_theme_color_override("font_color", color)
	_alert_label.modulate.a = 0.0
	_alert_label.show()
	_layout_top_rows()
	_alert_tween = create_tween()
	_alert_tween.tween_property(_alert_label, "modulate:a", 1.0, 0.18)
	_alert_tween.tween_interval(maxf(hold, 0.2))
	_alert_tween.tween_property(_alert_label, "modulate:a", 0.0, 0.28)
	_alert_tween.tween_callback(func():
		_alert_label.hide()
		_layout_top_rows())

func show_boss_status(current: float, maximum: float, shield: float, max_shield: float,
		phase_name: String, attack_window: String, recharging: bool, first_ordinary: bool) -> void:
	_ensure_boss_status_ui()
	if not _boss_status_root.visible:
		_boss_status_root.show()
		if is_instance_valid(_alert_label):
			_alert_label.hide()
		_layout_top_rows()
	var ratio := clampf(current / maxf(maximum, 1.0), 0.0, 1.0)
	_boss_status_fill.size.x = (BOSS_BAR_SIZE.x - 20.0) * ratio
	var shield_ratio := clampf(shield / maxf(max_shield, 1.0), 0.0, 1.0)
	_boss_shield_fill.size.x = (BOSS_BAR_SIZE.x - 20.0) * shield_ratio
	_boss_status_label.text = "裂隙母舰  %d%%  ·  %s" % [roundi(ratio * 100), phase_name]
	var status := "可攻击"
	if current <= 0.0:
		status = "本体已击毁"
	elif shield > 0.0:
		_boss_shield_release_left = 0.0
		status = "护盾 %d%%" % maxi(1, roundi(shield_ratio * 100))
	elif first_ordinary:
		status = ""
	elif recharging:
		status = "即将回盾"
	elif _boss_shield_release_left > 0.0:
		status = "破盾 · 可攻击"
	var separate_attack := first_ordinary and not attack_window.is_empty()
	if _boss_attack_label.visible != separate_attack:
		_boss_attack_label.visible = separate_attack
		_boss_status_phase.position.x = 385.0 if separate_attack else 255.0
		_boss_status_phase.size.x = 125.0 if separate_attack else 255.0
	_boss_attack_label.text = attack_window if separate_attack else ""
	_boss_status_phase.text = status if first_ordinary or attack_window.is_empty() else status + " · " + attack_window
	_boss_status_phase.add_theme_color_override("font_color", Color("#c3d6e2") if shield > 0.0 or recharging else Palette.CARD_STYLE)

func show_boss_shield_released() -> void:
	_boss_shield_release_left = 0.55

func hide_boss_status() -> void:
	_boss_shield_release_left = 0.0
	if is_instance_valid(_boss_status_root) and _boss_status_root.visible:
		_boss_status_root.hide()
		_layout_top_rows()

func _ensure_boss_status_ui() -> void:
	if is_instance_valid(_boss_status_root):
		return
	var panel := Panel.new()
	panel.size = BOSS_BAR_SIZE
	panel.add_theme_stylebox_override("panel", _surface(Color("#131c2bdc"), Color("#795763")))
	add_child(panel)
	_boss_status_root = panel
	panel.hide()
	_boss_status_fill = _add_boss_track(panel, 32.0, Color("#e1827f"))
	_boss_shield_fill = _add_boss_track(panel, 41.0, Color("#73bbdd"))
	_boss_status_label = _label(19, Vector2(10, 1), Vector2(240, 29))
	panel.add_child(_boss_status_label)
	_boss_attack_label = _label(18, Vector2(255, 1), Vector2(126, 29), HORIZONTAL_ALIGNMENT_CENTER)
	_boss_attack_label.add_theme_color_override("font_color", Color("#ffbc70"))
	panel.add_child(_boss_attack_label)
	_boss_attack_label.hide()
	_boss_status_phase = _label(18, Vector2(255, 1), Vector2(255, 29), HORIZONTAL_ALIGNMENT_RIGHT)
	panel.add_child(_boss_status_phase)
	_set_control_ignore_input(panel)

func _add_boss_track(panel: Control, y: float, color: Color) -> ColorRect:
	var track := ColorRect.new()
	track.position = Vector2(10.0, y)
	track.size = Vector2(BOSS_BAR_SIZE.x - 20.0, 7.0)
	track.color = Color("#313747")
	panel.add_child(track)
	var fill := ColorRect.new()
	fill.size = track.size
	fill.color = color
	track.add_child(fill)
	return fill

func _surface(color: Color, border := Color.TRANSPARENT) -> StyleBoxFlat:
	var surface := StyleBoxFlat.new()
	surface.bg_color = color
	surface.border_color = border
	if border.a > 0.0:
		surface.set_border_width_all(1)
		surface.corner_radius_top_right = 9
		surface.corner_radius_bottom_left = 9
		surface.corner_detail = 1
	return surface

func _label(font_size: int, at: Vector2, extent: Vector2, alignment := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label := Label.new()
	label.position = at
	label.size = extent
	label.horizontal_alignment = alignment
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	return label

func show_lan_wait() -> Label:
	var banner := _label(26, Vector2.ZERO, Vector2(420, 56), HORIZONTAL_ALIGNMENT_CENTER)
	banner.process_mode = Node.PROCESS_MODE_ALWAYS
	banner.add_theme_color_override("font_shadow_color", Color.BLACK)
	banner.add_theme_constant_override("shadow_outline_size", 8)
	add_child(banner)
	banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	return banner

func show_pickup_toast(powerup_type: String, world_pos: Vector2, reward: String) -> void:
	var toast := Label.new()
	toast.text = _pickup_text(reward) if not reward.is_empty() else ("核心已拾取" if powerup_type == "core" else "已拾取")
	toast.add_theme_font_size_override("font_size", 18)
	toast.add_theme_color_override("font_color", Color(1.0, 0.95, 0.85, 1.0))
	toast.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.88))
	toast.add_theme_constant_override("shadow_outline_size", 2)
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	toast.size = Vector2(160.0, 30.0)
	var field_parent := get_parent() as Node2D
	var camera := get_viewport().get_canvas_transform()
	var anchor := camera * world_pos
	var area := _safe_rect.grow(-14.0)
	var at := anchor + Vector2(-toast.size.x * 0.5, -36.0)
	var basis := get_final_transform()
	var parent: Node = self
	if powerup_type == "core":
		# 世界标签需要同时框在安全区和渲染裁剪区内，文字字号按本地画布。
		if NetworkManager.is_online():
			var field := Rect2(camera.origin, camera.basis_xform(NetworkManager.battle_size(field_parent)))
			area = area.intersection(field.grow(-4.0))
		var gap := 34.0
		var room_right := anchor.x + gap + toast.size.x <= area.end.x
		at = anchor + Vector2(gap if room_right else -gap - toast.size.x,
			-22.0 if anchor.y >= area.position.y + 42.0 else 22.0)
		toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if room_right else HORIZONTAL_ALIGNMENT_RIGHT
		toast.z_index = -1
		basis = field_parent.get_global_transform_with_canvas()
		parent = field_parent
	var rise := 20.0
	at = at.clamp(area.position + Vector2(0.0, rise), (area.end - toast.size).max(area.position + Vector2(0.0, rise)))
	# 右下角靠边拾取时，技能按钮处于文字前面。把整段上浮轨迹放到按钮上方。
	var skills := _skill_bar.get_global_rect().grow(14.0)
	var toast_path := Rect2(at - Vector2(0.0, rise), toast.size + Vector2(0.0, rise))
	if _skill_bar.is_visible_in_tree() and toast_path.intersects(skills):
		at.y = maxf(area.position.y + rise, skills.position.y - toast.size.y)
	toast.position = basis.affine_inverse() * at
	toast.scale = Vector2.ONE / basis.get_scale()
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(toast)
	_active_pickup_toasts.append(toast)
	var tween := create_tween()
	tween.tween_property(toast, "position:y", toast.position.y - rise * toast.scale.y, 0.8)
	tween.parallel().tween_property(toast, "modulate:a", 0.0, 0.8)
	tween.tween_callback(func():
		_active_pickup_toasts.erase(toast)
		toast.queue_free()
	)

func _pickup_text(powerup_type: String) -> String:
	match powerup_type:
		"heal":
			return "治疗 +1"
		"power":
			return "威力 +1"
		"speed":
			return "射速 +1"
		"spread":
			return "扩散 +1"
		"bomb":
			return "炸弹 · 清场削盾"
		"core":
			return "核心 · 冷却缩短"
	return ""
