extends Button

enum Emblem { NONE, SOLO, DUO, ORBIT, PAINT, OUTPOST, RECORDS }

@export var detail := "":
	set(value):
		detail = value
		if is_node_ready():
			_note.text = detail
@export var emblem := Emblem.NONE
var _note := Label.new()

func _ready() -> void:
	if emblem != Emblem.NONE:
		theme_type_variation = &"FlightCard"
		focus_entered.connect(_sync_ink)
		focus_exited.connect(_sync_ink)
	elif theme_type_variation.is_empty():
		theme_type_variation = &"EntryCard"
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	clip_text = true
	custom_minimum_size.y = maxf(custom_minimum_size.y, 72.0)
	_note.text = detail
	_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_note.add_theme_font_size_override("font_size", 14)
	add_child(_note)
	_note.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_note.offset_left = 78 if emblem != Emblem.NONE else 18
	_note.offset_right = -46 if emblem != Emblem.NONE else -16
	_note.offset_top = -32
	_note.offset_bottom = -9
	_sync_ink()

func _sync_ink() -> void:
	# A tap can give a Button keyboard focus while leaving the gold focus style hidden.
	var lit := has_focus(true) and emblem != Emblem.NONE
	if emblem != Emblem.NONE:
		var ink := Color("#10182b") if lit else Color("#f5faff")
		add_theme_color_override("font_hover_color", ink)
		add_theme_color_override("font_pressed_color", ink)
	_note.add_theme_color_override("font_color", Color("#453425") if lit else Color("#b1c6dd"))
	queue_redraw()

func _draw() -> void:
	if emblem == Emblem.NONE:
		return
	var ink := Color("#1b2133") if has_focus(true) else Color("#a5d9ee")
	var at := Vector2(36, size.y * 0.5)
	match emblem:
		Emblem.SOLO:
			_wing(at, 1.0, ink)
		Emblem.DUO:
			_wing(at + Vector2(-9, 5), 0.61, ink)
			_wing(at + Vector2(8, -6), 0.65, ink)
		Emblem.ORBIT:
			draw_arc(at, 13, -0.8, TAU - 1.15, 32, ink, 2, true)
			draw_circle(at, 4, ink)
			draw_line(at + Vector2(-17, 10), at + Vector2(17, -10), ink, 2, true)
			draw_circle(at + Vector2(10, -9), 3, ink)
		Emblem.PAINT:
			for i in range(1, FlightPaint.NAMES.size()):
				var x := Vector2((i - 2.5) * 10, 0)
				var pigment: Color = FlightPaint.COLORS[i] if FlightPaint.available(i) else Color("#3e5369")
				var stripe := PackedVector2Array()
				for corner: Vector2 in [Vector2(0,-12), Vector2(7,-12), Vector2(0,10), Vector2(-7,10)]:
					stripe.append(at + x + corner)
				draw_colored_polygon(stripe, pigment)
				if FlightPaint.selected == i:
					draw_line(at + x + Vector2(-6, 14), at + x + Vector2(0, 14), ink, 2)
		Emblem.OUTPOST:
			draw_line(at - Vector2(0, 18), at + Vector2(0, 15), ink, 3)
			for side in [-1, 1]:
				draw_rect(Rect2(at.x+side*15-5, at.y-8, 10, 16), ink, false, 2)
				draw_line(at, at + Vector2(side * 14, 0), ink, 2)
			for y in [-10, -5, 6]:
				draw_rect(Rect2(at.x-6, at.y+y, 12, 3), ink)
		Emblem.RECORDS:
			var gold := ink if has_focus(true) else Color("#ffd075")
			draw_rect(Rect2(at + Vector2(-11, -14), Vector2(22, 14)), gold)
			draw_rect(Rect2(at + Vector2(-7, 0), Vector2(14, 5)), gold)
			draw_rect(Rect2(at + Vector2(-3, 5), Vector2(6, 7)), gold)
			draw_rect(Rect2(at + Vector2(-10, 12), Vector2(20, 4)), gold)
			for side in [-1, 1]:
				draw_rect(Rect2(at + Vector2(side * 14 - 4, -10), Vector2(8, 10)), gold, false, 3)
	draw_line(Vector2(64, 15), Vector2(64, size.y - 15), Color(ink, 0.3), 1)
	var arrow := Vector2(size.x - 26, at.y)
	draw_polyline([arrow - Vector2(5, 7), arrow + Vector2(2, 0), arrow + Vector2(-5, 7)], ink, 2, true)

func _wing(at: Vector2, factor: float, ink: Color) -> void:
	var wing := PackedVector2Array()
	for point: Vector2 in [Vector2(0, -17), Vector2(4, -3), Vector2(15, 10), Vector2(4, 6),
			Vector2(0, 12), Vector2(-4, 6), Vector2(-15, 10), Vector2(-4, -3)]:
		wing.append(at + point * factor)
	draw_colored_polygon(wing, ink)
	draw_line(at + Vector2(-3, 15)*factor, at + Vector2(3, 15)*factor, ink, 2)
