extends Node2D
## 精英的护盾由薄金环与六片内旋的隔热甲组成，层次低于弹幕与机体。

var _radius := 80.0
var _thickness := 20.0
var _phase := 0.0
var _plates := Node2D.new()
var _glints := Node2D.new()

func _init() -> void:
	# 让画布保留圆弧。只有装甲和高光共用逐帧旋转，外环仍跟随机体。
	_plates.name = "Plates"
	_glints.name = "Glints"
	_plates.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	_plates.draw.connect(_draw_plates)
	_glints.draw.connect(_draw_glints)
	add_child(_plates)
	_plates.add_child(_glints)
	set_color(Color(1.0, 0.7, 0.15, 0.5))

func _process(delta: float) -> void:
	if visible:
		_phase = fposmod(_phase + delta * 0.28, TAU)
		_plates.rotation = _phase

func setup(r: float, col: Color, thick: float = 20.0) -> void:
	set_color(col)
	if _radius == r and _thickness == thick:
		return
	_radius = r
	_thickness = thick
	queue_redraw()
	_plates.queue_redraw()
	_glints.queue_redraw()

func set_color(col: Color) -> void:
	# self_modulate 只影响当前层，亮边不再乘一次装甲底色。
	self_modulate = col
	_plates.self_modulate = col
	_glints.self_modulate = Color(col.lerp(Color("#fff3c1"), 0.44), col.a)

func _draw() -> void:
	draw_arc(Vector2.ZERO, _radius, 0, TAU, 64, Color(1, 1, 1, 0.15), _thickness * 0.55)
	draw_arc(Vector2.ZERO, _radius, 0, TAU, 64, Color.WHITE, 1.7, true)

func _draw_plates() -> void:
	for i in 6:
		var a := i * PI / 3.0
		_plates.draw_arc(Vector2.ZERO, _radius - 5, a, a + 0.51, 12, Color(1, 1, 1, 0.4), 3.0)

func _draw_glints() -> void:
	for i in 6:
		var a := i * PI / 3.0
		_glints.draw_arc(Vector2.ZERO, _radius, a + 0.36, a + 0.64, 7, Color.WHITE, 2.6, true)
		var axis := Vector2.from_angle(a + 0.64)
		_glints.draw_line(axis * _radius, axis * (_radius - 6) - axis.orthogonal() * 3.0, Color.WHITE, 1.8)
