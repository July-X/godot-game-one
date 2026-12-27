extends Control
## Shares the centre of the HUD with warnings. Never captures taps or joystick drags.
const WIDTH := 464.0
const HEIGHT := 56.0
const GOLD := Color("#ffd278")
const DARK := Color("#081426", .93)
var _title := Label.new()
var _manifest := Label.new()
var _countdown := Label.new()
var _ink := Color.WHITE
var _progress := 1.0
var _stamps := 0

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	size = Vector2(WIDTH, HEIGHT)
	hide()
	for label: Label in [_title, _countdown, _manifest]:
		label.mouse_filter = MOUSE_FILTER_IGNORE
		label.add_theme_font_size_override("font_size", 20)
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.clip_text = true
		add_child(label)
	_title.position = Vector2(20, 0)
	_title.size = Vector2(308, 50)
	_countdown.position = Vector2(318, 0)
	_countdown.size = Vector2(48, 50)
	_countdown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_manifest.add_theme_font_size_override("font_size", 16)
	_manifest.position = Vector2(20, 23)
	_manifest.size = Vector2(WIDTH - 38, 25)
	_manifest.hide()

func update_job(job: Node, hud: CanvasLayer) -> void:
	visible = (job.has_notice() and not hud._draft_panel.visible and not hud._game_over_panel.visible
		and not (is_instance_valid(hud._alert_label) and hud._alert_label.visible)
		and not (is_instance_valid(hud._boss_status_root) and hud._boss_status_root.visible))
	if not visible:
		return
	var safe: Rect2 = hud._safe_rect
	var room: float = safe.size.x - 2.0 * (hud._side_width + hud.EDGE_MARGIN + 8)
	var low := room < WIDTH * .76
	if low:
		room = safe.size.x - 2.0 * hud.EDGE_MARGIN
	scale = Vector2.ONE * minf(1.0, room / WIDTH)
	position = Vector2(safe.get_center().x - WIDTH * scale.x * .5,
		hud._local_pilot.get_rect().end.y + 8 if low else safe.position.y + 14).round()
	_title.text = job.message()
	_manifest.text = job.cargo_notice()
	_manifest.visible = not _manifest.text.is_empty()
	_title.size.y = 26 if _manifest.visible else 50
	var seconds: float = job.seconds()
	_countdown.text = "%d 秒" % ceili(seconds) if seconds > 0 else ""
	var ink: Color = job.ink()
	if _ink != ink:
		_ink = ink
		_title.add_theme_color_override("font_color", _ink)
	_progress = job.ratio()
	_stamps = job.stamps()
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(6, 0, WIDTH - 12, HEIGHT), DARK)
	draw_rect(Rect2(0, 6, 6, HEIGHT - 12), DARK)
	draw_rect(Rect2(WIDTH - 6, 6, 6, HEIGHT - 12), DARK)
	draw_rect(Rect2(5, 10, 4, 31), _ink)
	draw_rect(Rect2(14, 48, WIDTH - 28, 4), Color("#294259"))
	draw_rect(Rect2(14, 48, roundf((WIDTH - 28) * _progress), 4), _ink)
	for i in 3:
		var p := Vector2(WIDTH - 70 + i * 23, 15 if _manifest.visible else 25)
		var c := GOLD if i < _stamps else Color("#4d617b")
		draw_colored_polygon(PackedVector2Array([p + Vector2(0,-10), p + Vector2(8,0),
			p + Vector2(0,10), p + Vector2(-8,0)]), c)
		if i >= _stamps:
			draw_rect(Rect2(p - Vector2(3,3), Vector2(6,6)), DARK)
