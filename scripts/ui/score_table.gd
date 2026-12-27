extends VBoxContainer
## 结算和首页共用。只在打开时创建行，战斗中的实时积分仍由 HUD 绘制。
const HEADINGS := ["名次", "总分", "等级", "P1", "P2", "结束时间"]
const WIDTHS := [66, 146, 65, 122, 122, 173]
const GOLD := Color("#ffcd73")
const INK := Color("#e5f1ff")
const MUTED := Color("#96b5d1")
const MEDALS := [GOLD, Color("#cae5ff"), Color("#e8a180")]

func refresh(current_rank := 0) -> void:
	for old in get_children():
		remove_child(old)
		old.queue_free()
	var entries := Leaderboard.get_entries()
	if entries.is_empty():
		var empty := Label.new()
		empty.custom_minimum_size.y = 110
		empty.text = "还没有战绩，完成一场普通对局即可上榜"
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		empty.add_theme_color_override("font_color", MUTED)
		add_child(empty)
	else:
		_row(HEADINGS, 0, false)
		for i in entries.size():
			var row := entries[i]
			var pilots: Dictionary = row.players
			_row(["%02d" % (i + 1), str(row.score), str(row.level),
				str(pilots.get("1", row.score)), str(pilots.get("2", "—")), row.time],
				i + 1, current_rank == i + 1)
	if Leaderboard.save_error:
		var notice := Label.new()
		notice.text = "战绩仅在本次运行中保留"
		notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		notice.add_theme_color_override("font_color", GOLD)
		add_child(notice)

func _row(values: Array, rank: int, current: bool) -> void:
	var line := HBoxContainer.new()
	line.custom_minimum_size.y = 28 if rank == 0 else 27
	line.add_theme_constant_override("separation", 0)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := Color("#172c45") if rank == 0 else Color("#102239") if rank % 2 else Color("#0a192e")
	line.draw.connect(func():
		line.draw_rect(Rect2(Vector2.ZERO, line.size), Color("#44351f") if current else bg)
		if current:
			line.draw_rect(Rect2(0, 0, 4, line.size.y), GOLD))
	for i in values.size():
		var cell := Label.new()
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.text = values[i]
		cell.clip_text = true
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.size_flags_stretch_ratio = WIDTHS[i]
		cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var ink := MUTED if rank == 0 or i == 5 else INK
		if rank > 0 and rank <= MEDALS.size() and i == 0:
			ink = MEDALS[rank - 1]
		if current or (rank == 1 and i == 1):
			ink = GOLD
		cell.add_theme_color_override("font_color", ink)
		var font_size := 16 if rank == 0 or i == 5 else 19 if i == 1 else 17
		cell.add_theme_font_size_override("font_size", font_size)
		cell.resized.connect(_fit_number.bind(cell, font_size))
		line.add_child(cell)
	add_child(line)

func _fit_number(cell: Label, normal: int) -> void:
	if cell.size.x <= 0.0:
		return
	var font := cell.get_theme_font("font")
	var wanted := font.get_string_size(cell.text, HORIZONTAL_ALIGNMENT_LEFT, -1, normal).x
	var adjusted := clampi(floori(normal * (cell.size.x - 4) / maxf(wanted, 1.0)), 9, normal)
	if cell.get_theme_font_size("font_size") != adjusted:
		cell.add_theme_font_size_override("font_size", adjusted)
