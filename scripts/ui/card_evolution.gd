extends Label
## 预告是原按钮的一部分。选卡期间允许拾取补给，但不允许预告接管手指。
const SHORT_BASE := {
	"pierce": "子弹穿过前排",
	"splash": "击中时波及近邻",
	"graze_focus": "擦弹感应圈 +8",
}
var _new: Array[Dictionary]
var _base := ""
var _id := ""

func _init() -> void:
	name = "Evolution"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_theme_color_override("font_color", Color("#ffda80"))
	add_theme_color_override("font_outline_color", Color("#0b1324"))
	add_theme_constant_override("outline_size", 4)
	add_theme_constant_override("line_spacing", 0)

func refresh(card_id: String, pid: int, description: String) -> void:
	_new = GameState.preview_evolutions(card_id, pid)
	_base = description
	_id = card_id
	visible = not _new.is_empty()
	var button := get_parent() as Button
	button.tooltip_text = description
	for evo in _new:
		button.tooltip_text += "\n触发%s · %s" % [evo.name, evo.desc]

func arrange(desc: Label, width: float, height: float, compact: bool, short_view: bool) -> void:
	desc.text = _base
	desc.show()
	if not visible:
		return
	var tight := short_view or compact or width < 246
	var lines := PackedStringArray()
	for evo in _new:
		var prefix := "" if tight else "触发"
		var effect: String = evo.effect
		if tight and evo.id == GameState.EVOLUTION_GRAZE_FIRERATE:
			effect = "擦弹加速"
		if tight and evo.id == GameState.EVOLUTION_PIERCE_HOMING:
			effect = "贯穿 +1"
		lines.append("%s%s · %s" % [prefix, evo.name, effect])
	text = "\n".join(lines)
	var px := 15 if tight else 17 if _new.size() > 1 else 19
	var font := get_theme_font("font")
	var room := width - 16.0
	for line in lines:
		while px > 12 and font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > room:
			px -= 1
	add_theme_font_size_override("font_size", px)
	var block := get_minimum_size().y
	position = Vector2(8 if tight else 14, height - block - (3 if tight else 7))
	size = Vector2(room, block)
	# 最矮画幅只有两行说明。双进化的第一条已写出贯穿效果，完整说明保留在提示中。
	if (short_view and _new.size() > 1) or compact:
		desc.hide()
		return
	if tight or _new.size() > 1:
		desc.text = SHORT_BASE.get(_id, _base)
		if short_view:
			desc.add_theme_font_size_override("font_size", 14)
			desc.position.y = 32.0
		elif _new.size() > 1:
			desc.add_theme_font_size_override("font_size", 16)
			desc.position.y = 52.0
	desc.size.y = maxf(1, position.y - desc.position.y)
