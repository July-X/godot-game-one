extends Node2D

var _age: float = 0.0
var _duration: float = 0.48
var _fragments: Array[Dictionary] = []
var _flecks := PackedVector2Array()
var _spread := 1.0
var _mothership_release := false
var _closed_ring := false
var _ring_radius := 0.0

func setup_mothership_release(closed_ring := false) -> void:
	_begin(72.0, Color(0.45, 0.66, 0.80, 0.6), 24, false, true, closed_ring)

func setup(radius: float, color: Color, count: int = 18, compact := false) -> void:
	_begin(radius, color, count, compact, false, false)

func _begin(radius: float, color: Color, count: int, compact: bool, mothership: bool, closed_ring: bool) -> void:
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	_age = 0.0
	_mothership_release = mothership
	_closed_ring = closed_ring
	_ring_radius = radius
	_duration = 0.32 if mothership else (0.23 if compact else 0.48)
	_spread = 0.22 if mothership else (0.14 if compact else 1.0)
	_fragments.clear()
	_flecks.clear()
	# 保留原来每片的五次取样，避免改变后续关卡的随机序列。细节复用这组数据。
	for i in range(count):
		var a: float = TAU * float(i) / float(count) + randf_range(-0.12, 0.12)
		_fragments.append({
			"angle": a,
			"speed": randf_range(90.0, 210.0),
			"radius": radius + randf_range(-8.0, 8.0),
			"length": randf_range(12.0, 28.0),
			"color": color.lightened(randf_range(0.0, 0.35)),
		})
	if compact:
		# 六个余烬沿用原爆点的随机取样，与盾片同画在一个节点里。
		for i in 6:
			_flecks.append(Vector2(randf_range(-30, 30), randf_range(-30, 30)))
	queue_redraw()

func _process(delta: float) -> void:
	_age += delta
	if _age >= _duration:
		queue_free()
		return
	queue_redraw()

func _draw() -> void:
	var t: float = clampf(_age / _duration, 0.0, 1.0)
	var alpha: float = 1.0 - t
	for i in _fragments.size():
		var frag := _fragments[i]
		var angle: float = frag.angle
		var dir := Vector2.from_angle(angle)
		var distance: float = frag.speed * t * _spread
		var c: Color = frag.color
		c.a *= 1.0 - t * t
		if _closed_ring:
			if i % 2 == 0:
				var radius := _ring_radius + distance
				var extent := lerpf(0.18, 0.045, t)
				draw_arc(Vector2.ZERO, radius, angle - extent, angle + extent, 6, c, 3.0, true)
				draw_arc(Vector2.ZERO, radius + 1.0, angle - extent, angle, 4, c.lightened(0.65), 1.0)
			else:
				var spark := dir * (_ring_radius + distance * 1.5)
				_draw_chip(spark, angle + t * 3, 4.0 * alpha, c)
		else:
			var p1: Vector2 = dir * (float(frag.radius) + distance)
			var p2 := p1 + dir * float(frag.length) * (1.0 + t) * sqrt(_spread)
			draw_line(p1, p2, Color(c, c.a * 0.66), 1.0 + alpha)
			_draw_chip(p2, angle + (1 if i % 2 else -1) * t * 2.6, 5.0 * alpha, c)
			if i % 3 == 0:
				var gleam := p2 + dir * (3 + t * 9)
				draw_rect(Rect2(gleam.round(), Vector2(2, 2)), c.lightened(0.48))
	if _mothership_release:
		return
	var ring_color := Color(1.0, 0.72, 0.18, 0.35 * alpha)
	# 盾环先裂开，再从缺口向两侧消退。避免让玩家误读为护盾已恢复。
	for i in 8:
		var angle := i * TAU / 8.0
		draw_arc(Vector2.ZERO, _ring_radius + 70.0 * t * _spread, angle,
			angle + 0.68 * alpha, 7, ring_color, 8.0 * alpha * _spread + 1.0)
	for fleck in _flecks:
		draw_rect(Rect2((fleck * (1.0 + t)).round(), Vector2(3, 2)), Color(1.0, 0.82, 0.45, alpha))


func _draw_chip(at: Vector2, angle: float, length: float, tone: Color) -> void:
	if length < 0.5:
		return
	var edge := Vector2.from_angle(angle) * length
	var shoulder := at + edge.orthogonal() * 0.75
	draw_colored_polygon(PackedVector2Array([at - edge, at + edge, shoulder]), tone)
	draw_line(shoulder, at + edge, tone.lightened(0.7), 1.0)
