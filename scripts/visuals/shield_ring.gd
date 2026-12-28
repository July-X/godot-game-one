extends Node2D
## 护盾像两片弧翼护住机腹。弧长随耐久收短，保留机头、尾喷和中心的视野。
const RADIUS := 39.0
const CENTER := Vector2(0, 2)
const SETTLE_TIME := 0.22
var _strength := 0.0
var _age := 0.0
var _rim := Color("#6fd6ff")
var _left := Node2D.new()
var _right := Node2D.new()
var _tips := Node2D.new()

func _init() -> void:
	# 反光绕护盾中心滑动。低耐久时可能经过两端，保留端线最后绘制的顺序。
	_left.name = "LeftGlint"
	_right.name = "RightGlint"
	_tips.name = "Tips"
	for glint in [_left, _right]:
		glint.position = CENTER
		glint.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
		glint.draw.connect(_draw_glint.bind(glint))
		add_child(glint)
	_tips.draw.connect(_draw_tips)
	add_child(_tips)

func setup(layers: int, maximum: int, second: bool) -> void:
	_strength = clampf(float(layers) / maxi(1, maximum), 0.0, 1.0)
	_rim = Color("#c4a3ff") if second else Color("#6fd6ff")
	z_index = -1
	_refresh_shape()
	_update_glints()

func _refresh_shape() -> void:
	queue_redraw()
	_left.queue_redraw()
	_right.queue_redraw()
	_tips.queue_redraw()

func _process(delta: float) -> void:
	var settling := _age < SETTLE_TIME
	_age += delta
	# 跨过收拢终点的一帧还要画一次，确保不会停在略大的半径上。
	if settling:
		_refresh_shape()
	_update_glints()

func _update_glints() -> void:
	var phase := fposmod(_age * 0.59, 1.0)
	var angle := (phase - 0.5) * _arc() * 1.7
	_left.rotation = PI - angle
	_right.rotation = angle
	var ink := Color(Color.WHITE, sin(phase * PI) * 0.92)
	_left.self_modulate = ink
	_right.self_modulate = ink

func _arc() -> float:
	return 0.22 + _strength * 0.90

func _settle() -> float:
	return pow(1.0 - minf(_age / SETTLE_TIME, 1.0), 2)

func _draw() -> void:
	if _strength <= 0.0:
		return
	var settle := _settle()
	var radius := RADIUS + settle * 4
	var arc := _arc()
	for axis: float in [PI, 0.0]:
		draw_arc(CENTER, radius - 1.8, axis - arc, axis + arc, 24, Color(_rim, 0.09 + settle * 0.12), 7.5)
		draw_arc(CENTER, radius, axis - arc, axis + arc, 24, Color(_rim, 0.66), 1.6, true)
		draw_arc(CENTER, radius - 4.5, axis - 0.25, axis + 0.25, 8, Color(_rim, 0.48), 1.0)

func _draw_glint(glint: Node2D) -> void:
	if _strength > 0.0:
		glint.draw_arc(Vector2.ZERO, RADIUS + _settle() * 4, -0.10, 0.10, 6, Color.WHITE, 2.0, true)

func _draw_tips() -> void:
	if _strength <= 0.0:
		return
	var radius := RADIUS + _settle() * 4
	for axis: float in [PI, 0.0]:
		for tip in [axis - _arc(), axis + _arc()]:
			var normal := Vector2.from_angle(tip)
			_tips.draw_line(CENTER + normal * (radius - 3.0), CENTER + normal * (radius + 1.0),
				Color(_rim, 0.95), 2.0)
