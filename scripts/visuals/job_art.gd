extends RefCounted
## Pixel cargo, magnetic catches and relay beacons. Drawn beneath the ships and all live rounds.
const INK := Color("#090f25")
const STEEL := Color("#384663")
const PLATE := Color("#9db5cb")
const REPAIR := Color("#52f0eb")
const BOOST := Color("#ffae48")
const RELAY := Color("#91fba3")
const LOCK := Color("#ffbd6d")
const BRIGHT := Color("#f2fff6")

static func _box(canvas: Node2D, x: int, y: int, w: int, h: int, ink: Color) -> void:
	canvas.draw_rect(Rect2(x, y, w, h), ink)

static func _tag(canvas: Node2D, text: String, color: Color, y := 56) -> void:
	var font := ThemeDB.fallback_font
	var at := Vector2(-70, y)
	canvas.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, 140, 17, 5, INK)
	canvas.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, 140, 17, color)

static func crate(canvas: Node2D, at: Vector2, is_boost: bool, ratio: float, flash: float, lock: bool) -> void:
	canvas.draw_set_transform(at.round())
	var tint := LOCK if lock else BOOST if is_boost else REPAIR
	var top := PLATE.lerp(BRIGHT, flash)
	var edge := STEEL.lerp(tint, 0.28)
	# Seven-pixel deep keel, two mounting rails and a recessed, luminous badge.
	_box(canvas, -30, -17, 60, 41, INK)
	_box(canvas, -23, -24, 46, 54, INK)
	_box(canvas, -25, 12, 50, 11, edge.darkened(.28))
	_box(canvas, -19, 22, 38, 5, STEEL)
	_box(canvas, -23, -17, 46, 35, top)
	_box(canvas, -19, -21, 38, 6, top)
	_box(canvas, -20, -14, 40, 30, edge)
	_box(canvas, -14, -14, 28, 28, INK.lerp(tint, .12 + flash * .65))
	_box(canvas, -19, -21, 38, 3, BRIGHT)
	for side in [-1, 1]:
		var x: int = side * 24 - 3
		_box(canvas, x, -14, 6, 34, edge)
		_box(canvas, x, -14, 6, 6, tint)
		_box(canvas, x, -5, 6, 12, top)
		_box(canvas, x, 10, 6, 4, tint)
		_box(canvas, x - 2, -26, 10, 3, tint)
		_box(canvas, x + 1, -26, 4, 7, tint)
	if lock:
		_box(canvas, -9, -9, 18, 18, tint)
		_box(canvas, -5, -5, 10, 10, INK)
		_box(canvas, -12, -2, 24, 4, BRIGHT)
	elif is_boost:
		for n in 4:
			_box(canvas, -1 - n * 3, -12 + n * 3, 8, 3, tint)
			_box(canvas, 3 - n * 3, n * 3, 7 - n, 3, tint)
		_box(canvas, -10, -2, 20, 4, BRIGHT)
	else:
		_box(canvas, -4, -10, 8, 20, tint)
		_box(canvas, -10, -4, 20, 8, tint)
		_box(canvas, -2, -2, 4, 4, BRIGHT)
	if ratio < .55:
		for n in 4:
			_box(canvas, -18 + n * 3, 17 - n * 2, 4, 4, INK)
	_box(canvas, -24, 31, 48, 8, INK)
	_box(canvas, -22, 33, ceili(44 * ratio), 4, tint)
	if not lock:
		_tag(canvas, "主炮加速" if is_boost else "机体修复", tint, 59)
	canvas.draw_set_transform(Vector2.ZERO)

static func ring(canvas: Node2D, at: Vector2, order: int, active: bool, t: float) -> void:
	canvas.draw_set_transform(at.round())
	var tint := RELAY if active else Color("#7f97b6", .72)
	var radius := 47 if active else 34
	for i in 32:
		if i % 8 == 0 or (not active and i % 2 == 0):
			continue
		var center := (Vector2.from_angle(i * TAU / 32) * radius / 3.0).round() * 3
		var size := Vector2(10, 6) if absf(center.y) > absf(center.x) else Vector2(6, 10)
		var edge := center - size * .5
		canvas.draw_rect(Rect2(edge - Vector2(1, 0), size + Vector2(2, 3)), INK)
		canvas.draw_rect(Rect2(edge, size), BRIGHT if active and (i + int(t * 14)) % 8 < 2 else tint)
	if active:
		for side in [-1, 1]:
			for i in 3:
				var x: int = side * (53 + roundi(3.0 * sin(t * 5)) + i * 4)
				_box(canvas, x - 2, -3 - i * 4, 4, 6 + i * 8, tint)
	if order > 0:
		_tag(canvas, str(order), tint, 6)
	canvas.draw_set_transform(Vector2.ZERO)

static func pod(canvas: Node2D, at: Vector2, released: bool, t: float) -> void:
	if released:
		ring(canvas, at, 0, true, t)
	canvas.draw_set_transform(at.round())
	_box(canvas, -18, -25, 36, 51, INK)
	_box(canvas, -12, -32, 24, 64, INK)
	_box(canvas, -15, -22, 30, 43, PLATE)
	_box(canvas, -9, -29, 18, 6, BRIGHT)
	_box(canvas, -11, -17, 22, 23, STEEL)
	_box(canvas, -8, -14, 16, 15, REPAIR if released else LOCK)
	_box(canvas, -6, -12, 6, 4, BRIGHT)
	_box(canvas, -11, 10, 22, 8, STEEL)
	_box(canvas, -9, 22, 18, 6, REPAIR if released else STEEL)
	if released:
		_tag(canvas, "靠近接应", RELAY, 73)
	canvas.draw_set_transform(Vector2.ZERO)

static func burst(canvas: Node2D, at: Vector2, tint: Color, age: float) -> void:
	var progress := clampf(age / .48, 0, 1)
	for n in 16:
		var dir := Vector2.from_angle(n * TAU / 16 + .2)
		var shift := dir * (20.0 + (1 - pow(1.0 - progress, 3)) * (22 + n % 4 * 10))
		var pos := at + shift + Vector2(0, progress * progress * 24)
		var shape := Vector2(7, 4) if n % 2 else Vector2(4, 6)
		canvas.draw_rect(Rect2(pos.round(), shape), Color(BRIGHT if n % 3 else tint, 1.0 - progress))
