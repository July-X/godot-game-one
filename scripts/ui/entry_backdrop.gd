extends Control
## 同一张宽幅原画向上下留出裁切余量。近景飞行只用本机时间，避免吃掉开局随机数。
const SKY := preload("res://assets/background/eclipse.png")
const SWIFT := preload("res://assets/sprites/ui/swift_flyby.png")
const PLUME := preload("res://assets/sprites/ui/ion_trail.png")
const LIVERY := preload("res://scripts/ui/flyby_paint.gdshader")
const NOZZLES := [Vector2(129, 112), Vector2(152, 147)]
const GLINTS := [Vector2(503, 83), Vector2(387, 154), Vector2(718, 92), Vector2(334, 355)]

var _elapsed := 0.0
var _flyby := false
var formation := false
var _escort := 0.0
var _wingman := Sprite2D.new()
var _lead := Sprite2D.new()

func show_flyby(enabled: bool) -> void:
	_flyby = enabled
	_lead.visible = enabled
	_wingman.visible = enabled and _escort > 0
	if not enabled:
		_escort = 0.0
	set_process(enabled)
	queue_redraw()

func _ready() -> void:
	for ship: Sprite2D in [_wingman, _lead]:
		ship.centered = false
		ship.texture = SWIFT
		add_child(ship)
		for nozzle: Vector2 in NOZZLES:
			var plume := Sprite2D.new()
			plume.centered = false
			plume.texture = PLUME
			plume.offset.y = -24
			plume.position = nozzle
			plume.rotation = PI - 0.46
			plume.show_behind_parent = true
			ship.add_child(plume)
	show_flyby(false)

func update_paint() -> void:
	_lead.material = _finish(false)
	var glow := _finish(true)
	for plume: Sprite2D in _lead.get_children():
		plume.material = glow

func _finish(exhaust: bool) -> ShaderMaterial:
	if FlightPaint.selected == 0:
		return null
	var finish := ShaderMaterial.new()
	finish.shader = LIVERY
	finish.set_shader_parameter("lacquer", FlightPaint.color())
	finish.set_shader_parameter("exhaust", exhaust)
	return finish

func _process(delta: float) -> void:
	_elapsed += delta
	_escort = move_toward(_escort, 1.0 if formation else 0.0, 1.8 * delta)
	queue_redraw()

func _draw() -> void:
	var zoom := maxf(size.x / SKY.get_width(), size.y / SKY.get_height())
	var corner := (size - SKY.get_size() * zoom) * 0.5
	draw_texture_rect(SKY, Rect2(corner, SKY.get_size() * zoom), false)
	if not _flyby:
		draw_rect(Rect2(Vector2.ZERO, size), Color("#04091bb8"))
		return
	var origin := corner + Vector2(0, 95) * zoom
	draw_set_transform(origin, 0, Vector2.ONE * zoom)
	for i in GLINTS.size():
		var pulse := 0.5 + 0.5 * sin(_elapsed * (1.2 + i * 0.36) + i)
		var length := 3.0 + pulse * (22 if i == 0 else 4)
		var at: Vector2 = GLINTS[i]
		var shine := Color(1, 0.94, 0.75, pulse * 0.86)
		draw_line(at - Vector2.RIGHT * length, at + Vector2.RIGHT * length, shine, 1)
		draw_line(at - Vector2.DOWN * length * 0.6, at + Vector2.DOWN * length * 0.6, shine, 1)
	# 让最靠近镜头的碎光越过机翼。窄屏保持标志和按键之间的天空干净。
	for i in 26:
		var t := fposmod(i * 0.619 + _elapsed * (0.08 + 0.017 * (i % 4)), 1.0)
		var pos := Vector2(836 - 510 * t, (i * 103) % 580 - 200 + 252 * t)
		var tail := Vector2(-2, 1) * (1 + i % 5)
		draw_line(pos, pos + tail, Color(0.65, 0.86, 1.0, 0.46 * sin(t * PI)), 1)
	var drift := Vector2(2.0 * cos(_elapsed * 0.84), 3.5 * sin(_elapsed * 1.18))
	_wingman.visible = _escort > 0.0
	if _wingman.visible:
		var progress := 1.0 - pow(1.0 - _escort, 3.0)
		var flank := Vector2(395, 102) + Vector2(-122, 61) * (1.0 - progress)
		_wingman.modulate = Color(0.86, 0.68, 1.0, _escort)
		_place_swift(_wingman, origin, flank - drift, zoom, 0.36)
	_place_swift(_lead, origin, Vector2(382, 138) + drift, zoom, 1.0)

func _place_swift(ship: Sprite2D, origin: Vector2, pos: Vector2, zoom: float, factor: float) -> void:
	ship.position = origin + pos.round() * zoom
	ship.scale = Vector2.ONE * factor * zoom
	for i in NOZZLES.size():
		var length := 0.93 + sin(15.0 * _elapsed + i) * 0.037 + i * 0.14
		ship.get_child(i).scale.x = length
