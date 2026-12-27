extends Control
## Orbit scene in native atlas pixels. Only working lamps, traffic and gantries animate.
const Station := preload("res://scripts/persistence/outpost.gd")
const ATLAS := preload("res://assets/sprites/ui/outpost.png")
const VIEW := Vector2(400, 236)
const PIVOTS := [Vector2(71, 123), Vector2(329, 123), Vector2(200, 186)]
const TAGS := [Vector2(59, 30), Vector2(341, 30), Vector2(336, 191)]
const COLORS := [Color("#71dfff"), Color("#ffb665"), Color("#5ff6c8")]
const WHITE := Color("#eef7ff")
const GOLD := Color("#ffcd70")
const AQUA := Color("#75f6e5")
const FAINT := Color("#a5bfda")
const DARK := Color("#081226")
const EDGE := Color("#355273")
const STOCK := ["舰芯", "星矿", "钛板", "电池", "货艇"]
var station: Station
var selected := Station.Bay.FORGE
var _time := 0.0
var _animation := 0.0
var _effect_bay := -1
var _upgrade := false

static func caption(canvas: CanvasItem, value: String, at: Vector2, px: int, ink: Color,
		width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var font := ThemeDB.fallback_font
	var base := Vector2(at.x, at.y + (font.get_ascent(px) - font.get_descent(px)) * .5)
	canvas.draw_string(font, base.round(), value, align, width, px, ink)

static func plate(canvas: CanvasItem, rect: Rect2, fill: Color, edge: Color, cut := 8.0) -> void:
	var w := rect.size.x
	var h := rect.size.y
	var verts := PackedVector2Array([Vector2(cut, 0), Vector2(w, 0), Vector2(w, h-cut),
		Vector2(w-cut, h), Vector2(0, h), Vector2(0, cut), Vector2(cut, 0)])
	for i in verts.size():
		verts[i] += rect.position
	canvas.draw_colored_polygon(verts, fill)
	canvas.draw_polyline(verts, edge, 2)

static func stock_icon(canvas: CanvasItem, item: int, center: Vector2, side := 36) -> void:
	var size_px := Vector2.ONE * side
	canvas.draw_texture_rect_region(ATLAS, Rect2((center - size_px * .5).round(), size_px),
		Rect2(208 + item * 20, 668, 20, 20))

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	size = VIEW
	texture_filter = TEXTURE_FILTER_NEAREST

func start_effect(bay: int, upgrade := false) -> void:
	_animation = 1.0
	_effect_bay = bay
	_upgrade = upgrade

func _process(delta: float) -> void:
	var tick := floori(_time * 30)
	_time += delta
	_animation = maxf(0.0, _animation - delta)
	if tick != floori(_time * 30):
		queue_redraw()

func _draw() -> void:
	if not station:
		return
	for i in 24:
		var t := fposmod(_time * .035 + .618 * i, 1.0)
		var at := Vector2(400 - 405 * t, (i * 89) % 194 + 33 * t)
		draw_rect(Rect2(at.round(), Vector2(2, 1)), Color(WHITE, sin(t * PI) * .55))
	draw_texture_rect_region(ATLAS, Rect2(Vector2.ZERO, VIEW), Rect2(Vector2.ZERO, VIEW))
	_beacon(Vector2(199, 7), GOLD, 1.0)
	if station.ships >= Station.RING_AT:
		_orbit(Vector2(200, 24), 42, 10, GOLD, -.22)
		_beacon(Vector2(200 + 42*cos(_time), 24 + 10*sin(_time)).round(), GOLD, .95)
	for bay in Station.BAYS.size():
		_draw_bay(bay)
	for i in mini(3, station.ships):
		var a := _time * (.27 + i * .037) + 2.2 * i
		var pos := Vector2(200 + 175 * sin(a), 114 + 94 * cos(a))
		_freighter(pos, cos(a) < 0, .46 if cos(a) < 0 else .83)

func _beacon(at: Vector2, color: Color, strength: float) -> void:
	var pulse := (.63 + .36 * sin(_time * 4.5)) * strength
	for r in [8, 5, 3]:
		draw_circle(at, r, Color(color, pulse * .24))
	draw_rect(Rect2(at-Vector2.ONE, Vector2(3, 3)), color)
	draw_rect(Rect2(at, Vector2.ONE), Color.WHITE)

func _orbit(center: Vector2, rx: float, ry: float, ink: Color, speed: float) -> void:
	for arc in 6:
		var points := PackedVector2Array()
		for i in 15:
			var a := _time * speed + arc * TAU / 6 + .056 * i
			points.append((center + Vector2(rx * cos(a), ry * sin(a))).round())
		draw_polyline(points, Color(ink, .19), 3)
		draw_polyline(points, ink, 1)
		draw_rect(Rect2(points[-1] - Vector2.ONE, Vector2(2, 2)), WHITE)

func _draw_bay(bay: int) -> void:
	var center: Vector2 = PIVOTS[bay]
	var color: Color = COLORS[bay]
	var staffed := station.workers(bay) > 0
	var lit := selected == bay
	var level := station.levels[bay]
	var frame := Rect2((level - 1) * 144, 236 + bay * 144, 144, 144)
	var running := _animation > 0 and (_effect_bay == bay or (_effect_bay == -1 and staffed))
	if lit:
		_orbit(center + Vector2(0, 12), 69, 29, color, .27)
	var origin := center - Vector2(72, 86)
	draw_texture_rect_region(ATLAS, Rect2(origin, Vector2(144,144)), frame,
		Color.WHITE if lit or staffed else Color("#a6b1c8"))
	if staffed:
		var lamp: Vector2 = [Vector2(81, 34), Vector2(72, 49), Vector2(72, 83)][bay]
		_beacon(origin + lamp, color, 1.5 if running else .8)
		if bay == Station.Bay.FORGE:
			for i in 11:
				var progress := fposmod(.73 * _time + i * .31, 1)
				var pos := origin + lamp + Vector2(sin(7 * progress + i) * 8, -28 * progress)
				draw_rect(Rect2(pos.round(), Vector2.ONE), Color(GOLD, 1.0-progress))
	if station.ships > 0 and bay == Station.Bay.DOCK:
		_freighter(center + Vector2(0, -11), false, .92)
	if running:
		var elapsed := 1.0 - _animation
		for i in 26:
			var a := i * 2.4
			var pos := center + Vector2(51 * cos(a), 18 * sin(a)) - Vector2(0, elapsed * (16 + i * 2))
			draw_rect(Rect2(pos.round(), Vector2(2, 2)), Color(GOLD if _upgrade else color, _animation))
		if _upgrade:
			_orbit(center - Vector2(0, elapsed * 66), 55, 20, Color(GOLD, _animation), -1.0)
	# Keep the leader outside the hull so a selected craft never disappears under its label.
	var anchor: Vector2 = TAGS[bay]
	var end := center + Vector2(0, -60) if bay != Station.Bay.DOCK else center + Vector2(63, 4)
	draw_line(anchor, end, color if lit else FAINT, 1)
	draw_rect(Rect2(end - Vector2.ONE, Vector2(3, 3)), color)

func _freighter(center: Vector2, reverse: bool, factor: float) -> void:
	var direction := -1 if reverse else 1
	var nozzle := center - Vector2(14 * factor * direction, 0)
	var tail := (10 + sin(_time * 12) * 2) * factor * direction
	draw_line(nozzle, nozzle - Vector2(tail, 0), Color("#54bdff"), 2)
	draw_set_transform(center.round(), 0, Vector2(direction, 1) * factor)
	draw_texture_rect_region(ATLAS, Rect2(-19, -11, 38, 22), Rect2(0, 668, 38, 22))
	draw_set_transform(Vector2.ZERO)
