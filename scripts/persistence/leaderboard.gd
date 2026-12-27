extends Node

## 每局只占一个名次。双人的分项留在本机，不把传输层连接编号存进档案。
const MAX_ENTRIES := 10
const FILE := "user://scores.cfg"

var _entries: Array[Dictionary] = []
var _file := ""
var save_error := false

func _ready() -> void:
	# 和哨所一样，试飞预览和从测试场景跳到标题的进程都只用内存。
	var first := get_tree().current_scene
	if first != null and DisplayServer.get_name() != "headless" \
			and first.scene_file_path == ProjectSettings.get_setting("application/run/main_scene"):
		open_history(FILE)

func open_history(path: String) -> void:
	_entries.clear()
	save_error = false
	_file = path
	var config := ConfigFile.new()
	var error := config.load(path)
	if error == ERR_FILE_NOT_FOUND:
		return
	var rows: Variant = config.get_value("scores", "entries", []) if error == OK else []
	if error != OK or not config.has_section_key("scores", "entries") \
			or config.get_value("scores", "version", 0) != 1 or not rows is Array \
			or not rows.all(_valid_entry):
		# 版本不兼容或文件不完整时保留原件，不能让下一次结算把旧记录覆盖掉。
		_file = ""
		save_error = true
		push_warning("无法读取历史战绩，保留原文件。%s" % (error_string(error) if error != OK else "格式不兼容"))
		return
	for row: Dictionary in rows:
		_insert(row)

func _valid_entry(row: Variant) -> bool:
	if not row is Dictionary or not row.get("score") is int or row.score < 0 \
			or not row.get("level") is int or row.level < 1 or not row.get("time") is String \
			or row.time.length() != 16 or not row.get("players") is Dictionary:
		return false
	for key in row.players:
		if key not in ["1", "2"] or not row.players[key] is int or row.players[key] < 0:
			return false
	return true

## 从前往后找第一个更低的分数，同分保留达成顺序。0 表示本局未上榜。
func _insert(row: Dictionary) -> int:
	var index := 0
	while index < _entries.size() and _entries[index].score >= row.score:
		index += 1
	if index == MAX_ENTRIES:
		return 0
	_entries.insert(index, row)
	if _entries.size() > MAX_ENTRIES:
		_entries.pop_back()
	return index + 1

func add_entry(score: int, level: int, player_scores: Dictionary = {}) -> int:
	var players: Dictionary = {}
	for key in player_scores:
		if str(key).is_valid_int() and int(key) > 0:
			players["1" if int(key) == 1 else "2"] = int(player_scores[key])
	var rank := _insert({
		"score": score,
		"level": level,
		"time": Time.get_datetime_string_from_system(false, true).left(16),
		"players": players,
	})
	if rank > 0 and not _file.is_empty():
		_save()
	return rank

func _save() -> void:
	var config := ConfigFile.new()
	config.set_value("scores", "version", 1)
	config.set_value("scores", "entries", _entries)
	var temp := _file + ".tmp"
	var error := config.save(temp)
	if error == OK:
		error = DirAccess.rename_absolute(temp, _file)
	save_error = error != OK
	if save_error:
		push_warning("战绩暂时只在本次游戏有效。%s" % error_string(error))

func get_entries() -> Array[Dictionary]:
	return _entries.duplicate(true)
