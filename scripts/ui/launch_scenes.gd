extends Node
## 最后注册，入口场景引用的全局服务要先准备好。每个路径只允许有一个加载者。
## 在加载脚本的线程中再预载下一幕，可能和主线程切换到该场景时互相等待。
const BATTLE := "res://scenes/main.tscn"
const TITLE := "res://scenes/ui/title_screen.tscn"
const ENTRY := "res://scenes/ui/entry_scenes.tres"
const ORDER := [ENTRY, BATTLE]
const ENCOUNTERS := "res://scripts/battle/encounter_assets.gd"
var _held: Dictionary[String, PackedScene] = {}
var _pending := ""
var _collect_next_frame := false
var _next := 0
var _encounters_pending := false
var _encounters: GDScript


func _init() -> void:
	# 导出包在引擎初始化余下时间里先读轻量入口。完整战场等标题接手再提交，
	# 避免后台编译战场脚本占住标题加载。非标题入口和编辑器测试不抢读。
	if OS.has_feature("template") and DisplayServer.get_name() != "headless" \
			and ProjectSettings.get_setting("application/run/main_scene") == TITLE:
		prepare()


func _ready() -> void:
	set_process(not _pending.is_empty())


func _process(_delta: float) -> void:
	# Godot 4.6.2 报完成时后台可能还在登记路径。下一帧再收取，避免留下加载引用。
	if _collect_next_frame:
		_advance()
	else:
		_collect_next_frame = _finished()


func prepare() -> void:
	if _next == 0 and not ResourceLoader.has_cached(BATTLE):
		_request_next()


func _request_next() -> void:
	if _next == ORDER.size():
		return
	var path: String = ORDER[_next]
	_next += 1
	# 无窗口渲染器并发分配贴图句柄时会丢失引用。仍在后台读，子资源依次交给它。
	var parallel := path == BATTLE and DisplayServer.get_name() != "headless"
	var status := ResourceLoader.load_threaded_request(path, "", parallel)
	if status == OK:
		_pending = path
		set_process(true)
	else:
		push_warning("预载 %s 失败，进入时重试。%s" % [path, error_string(status)])


func waiting_for(path: String) -> bool:
	# 大厅和哨所一就绪就可以进入。试飞也要用到战场脚本，等主场景读完再实例化。
	return not _pending.is_empty() and not _held.has(path)


func poll_title() -> void:
	# 游戏包在加载标题前就已提交入口。若已经就绪，趁首帧排版时读取战场。
	if _pending == ENTRY and _finished():
		_advance()


func _finished() -> bool:
	return not _pending.is_empty() and ResourceLoader.load_threaded_get_status(_pending) != ResourceLoader.THREAD_LOAD_IN_PROGRESS


func _advance() -> void:
	if finish_pending():
		_request_next()


func finish_pending() -> bool:
	if _pending.is_empty():
		return false
	var path := _pending
	_pending = ""
	_collect_next_frame = false
	set_process(false)
	var resource := ResourceLoader.load_threaded_get(path)
	if not resource:
		push_warning("未能预载 %s，将在进入时重试。" % path)
		return false
	if path == ENTRY:
		for scene: PackedScene in [resource.lobby, resource.outpost]:
			_held[scene.resource_path] = scene
	else:
		_held[path] = resource
	return true


func release() -> void:
	finish_pending()
	_held.clear()


func prepare_encounters() -> void:
	if _encounters or _encounters_pending:
		return
	var status := ResourceLoader.load_threaded_request(ENCOUNTERS, "GDScript")
	_encounters_pending = status == OK
	if not _encounters_pending:
		push_warning("预读后续敌阵失败，将在首次生成时重试。%s" % error_string(status))


func encounters() -> GDScript:
	# 激光练习和断线快照可能一进场就需要母舰。不能推迟到下一帧生成。
	if _encounters_pending:
		_encounters_pending = false
		_encounters = ResourceLoader.load_threaded_get(ENCOUNTERS) as GDScript
	if not _encounters:
		_encounters = load(ENCOUNTERS) as GDScript
	return _encounters


func _exit_tree() -> void:
	release()
	if _encounters_pending:
		encounters()
