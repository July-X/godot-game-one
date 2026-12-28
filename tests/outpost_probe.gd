extends Node
## The playable station, entered through real title and results buttons. Runs on a memory profile.
const Station := preload("res://scripts/persistence/outpost.gd")
const TITLE := preload("res://scenes/ui/title_screen.tscn")
const HOME := "res://scenes/ui/outpost.tscn"
const MAIN := "res://scenes/main.tscn"
const MINE := Station.Bay.MINE
const FORGE := Station.Bay.FORGE
const DOCK := Station.Bay.DOCK
var _passed := 0
var _failed := 0
var _out := ""
var _tour := false
var _board: Control
var _pointer: Control
var _station := FlightPaint.station

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_tour = args.has("tour")
	if _tour:
		_make_cursor()
	elif args.size() and DisplayServer.get_name() != "headless":
		_out = args[0]
	seed(725521)
	var title := TITLE.instantiate()
	get_tree().root.add_child(title)
	get_tree().current_scene = title
	await _frames(6)
	_check("does_not_touch_player", FlightPaint._file.is_empty() and FlightPaint.unlocked == 0)
	if not _tour and await _enter(title):
		await _new_game()
		title = get_tree().current_scene
	if _failed == 0:
		await _stage(title)
	if _failed == 0:
		await _development()
	print("[OUTPOST] SUMMARY pass=%d failed=%d" % [_passed, _failed])
	# 最后一项检查已回到普通战场。先停自动射击，再等音效释放。
	preload("res://tests/audio_drain.gd").quit_after_scene(get_tree(), int(_failed != 0))

func _enter(title: Node) -> bool:
	await _tap(title.get_node("Menu/BtnOutpost"))
	if not await _scene(HOME):
		return false
	_board = get_tree().current_scene.get_node("Board")
	return true

func _new_game() -> void:
	_check("starter_ready", _board.selected == FORGE and not _board.work.disabled and _board.upgrade.disabled
		and _board.crew[1].disabled and not get_tree().quit_on_go_back)
	await _capture("fresh")
	await _tap(_board.upgrade)
	await _tap(_board.crew[3])
	_check("locked_controls_inert", _station.posts == [FORGE] and _station.cells == 3 and _station.rank() == 1)
	await _tap(_board.work)
	await _tap(_board.work)
	_check("touch_exactly_once", _station.plates == 2 and _station.ore == 2 and _station.cells == 1)
	await _tap(_board.bays[DOCK])
	_check("no_skipped_assignment", _board.selected == DOCK and _board.work.disabled)
	await _tap(_board.crew[0])
	await _tap(_board.work)
	_check("first_ship_without_boss", _station.ships == 1 and _station.plates == 0
		and _board.work.disabled and _station.cells == 0)
	await _capture("freighter")
	for bounds in [Rect2(42, 22, 1180, 658), Rect2(44, 0, 1518, 720),
			Rect2(37, 31, 850, 640), Rect2(20, 18, 500, 680)]:
		_check_layout(bounds)
	_board._layout()
	get_window().propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	if await _scene(TITLE.resource_path):
		_check("android_back_restores_policy", get_tree().quit_on_go_back)

func _stage(title: Node) -> void:
	await _pause(45)
	await _tap(title.get_node("Menu/BtnSingle"))
	if not await _scene(MAIN):
		return
	var world := get_tree().current_scene
	_check("combat_start_unchanged", GameState.level == 1 and GameState.score == 0 and world._jobs.clears == 0)
	world._wave_director._cooldown = 1000
	world._asteroid_timer = 1000
	world._spawn_boss(5)
	await _frames(10)
	await _pause(130)
	var boss: Node2D = world._boss
	boss._stop_entry_motion()
	boss.position = Vector2(640, 148)
	_check("no_reward_for_entry", _station.cores == 0)
	boss.die()
	await _frames(28)
	_check("stage_cargo_credited", _station.cores == 1 and _station.posts.size() == 2 and
		"舰芯 +1" in world._jobs.manifest and "云舟" in world._jobs.manifest)
	await _capture("clear")
	await _pause(126)
	if not _tour:
		for i in 4:
			Leaderboard.add_entry(999 - i, 5, {1: 499, 2: 500 - i})
	world._on_player_died()
	await _frames(5)
	var berth: Button = world._hud._outpost_button
	_check("result_cargo", "舰芯 +1    星矿 +6    电池 +4    机组 +1" in world._hud._final_level_label.text)
	var history: VBoxContainer = world._hud._perm_leaderboard_entries
	_check("result_inside", world._hud._game_over_panel.get_global_rect().encloses(history.get_global_rect()))
	_check("result_berth", berth.visible and berth.size.y >= 64
		and not berth.get_global_rect().intersects(world._hud._restart_button.get_global_rect()))
	await _capture("result")
	await _pause(65)
	await _tap(berth)
	if await _scene(HOME):
		_board = get_tree().current_scene.get_node("Board")
		_check("defeat_retains_loot", _station.cores == 1 and _station.posts.size() == 2
			and _station.cells >= 4 and _board.station == _station)

func _development() -> void:
	await _capture("after-boss")
	await _pause(85)
	if _station.posts[0] != FORGE:
		await _tap(_board.crew[0])
		# The starter freighter already consumed four ore. Put the new miner to work.
		await _tap(_board.modes[1])
	await _tap(_board.work)
	await _pause(38)
	if _board.whole:
		await _tap(_board.modes[0])
	await _tap(_board.work)
	await _pause(45)
	_check("two_plates_unlock_upgrade", _station.plates == 2 and not _board.upgrade.disabled)
	await _tap(_board.upgrade)
	_check("paid_second_berth", _station.cores == 0 and _station.plates == 0 and
		_station.levels[FORGE] == 2 and _board.upgrade.disabled)
	await _pause(77)
	await _tap(_board.crew[1])
	_check("two_recruits_one_forge", _station.workers(FORGE) == 2 and _board._forecast == Vector3i(-5, 2, 0))
	await _pause(43)
	await _tap(_board.work)
	await _pause(50)
	# Tap the hull rather than the label to exercise the larger touch target.
	await _touch(_board.art.get_global_transform() * Vector2(200, 178))
	await _pause(41)
	await _tap(_board.crew[1])
	await _pause(40)
	var before := _station.ships
	await _tap(_board.work)
	_check("hull_transfer_and_launch", _board.selected == DOCK and _station.ships == before + 1
		and _station.plates == 0)
	await _capture("launch")
	await _pause(125)
	if _tour:
		return
	FlightPaint.earn(4)
	# The recruits prefer their home job, without evicting an occupant.
	for i in _station.posts.size():
		if _station.posts[i] != Station.IDLE:
			_station.assign(i, _station.posts[i])
	for bay in Station.BAYS.size():
		for i in _station.posts.size():
			if Station.SPECIALTY[i] == bay and _station.workers(bay) == 0:
				_station.assign(i, bay)
	_board._update()
	await _tap(_board.modes[1])
	_check("full_chain_preview", _board.whole and _board._forecast == Vector3i(3, 0, 1))
	while _station.ships < Station.PAINT_AT and not _board.work.disabled and _board.whole:
		before = _station.ships
		await _tap(_board.work)
		if before == _station.ships:
			break
	_check("paint_earned_by_production", FlightPaint.available(4) and "星岚" in _board._result)
	await _capture("star-livery")
	await _tap(_board.back)
	if not await _scene(TITLE.resource_path):
		return
	var title := get_tree().current_scene
	var paint: Button = title.get_node("Menu/BtnPaint")
	for i in 4:
		await _tap(paint)
	_check("fleet_paint_on_title", FlightPaint.selected == 4 and "星岚" in paint.text)
	var ink := paint.get_theme_color("font_hover_color")
	_check("touch_paint_contrast", (ink.get_luminance() < .25) == paint.has_focus(true)
		and (paint._note.get_theme_color("font_color").get_luminance() < .25) == paint.has_focus(true))
	await _capture("paint")
	if not await _enter(title):
		return
	# Build the remaining levels through actual recipe costs, no unbounded inventory injection.
	FlightPaint.earn(6)
	for bay in Station.BAYS.size():
		for attempt in 12:
			if _station.levels[bay] == Station.MAX_LEVEL:
				break
			if _station.ore < 10:
				_station.produce(MINE)
			if not _station.can_upgrade(bay) and _station.produce(FORGE) == Vector3i.ZERO:
				break
			if _station.can_upgrade(bay):
				_station.upgrade(bay)
	for i in _station.posts.size():
		if _station.posts[i] == Station.IDLE:
			_station.assign(i, Station.SPECIALTY[i])
	for i in 5:
		_station.produce()
	_board._update()
	_check("full_station", _station.rank() == 7 and _station.ships >= Station.RING_AT
		and _station.workers(DOCK) == 2 and _board.upgrade.disabled)
	await _tap(_board.modes[1])
	await _capture("gold-ring")
	await _tap(_board.back)
	if await _scene(TITLE.resource_path):
		await _tap(get_tree().current_scene.get_node("Menu/BtnSingle"))
		if await _scene(MAIN):
			var next := get_tree().current_scene
			_check("prestige_is_cosmetic", GameState.level == 1 and GameState.score == 0
				and GameState.get_card_stacks(1).is_empty() and next._jobs.completed == 0
				and next._jobs.clears == 0 and FlightPaint.selected == 4
				and next._player._feedback._wake._ink == FlightPaint.color())

func _check_layout(bounds: Rect2) -> void:
	_board._layout_in_safe_area(bounds)
	var rects: Array[Rect2] = []
	var valid := true
	for button in _board.get_children():
		if not button is Button:
			continue
		var rect: Rect2 = button.get_global_rect()
		valid = valid and bounds.encloses(rect) and not button.accessibility_name.is_empty()
		for previous in rects:
			valid = valid and not rect.intersects(previous)
		rects.append(rect)
	_check("safe_and_separate_" + str(bounds.size), valid and rects.size() == 14)

func _scene(path: String) -> bool:
	for i in 35:
		var scene := get_tree().current_scene
		if scene != null and scene.scene_file_path == path and scene.is_node_ready():
			await _frames(5)
			_check("entered_" + path.get_file(), true)
			return true
		await _frames(1)
	_check("entered_" + path.get_file(), false)
	return false

func _make_cursor() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_pointer = Control.new()
	_pointer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_pointer)
	_pointer.draw.connect(func():
		_pointer.draw_circle(Vector2.ZERO, 20, Color("#f9ebc340"))
		_pointer.draw_arc(Vector2.ZERO, 20, 0, TAU, 32, Color("#fff9c2"), 3, true))
	_pointer.hide()

func _tap(button: Button) -> void:
	await _touch(button.get_global_rect().get_center())

func _touch(at: Vector2) -> void:
	if _tour:
		_pointer.position = at
		_pointer.show()
	for held in [true, false]:
		var finger := InputEventScreenTouch.new()
		finger.position = get_viewport().get_final_transform() * at
		finger.pressed = held
		Input.parse_input_event(finger)
		Input.flush_buffered_events()
		await _frames(6 if _tour else 1)
	if _tour:
		_pointer.hide()
	await _frames(4)

func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame

func _pause(frames: int) -> void:
	if _tour:
		await _frames(frames)

func _capture(label: String) -> void:
	if _out.is_empty():
		return
	await RenderingServer.frame_post_draw
	var path := _out.path_join(label + ".png")
	_check("capture_" + label, get_viewport().get_texture().get_image().save_png(path) == OK)

func _check(label: String, condition: bool) -> void:
	_passed += int(condition)
	_failed += int(not condition)
	print("[OUTPOST] ", label, " pass=", condition)
