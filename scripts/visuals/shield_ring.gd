extends Node2D
## 护盾像两片弧翼护住机腹。弧长随耐久收短，保留机头、尾喷和中心的视野。
const RADIUS := 39.0
var _strength := 0.0
var _age := 0.0
var _rim := Color("#6fd6ff")

func setup(layers: int, maximum: int, second: bool) -> void:
	_strength = clampf(float(layers) / maxi(1, maximum), 0.0, 1.0)
	_rim = Color("#c4a3ff") if second else Color("#6fd6ff")
	z_index = -1
	queue_redraw()

func _process(delta: float) -> void:
	_age += delta
	queue_redraw()

func _draw() -> void:
	if _strength <= 0.0:
		return
	var arc := 0.22 + _strength * 0.90
	var settle := pow(1.0 - minf(_age / 0.22, 1.0), 2)
	var radius := RADIUS + settle * 4
	var center := Vector2(0, 2)
	for side: float in [-1.0, 1.0]:
		var axis := 0.0 if side > 0 else PI
		var start := axis - arc
		var end := axis + arc
		draw_arc(center, radius - 1.8, start, end, 24, Color(_rim, 0.09 + settle * 0.12), 7.5)
		draw_arc(center, radius, start, end, 24, Color(_rim, 0.66), 1.6, true)
		draw_arc(center, radius - 4.5, axis - 0.25, axis + 0.25, 8, Color(_rim, 0.48), 1.0)
		# 沿弧缓慢滑动的短反光，收尾朝向机尾。
		var phase := fposmod(_age * 0.59, 1.0)
		var angle := axis + side * (phase - 0.5) * arc * 1.7
		draw_arc(center, radius, angle - 0.10, angle + 0.10, 6,
			Color(Color.WHITE, sin(phase * PI) * 0.92), 2.0, true)
		for tip in [start, end]:
			var normal := Vector2.from_angle(tip)
			draw_line(center + normal * (radius - 3.0), center + normal * (radius + 1.0),
				Color(_rim, 0.95), 2.0)
