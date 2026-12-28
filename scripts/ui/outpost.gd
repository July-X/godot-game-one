extends Control
## Local hangar. The battlefield never reads this screen's selection or crew assignments.
const SafeArea := preload("res://scripts/ui/battle_safe_area.gd")
const Art := preload("res://scripts/visuals/outpost_art.gd")
const StationButton := preload("res://scripts/ui/outpost_button.gd")
const Station := preload("res://scripts/persistence/outpost.gd")
const TITLE := "res://scenes/ui/title_screen.tscn"
const RECIPES := [
	"每人采 3 份星矿，矿工能采 5 份",
	"3 份星矿炼 1 块钛板，精炼师只用 2 份",
	"2 块钛板造 1 艘货艇，船匠只用 1 块",
]
## 与哨所场景一起释放。各舱体和机组头像共享一张图，不在绘制时读文件。
@export var atlas: Texture2D
var station := FlightPaint.station
var selected := Station.Bay.FORGE
var whole := false
var art := Art.new()
var back: StationButton
var upgrade: StationButton
var work: StationButton
var modes: Array[StationButton] = []
var crew: Array[StationButton] = []
var bays: Array[StationButton] = []
var _previous_quit := true
var _leaving := false
var _stacked := false
var _left := 0.0
var _panel := Rect2()
var _result := ""
var _result_time := 0.0
var _forecast := Vector3i.ZERO

func _enter_tree() -> void:
	_previous_quit = get_tree().quit_on_go_back
	get_tree().quit_on_go_back = false

func _exit_tree() -> void:
	get_tree().quit_on_go_back = _previous_quit

func _ready() -> void:
	BGM.play_title()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	art.station = station
	art.atlas = atlas
	add_child(art)
	back = _button("Back", StationButton.Kind.BACK, 0, _return_home)
	back.accessibility_name = "返回标题"
	for i in Station.BAYS.size():
		bays.append(_button("Bay%d" % i, StationButton.Kind.BAY, i, _select.bind(i)))
	for i in Station.NAMES.size():
		crew.append(_button("Crew%d" % i, StationButton.Kind.CREW, i, _assign.bind(i)))
	upgrade = _button("Upgrade", StationButton.Kind.UPGRADE, 0, _expand)
	for i in 2:
		modes.append(_button("Mode%d" % i, StationButton.Kind.MODE, i, _select_mode.bind(i == 1)))
	work = _button("Work", StationButton.Kind.WORK, 0, _run_shift)
	get_viewport().size_changed.connect(_layout)
	get_window().focus_entered.connect(_layout)
	_layout()
	_update()
	bays[selected].grab_focus()

func _button(id: String, kind: StationButton.Kind, index: int, action: Callable) -> StationButton:
	var button := StationButton.new(kind, index, station)
	button.atlas = atlas
	button.name = id
	button.pressed.connect(action)
	add_child(button)
	return button

func _notification(what: int) -> void:
	if not is_node_ready():
		return
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_return_home()
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		_layout.call_deferred()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_return_home()
	elif event is InputEventKey and event.pressed and event.keycode in [KEY_1, KEY_2, KEY_3]:
		_select(event.keycode - KEY_1)
		bays[selected].grab_focus()
	else:
		return
	get_viewport().set_input_as_handled()

func _gui_input(event: InputEvent) -> void:
	# The drawn hull itself is also a target, independent of its label.
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var point: Vector2 = (event.position - art.position) / art.scale
	for i in Art.PIVOTS.size():
		var target: Vector2 = Art.PIVOTS[i]
		if Rect2(target - Vector2(60, 56), Vector2(120, 96)).has_point(point):
			_select(i)
			bays[i].grab_focus()
			accept_event()
			return

func _return_home() -> void:
	if _leaving:
		return
	_leaving = true
	SFX.play_ui_confirm()
	await get_tree().process_frame
	if not is_inside_tree():
		return
	var error := get_tree().change_scene_to_file(TITLE)
	if error != OK:
		_leaving = false
		push_error("返回标题失败 %s" % error_string(error))

func _layout() -> void:
	_layout_in_safe_area(SafeArea.for_viewport(get_viewport()))

func _layout_in_safe_area(safe: Rect2) -> void:
	var ratio := safe.size.aspect()
	_stacked = ratio < 1.18
	size = Vector2(860, 1344) if _stacked else Vector2(clampf(720 * ratio, 1280, 1520), 720)
	scale = Vector2.ONE * minf(safe.size.x / size.x, safe.size.y / size.y)
	position = (safe.get_center() - size * scale * .5).round()
	_left = size.x if _stacked else size.x - 456
	_panel = Rect2(22, 720, 816, 600) if _stacked else Rect2(_left + 16, 98, 416, 600)
	back.position = Vector2(22, 18)
	back.size = Vector2(108, 58)
	art.scale = Vector2.ONE * minf((_left - 18) / Art.VIEW.x, 2.0)
	art.position = (Vector2(_left*.5, 319) - Art.VIEW * art.scale * .5).round()
	for i in bays.size():
		bays[i].size = Vector2(150, 56)
		bays[i].position = (art.position + Art.TAGS[i] * art.scale - bays[i].size * .5).round()
	var span := (_left - 36) / crew.size()
	for i in crew.size():
		crew[i].position = Vector2(22 + i * span, 599).round()
		crew[i].size = Vector2(floorf(span) - 8, 99)
	var inner := _panel.size.x - 44
	upgrade.position = _panel.position + Vector2(22, 157)
	upgrade.size = Vector2(inner, 62)
	for i in 2:
		modes[i].position = _panel.position + Vector2(22 + i * (inner + 10)*.5, 288)
		modes[i].size = Vector2((inner - 10)*.5, 56)
	work.position = _panel.position + Vector2(22, 506)
	work.size = Vector2(inner, 70)
	queue_redraw()

func _select(index: int) -> void:
	if _leaving:
		return
	selected = index
	SFX.play_ui_select()
	_update()

func _assign(person: int) -> void:
	if _leaving or not station.assign(person, selected):
		return
	SFX.play_latch()
	var post := station.posts[person]
	var where: String = "待命" if post == Station.IDLE else "调至" + Station.BAYS[post]
	_notify(Station.NAMES[person] + " · " + where)
	_update()

func _select_mode(all: bool) -> void:
	whole = all
	SFX.play_ui_select()
	_update()

func _expand() -> void:
	if _leaving or not station.upgrade(selected):
		return
	SFX.play_first_boss_reward()
	art.start_effect(selected, true)
	_notify("%s已升至 %d 级" % [Station.BAYS[selected], station.levels[selected]])
	_update()

func _run_shift() -> void:
	if _leaving:
		return
	var scope := Station.ALL if whole else selected
	var previous := station.ships
	var net := station.produce(scope)
	if net == Vector3i.ZERO:
		return
	art.start_effect(scope)
	if previous < Station.PAINT_AT and station.ships >= Station.PAINT_AT:
		_notify("船队启航 · 解锁星岚涂装")
		SFX.play_first_boss_reward()
	elif previous < Station.RING_AT and station.ships >= Station.RING_AT:
		_notify("主塔金环已点亮")
		SFX.play_first_boss_reward()
	else:
		var gained: PackedStringArray = []
		for i in 3:
			if net[i] > 0:
				gained.append("%s +%d" % [Art.STOCK[[1, 2, 4][i]], net[i]])
		_notify("    ".join(gained))
		SFX.play_passenger() if net.z else SFX.play_supply(net.y > 0)
	_update()

func _notify(value: String) -> void:
	_result = value
	_result_time = 2.6
	queue_redraw()

func _process(delta: float) -> void:
	if _result_time <= 0.0:
		return
	_result_time -= delta
	if _result_time <= 0.0:
		_result = ""
		queue_redraw()

func _update() -> void:
	var color: Color = Art.COLORS[selected]
	art.selected = selected
	for i in bays.size():
		bays[i].accent = Art.COLORS[i]
		bays[i].active = selected == i
		bays[i].accessibility_name = "%s %d 级，%d 人在岗" % [Station.BAYS[i], station.levels[i], station.workers(i)]
		bays[i].queue_redraw()
	for i in crew.size():
		crew[i].disabled = i >= station.posts.size()
		crew[i].accent = color
		crew[i].active = not crew[i].disabled and station.posts[i] == selected
		crew[i].accessibility_name = "待救援"
		if not crew[i].disabled:
			var post := station.posts[i]
			crew[i].accessibility_name = "%s，%s，%s" % [Station.NAMES[i], Station.JOBS[Station.SPECIALTY[i]],
				Station.BAYS[post] if post != Station.IDLE else "待命"]
		crew[i].queue_redraw()
	var level := station.levels[selected]
	upgrade.accent = Art.GOLD
	upgrade.disabled = not station.can_upgrade(selected)
	upgrade.label = "升至 %d 级    舰芯 ×%d   钛板 ×%d" % [level+1, level, level*2] if level < Station.MAX_LEVEL else "已升至最高级"
	upgrade.queue_redraw()
	for i in 2:
		modes[i].active = whole == (i == 1)
		modes[i].label = "本舱生产" if i == 0 else "全站联产"
		modes[i].queue_redraw()
	_forecast = station.preview(Station.ALL if whole else selected)
	work.disabled = _forecast == Vector3i.ZERO or station.cells <= 0
	work.label = "开工一班    电池 −1" if not work.disabled else "等待开工"
	work.queue_redraw()
	queue_redraw()

func _draw() -> void:
	_draw_header()
	_draw_roster()
	_draw_panel()

func _draw_header() -> void:
	var start := 306.0 if _stacked else size.x - 738
	var width := (size.x - start - 22) * .25
	Art.caption(self, "星环哨所", Vector2(152, 41), 29 if _stacked else 34, Art.WHITE)
	Art.caption(self, "等级 %d" % station.rank(), Vector2(154 if _stacked else 310, 70 if _stacked else 45), 18, Art.GOLD)
	var amounts := [station.cores, station.ore, station.plates, station.cells]
	Art.plate(self, Rect2(start, 14, width*4, 66), Color("#09162aea"), Art.EDGE)
	for i in 4:
		var x := start + i * width
		if i:
			draw_rect(Rect2(x, 26, 2, 42), Art.EDGE)
		art.stock_icon(self, i, Vector2(x + 31, 47), 34)
		Art.caption(self, Art.STOCK[i], Vector2(x+57, 31), 16, Art.FAINT)
		Art.caption(self, str(amounts[i]), Vector2(x+57, 58), 24 if amounts[i] < 10000 else 18, Art.WHITE)

func _draw_roster() -> void:
	Art.plate(self, Rect2(22, 457, 245, 84), Color("#09162ae8"), Art.EDGE)
	art.stock_icon(self, 4, Vector2(57, 485), 46)
	Art.caption(self, "货艇  %d 艘" % station.ships, Vector2(91, 484), 21, Art.WHITE)
	var goal := "金色港环已点亮"
	if station.ships < Station.PAINT_AT:
		goal = "再造 %d 艘解锁星岚涂装" % (Station.PAINT_AT - station.ships)
	elif station.ships < Station.RING_AT:
		goal = "再造 %d 艘点亮金色港环" % (Station.RING_AT - station.ships)
	Art.caption(self, goal, Vector2(39, 519), 17, Art.GOLD)
	Art.plate(self, Rect2(22, 549, _left - 44, 42), Color("#09162aee"), Art.EDGE)
	Art.caption(self, "机组  %d / 6" % station.posts.size(), Vector2(39, 569), 23, Art.WHITE)
	var guide := "点头像调入所选舱段，再点待命。满员时交换岗位。"
	if FlightPaint.save_error:
		guide = "档案未能保存，本次进度仅在游戏关闭前有效。"
	elif not _result.is_empty():
		guide = _result
	Art.caption(self, guide, Vector2(173, 570), 18, Art.GOLD if _result or FlightPaint.save_error else Art.FAINT)

func _draw_panel() -> void:
	var color: Color = Art.COLORS[selected]
	var level := station.levels[selected]
	var width := _panel.size.x
	var origin := _panel.position
	Art.plate(self, _panel, Color("#081327f5"), Color("#456688"), 16)
	draw_rect(Rect2(origin + Vector2(22, 0), Vector2(82, 4)), color)
	Art.caption(self, Station.BAYS[selected], origin + Vector2(22, 40), 31, Art.WHITE)
	Art.caption(self, "Lv.%d" % level, origin + Vector2(135, 43), 19, color)
	for i in 3:
		draw_rect(Rect2(origin + Vector2(width-104 + i*28, 34), Vector2(22, 12)), color if i < level else Art.EDGE)
	var names := PackedStringArray()
	for i in station.posts.size():
		if station.posts[i] == selected:
			names.append(Station.NAMES[i])
	var status := "当班 %d / %d    " % [names.size(), station.berths(selected)]
	status += "、".join(names) if names else "空岗"
	Art.caption(self, status, origin + Vector2(22, 88), 20, color)
	Art.caption(self, RECIPES[selected], origin + Vector2(22, 123), 18, Art.FAINT)
	Art.caption(self, _upgrade_note(level), origin + Vector2(22, 245), 17, Art.FAINT)
	draw_rect(Rect2(origin + Vector2(22, 267), Vector2(width-44, 2)), Art.EDGE)
	for i in 3:
		var x := 22 + (i + .5) * (width-44) / 3
		var item: int = [1, 2, 4][i]
		art.stock_icon(self, item, origin + Vector2(x - 23, 386), 30)
		Art.caption(self, Art.STOCK[item], origin + Vector2(x-2, 387), 17, Art.FAINT)
		var value := _forecast[i]
		var ink := Art.AQUA if value > 0 else Art.GOLD if value < 0 else Art.FAINT
		Art.caption(self, "%+d" % value if value else "—", origin + Vector2(x-50, 426), 25,
			ink, 100, HORIZONTAL_ALIGNMENT_CENTER)
	Art.caption(self, _hint(), origin + Vector2(22, 473), 17, Art.WHITE)

func _upgrade_note(level: int) -> String:
	if level == Station.MAX_LEVEL:
		return "有人当班时，自动多跑一次普通配方。"
	var benefit := "增设一个工位" if level == 1 else "增设自动生产线"
	if station.cores < level:
		return benefit + " · 击败母舰获得舰芯"
	if station.plates < 2 * level:
		return benefit + " · 还缺 %d 块钛板" % (level*2 - station.plates)
	return benefit + " · 材料已齐"

func _hint() -> String:
	if station.cells <= 0:
		return "完成星港委托或击败母舰可补充电池"
	if whole:
		return "无人能开工，调一人去采矿台" if not _forecast else "先采矿，再精炼，最后造船。上方为净变化。"
	if not station.workers(selected):
		return "点机组头像，让一名成员来这里当班"
	if not _forecast:
		return "缺少星矿，请先采矿" if selected == Station.Bay.FORGE else "缺少钛板，请先精炼"
	if station.ships == 0 and selected == Station.Bay.FORGE:
		return "攒两块钛板后，选装配坞调人造船"
	return "机组的专长与岗位匹配时，生产更省料" if selected != Station.Bay.MINE else "救出乘员或击败母舰都能增加机组"
