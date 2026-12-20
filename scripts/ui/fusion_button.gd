extends Control
## 一块可点的双人仪表。掌舵时仅显示状态，炮手替换原技能区。
signal action
const CYAN := Color("#81e6ff")
const IRIS := Color("#c4a7ff")
const GOLD := Color("#ffd077")
var _title := ""
var _hint := ""
var _fill := 0.0
var _time := 0.0
var _accent := CYAN
var _live := false

func _ready() -> void:
	name = "FusionButton"
	hide()

func sync(link: Node, hud: CanvasLayer) -> void:
	visible = (link.available or link.active) and not hud._draft_panel.visible and GameState.game_running
	if not visible:
		return
	var helm := NetworkManager.is_host
	var touch: bool = hud._is_touch_platform()
	var key := "" if touch else "空格  "
	var safe: Rect2 = hud._safe_rect
	var bar: Control = hud._skill_bar
	var gunner: bool = link.active and not helm
	# 贴技能组左侧，不跟随相机。接管炮台后放在原闪避键的拇指区域。
	size = Vector2(252, 96 if gunner else 80)
	position = Vector2(bar.position.x - size.x - 12, safe.end.y - size.y - 10)
	if gunner:
		position = safe.end - size - Vector2(42, 56)
	elif position.x < safe.position.x + 10:
		position = Vector2(safe.end.x - size.x - 12, bar.position.y - size.y - 8)
	position = position.clamp(safe.position, safe.end - size)
	# 不移动热区。飞机靠近按键时降低遮挡，保留对弹道和机头的视野。
	var pilot: Node2D = link.battle._players.get(1 if gunner else NetworkManager.local_player_id())
	var over_hull := is_instance_valid(pilot) and get_global_rect().grow(32).has_point(
		pilot.get_global_transform_with_canvas().origin)
	modulate.a = 0.48 if over_hull else 1.0
	_live = link.active
	_accent = CYAN if helm else IRIS
	_fill = 0.0
	_time = 0.0
	mouse_filter = MOUSE_FILTER_STOP
	if link.active:
		_fill = link.charge / link.FULL
		_time = link.left / link.DURATION
		var clock := "%.1f 秒" % link.left
		if helm:
			mouse_filter = MOUSE_FILTER_IGNORE
			_title = "掌舵   " + clock
			_hint = "闪避为星轨炮充能"
		else:
			_title = "充能中" if link.charge < link.MINIMUM else key + ("满能开火" if _fill >= 1.0 else "开火")
			_hint = "星轨炮   " + clock
		if _fill >= 1.0:
			_accent = GOLD
	else:
		_hint = "你掌舵 · 队友开火" if helm else "你开火 · 队友掌舵"
		_title = key + "双星合体"
		if link.invite_from != 0:
			_time = link.left / link.INVITE
			if link.invite_from == NetworkManager.local_player_id():
				_title = "等队友   %d 秒" % ceili(link.left)
			else:
				_accent = GOLD
				_title = key + "接受合体"
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		accept_event()
		return
	if (event is InputEventScreenTouch and event.pressed and not event.canceled) or (
			event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		accept_event()
		action.emit()

func _draw() -> void:
	var w := size.x
	var h := size.y
	var frame := PackedVector2Array([Vector2(10, 0), Vector2(w, 0), Vector2(w, h - 10),
		Vector2(w - 10, h), Vector2(0, h), Vector2(0, 10), Vector2(10, 0)])
	draw_colored_polygon(frame, Color("#060f22ba"))
	draw_polyline(frame, Color(_accent, 0.72), 1.3)
	if _time > 0.0:
		draw_line(Vector2(10, 0), Vector2(10 + (w - 10) * _time, 0), _accent, 3)
	var y := h * 0.5 - 2.0
	for side: float in [-1.0, 1.0]:
		var a := Vector2(27 + side * 14, y + 11)
		draw_polyline([a, a + Vector2(-side * 3, -18), Vector2(27 + side * 3, y + 5)],
			CYAN if side < 0 else IRIS, 3.2)
	draw_line(Vector2(27, y - 16), Vector2(27, y), _accent, 3)
	var font := get_theme_default_font()
	draw_string(font, Vector2(53, y - 4), _title, HORIZONTAL_ALIGNMENT_LEFT, w - 58, 22, _accent)
	draw_string(font, Vector2(53, y + 19), _hint, HORIZONTAL_ALIGNMENT_LEFT, w - 58, 18, Color("#dae7fa"))
	if _live:
		for i in 3:
			var step := (w - 20.0) / 3.0
			var bar := Rect2(10 + i * step, h - 8, step - 4, 4)
			draw_rect(bar, Color("#35455d"))
			bar.size.x *= clampf(_fill * 3 - i, 0, 1)
			draw_rect(bar, _accent)
