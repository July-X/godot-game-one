extends Node2D
## 扇瓣固定在散射发生点，随弹群展开。短弧故意在弹道处断开，留出观察间隙。

const LIFE := 0.24
var _age := 0.0
var _count: int


func launch(center: Vector2, angle: float, count: int) -> void:
	global_position = center
	rotation = angle
	_count = count
	z_index = -1


func _process(delta: float) -> void:
	_age += delta
	if _age >= LIFE:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	if _count < 1:
		return
	var t := _age / LIFE
	var fade := 1.0 - t
	var radius := 9.0 + 68.0 * (1.0 - pow(1.0 - t, 2.0))
	var step := TAU / _count
	for i in _count:
		var axis := Vector2.from_angle(i * step)
		var side := axis.orthogonal()
		var length := (19.0 if i % 2 == 0 else 11.0) * (1.0 - t)
		var tip := axis * (radius + length)
		var root := axis * radius
		draw_colored_polygon(PackedVector2Array([root - axis * length, root - side * 3,
			tip, root + side * 3]), Color(0.24, 0.61, 1.0, 0.62 * fade))
		draw_line(root, tip, Color(0.82, 1.0, 1.0, fade), 2.0)
		draw_arc(Vector2.ZERO, radius * 0.78, (i + 0.17) * step, (i + 0.83) * step,
			4, Color(0.48, 0.91, 1.0, 0.75 * fade), 1.6)
		if i % 2 == 0:
			draw_arc(Vector2.ZERO, radius * 0.64, (i + 0.18) * step, (i + 1.82) * step,
				6, Color(0.36, 0.58, 1.0, 0.48 * fade), 2.0)
		var chip := axis.rotated(0.16 + 0.25 * t) * (radius + 26.0 * t)
		draw_rect(Rect2(chip.round(), Vector2(2, 2)), Color(0.7, 1.0, 1.0, 1.0 - t))
