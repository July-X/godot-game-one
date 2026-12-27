extends Node
## One local transaction for paint and station. Probes and previews don't open the player's file.
const Station := preload("res://scripts/persistence/outpost.gd")
const PROFILE := "user://starport.cfg"
const NAMES := ["原装", "日冕", "碧潮", "蔷薇", "星岚"]
const COLORS := [Color.WHITE, Color("#ffae44"), Color("#41ffc3"), Color("#ff749f"), Color("#ae92ff")]
const BOSS_PAINTS := 3
const FLEET_PAINT := 4
var station := Station.new()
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
	if station.changed.is_connected(_save):
		station.changed.disconnect(_save)
	station = Station.new()
	station.changed.connect(_save)
	selected = 0
	unlocked = 0
	save_error = false
	var config := ConfigFile.new()
	var err := config.load(path)
	if err == ERR_FILE_NOT_FOUND:
		return
	if err != OK:
		save_error = true
		push_warning("无法读取本机星港档案，保留原文件。%s" % error_string(err))
		_file = ""
		return
	var earned: Variant = config.get_value("paint", "unlocked", 0)
	var choice: Variant = config.get_value("paint", "selected", 0)
	unlocked = clampi(earned, 0, BOSS_PAINTS) if earned is int else 0
	selected = clampi(choice, 0, unlocked) if choice is int else 0
	if not config.has_section(Station.SECTION):
		# Older profiles only recorded the first three wins. Write their grant once.
		station.receive(unlocked, 0, 0)
	elif not station.read_from(config):
		save_error = true
		_file = ""
		push_warning("哨所档案无效或版本过新，保留原文件。")
	elif choice is int and available(choice):
		selected = choice

func earn(count := 1) -> String:
	if count <= 0:
		return ""
	var previous := unlocked
	unlocked = mini(BOSS_PAINTS, unlocked + count)
	station.receive(count, 0, 0)
	return NAMES[unlocked] if unlocked > previous else ""

func available(index: int) -> bool:
	return (index >= 0 and index <= unlocked) or (index == FLEET_PAINT and station.ships >= Station.PAINT_AT)

func paint_count() -> int:
	return unlocked + int(available(FLEET_PAINT))

func next() -> void:
	selected = (selected + 1) % NAMES.size()
	while not available(selected):
		selected = (selected + 1) % NAMES.size()
	_save()

func color() -> Color:
	return COLORS[selected]

func _save() -> void:
	if _file.is_empty():
		return
	var config := ConfigFile.new()
	config.set_value("paint", "unlocked", unlocked)
	config.set_value("paint", "selected", selected)
	station.write_to(config)
	var temp := _file + ".tmp"
	var err := config.save(temp)
	if err == OK:
		err = DirAccess.rename_absolute(temp, _file)
	save_error = err != OK
	if save_error:
		push_warning("星港档案暂时只在本次游戏有效。%s" % error_string(err))
