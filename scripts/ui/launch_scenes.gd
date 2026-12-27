extends RefCounted
## 只在标题首帧后预读一次。先处理两个轻量入口，每个路径只允许有一个加载者。
## 在加载脚本的线程中再预载下一幕，可能和主线程切换到该场景时互相等待。
const BATTLE := "res://scenes/main.tscn"
const ORDER := ["res://scenes/ui/lobby.tscn", "res://scenes/ui/outpost.tscn", BATTLE]
var _held: Dictionary[String, PackedScene] = {}
var _pending := ""
var _next := 0


func prepare() -> void:
	if _next == 0 and not ResourceLoader.has_cached(BATTLE):
		_request_next()


func _request_next() -> void:
	if _next == ORDER.size():
		return
	var path: String = ORDER[_next]
	_next += 1
	var status := ResourceLoader.load_threaded_request(path, "PackedScene")
	if status == OK:
		_pending = path
	else:
		push_warning("预载 %s 失败，进入时重试。%s" % [path, error_string(status)])


func waiting_for(path: String) -> bool:
	# 大厅和哨所一就绪就可以进入。试飞也要用到战场脚本，等主场景读完再实例化。
	return not _pending.is_empty() and not _held.has(path)


func poll() -> void:
	if _pending.is_empty() or ResourceLoader.load_threaded_get_status(_pending) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	if finish_pending():
		_request_next()


func finish_pending() -> bool:
	if _pending.is_empty():
		return false
	var path := _pending
	_pending = ""
	var scene := ResourceLoader.load_threaded_get(path) as PackedScene
	if scene == null:
		push_warning("未能预载 %s，将在进入时重试。" % path)
		return false
	_held[path] = scene
	return true


func release() -> void:
	finish_pending()
	_held.clear()
