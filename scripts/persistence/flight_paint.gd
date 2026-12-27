extends Node
## Local paint only. Headless probes and live previews never open the player's profile.
const PROFILE := "user://starport.cfg"
const NAMES := ["原装", "日冕", "碧潮", "蔷薇"]
const COLORS := [Color.WHITE, Color("#ffae44"), Color("#41ffc3"), Color("#ff749f")]
var unlocked := 0
var selected := 0
var _file := ""
var save_error := false

func _ready() -> void:
	# The entry probes can switch to the real title before the first rendered frame.
	# At autoload readiness only the original scene is present, before its _ready.
	var first := get_tree().current_scene
	if first != null and DisplayServer.get_name() != "headless" \
			and first.scene_file_path == ProjectSettings.get_setting("application/run/main_scene"):
		open_profile()

func open_profile(path: String = PROFILE) -> void:
	if path == _file:
		return
	_file = path
	selected = 0
	unlocked = 0
	save_error = false
	var config := ConfigFile.new()
	var err := config.load(path)
	if err == ERR_FILE_NOT_FOUND:
		return
	if err != OK:
		save_error = true
		push_warning("无法读取本机涂装档案，保留原文件。%s" % error_string(err))
		_file = ""
		return
	var earned: Variant = config.get_value("paint", "unlocked", 0)
	var choice: Variant = config.get_value("paint", "selected", 0)
	unlocked = clampi(earned, 0, NAMES.size() - 1) if earned is int else 0
	selected = clampi(choice, 0, unlocked) if choice is int else 0

func earn() -> String:
	if unlocked == NAMES.size() - 1:
		return ""
	unlocked += 1
	_save()
	return NAMES[unlocked]

func next() -> void:
	selected = (selected + 1) % (unlocked + 1)
	_save()

func color() -> Color:
	return COLORS[selected]

func _save() -> void:
	if _file.is_empty():
		return
	var config := ConfigFile.new()
	config.set_value("paint", "unlocked", unlocked)
	config.set_value("paint", "selected", selected)
	var temp := _file + ".tmp"
	var err := config.save(temp)
	if err == OK:
		err = DirAccess.rename_absolute(temp, _file)
	save_error = err != OK
	if save_error:
		push_warning("涂装暂时只在本次游戏有效。%s" % error_string(err))
