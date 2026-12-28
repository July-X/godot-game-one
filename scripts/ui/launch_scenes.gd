extends RefCounted
## 标题布局时先准备轻量入口，每个路径只允许有一个加载者。
## 在加载脚本的线程中再预载下一幕，可能和主线程切换到该场景时互相等待。
const BATTLE := "res://scenes/main.tscn"
const ENTRY := "res://scripts/ui/entry_scenes.gd"
const ORDER := [ENTRY, BATTLE]
const ENCOUNTERS := "res://scripts/battle/encounter_assets.gd"
var _held: Dictionary[String, PackedScene] = {}
var _pending := ""
var _next := 0
var _encounters_pending := false
var _encounters: GDScript


func prepare() -> void:
	if _next == 0 and not ResourceLoader.has_cached(BATTLE):
		_request_next()


func _request_next() -> void:
	if _next == ORDER.size():
		return
	var path: String = ORDER[_next]
	_next += 1
	var status := ResourceLoader.load_threaded_request(path)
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
	var resource := ResourceLoader.load_threaded_get(path)
	if not resource:
		push_warning("未能预载 %s，将在进入时重试。" % path)
		return false
	if path == ENTRY:
		for scene: PackedScene in [resource.LOBBY, resource.OUTPOST]:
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


func shutdown() -> void:
	release()
	if _encounters_pending:
		encounters()
