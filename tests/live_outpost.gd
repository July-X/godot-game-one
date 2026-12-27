extends Node
## Interactive preview seeded through the same grants and recipes as the real game.
const HOME := preload("res://scenes/ui/outpost.tscn")

func _ready() -> void:
	if OS.has_feature("release") or not FlightPaint._file.is_empty():
		push_error("哨所试建必须与本机档案隔离")
		get_tree().quit(1)
		return
	AudioServer.set_bus_mute(0, not OS.get_cmdline_user_args().has("sound"))
	FlightPaint.earn(2)
	var station := FlightPaint.station
	for i in 2:
		station.produce(station.Bay.FORGE)
	var home := HOME.instantiate()
	add_child(home)
	_update_title()
	for i in 20:
		await get_tree().physics_frame
	if home.has_node("Board/Work") and home.get_node("Board/Work").is_visible_in_tree():
		print("[LIVE] checked")
	else:
		push_error("哨所试建未完成初始化")

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_M:
		AudioServer.set_bus_mute(0, not AudioServer.is_bus_mute(0))
		_update_title()

func _update_title() -> void:
	var muted := AudioServer.is_bus_mute(0)
	get_window().title = "星环哨所  ·  试建物资不存档  ·  M " + ("开启声音" if muted else "静音")
	print("[LIVE] ready mode=OUTPOST muted=", muted)
