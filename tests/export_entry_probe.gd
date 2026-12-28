extends Node
## 只在导出副本中自动加载。运行原始标题和按钮处理，避免测试场景替换真正的冷启动路径。
const DESTINATIONS := {
	"Single": "res://scenes/main.tscn",
	"Multiplayer": "res://scenes/ui/lobby.tscn",
	"Outpost": "res://scenes/ui/outpost.tscn",
}

func _ready() -> void:
	_press.call_deferred()

func _press() -> void:
	var tree := get_tree()
	var title := tree.current_scene
	var shown := Time.get_ticks_msec()
	var args := OS.get_cmdline_user_args()
	if not OS.get_user_data_dir().ends_with("/Starport Entry Lab") or args.size() != 1 \
			or not DESTINATIONS.has(args[0]) or title.scene_file_path != "res://scenes/ui/title_screen.tscn":
		push_error("Export entry probe requires its own app, title scene and button")
		tree.quit(1)
		return
	var action := args[0]
	await tree.process_frame
	await tree.process_frame
	var clicked := Time.get_ticks_msec()
	title.get_node("Menu/Btn" + action).pressed.emit()
	await tree.scene_changed
	var entered := Time.get_ticks_msec()
	var world := tree.current_scene
	if world.scene_file_path != DESTINATIONS[action]:
		push_error("Unexpected destination: " + world.scene_file_path)
		tree.quit(1)
		return
	if action == "Single":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		# 仅有场景切换信号还不足以说明玩家已开火或首颗陨石在场。
		while not (tree.has_group("asteroids") and tree.has_group("player_bullets") and is_instance_valid(world._player)):
			await tree.process_frame
	var active := Time.get_ticks_msec()
	print("[EXPORT_ENTRY] ", JSON.stringify({"title_ms": shown, "click_ms": clicked,
		"scene_ms": entered, "active_ms": active, "delay_ms": active - clicked, "action": action}))
	await preload("res://tests/audio_drain.gd").quit_after_scene(tree, 0)
