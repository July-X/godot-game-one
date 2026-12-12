extends Node2D
## 精英的护盾由薄金环与六片内旋的隔热甲组成，层次低于弹幕与机体。

var _radius: float = 80.0
var _color: Color = Color(1.0, 0.7, 0.15, 0.5)
var _thickness: float = 20.0
var _phase := 0.0

func _process(delta: float) -> void:
	if visible:
		_phase = fposmod(_phase + delta * 0.28, TAU)
		queue_redraw()

func setup(r: float, col: Color, thick: float = 20.0) -> void:
	_radius = r
	_color = col
	_thickness = thick
	queue_redraw()

func set_color(col: Color) -> void:
	_color = col
	queue_redraw()

func _draw() -> void:
	if _color.a <= 0.0:
		return
	var lit := _color.lerp(Color("#fff3c1"), 0.44)
	lit.a = _color.a
	draw_arc(Vector2.ZERO, _radius, 0, TAU, 64, Color(_color, _color.a * 0.15), _thickness * 0.55)
	draw_arc(Vector2.ZERO, _radius, 0, TAU, 64, _color, 1.7, true)
	for i in 6:
		var a := _phase + i * PI / 3.0
		draw_arc(Vector2.ZERO, _radius - 5, a, a + 0.51, 12, Color(_color, _color.a * 0.4), 3.0)
		draw_arc(Vector2.ZERO, _radius, a + 0.36, a + 0.64, 7, lit, 2.6, true)
		var axis := Vector2.from_angle(a + 0.64)
		draw_line(axis * _radius, axis * (_radius - 6) - axis.orthogonal() * 3.0, lit, 1.8)
