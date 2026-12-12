extends Node2D
## 五种母舰共享机体坐标。挂在机体精灵上，与装甲一起旋转和受击回弹。
const Boss := preload("res://scripts/battle/enemies/boss/boss.gd")
const VENTS := [35.0, 29.0, 24.0, 41.0, 32.0]
const FIRE := Color("#ff682f")
const GOLD := Color("#ffcf77")
@onready var _ship: Boss = get_parent().get_parent()
var _age := 0.0

func _process(delta: float) -> void:
	_age = fposmod(_age + delta, 60.0)
	queue_redraw()

func _draw() -> void:
	if _ship.get_network_health() <= 0:
		return
	var phase := _ship.get_attack_window()
	var charging := phase == Boss.AttackWindow.CHARGING
	var emitting := phase == Boss.AttackWindow.SWEEP or phase == Boss.AttackWindow.HOLD
	var frame := floorf(_age * 30.0) / 30.0
	var pulse := 0.55 + 0.45 * sin(frame * (11.0 if charging else 3.5))
	var vent: float = VENTS[clampi(_ship.get_sprite_variant_id() - 1, 0, VENTS.size() - 1)] - 4.0
	for side: float in [-1.0, 1.0]:
		var at := Vector2(side * 19.5, vent)
		var thrust := 12.0 + 2.4 * sin(frame * 19.0 + side) + (7.0 if emitting else 0.0)
		draw_colored_polygon(PackedVector2Array([at - Vector2(5, 0), at + Vector2(5, 0),
			at + Vector2(0, thrust + 8.0)]), Color(FIRE, 0.22))
		draw_line(at, at + Vector2(0, thrust), Color(FIRE, 0.82), 3.0)
		draw_line(at, at + Vector2(0, thrust * 0.65), GOLD, 1.4)
		for i in 4:
			var t := fposmod(frame * 1.7 + i * 0.25, 1.0)
			var spark := at + Vector2(sin(i * 7.0 + side) * t * 8.0, 8 + t * 23)
			draw_rect(Rect2(spark.round(), Vector2(1.5, 3)), Color(GOLD, (1.0 - t) * 0.72))
		# 充能仅点亮装甲上的导槽，不在炮口外提前画出危险区。
		if charging:
			var conduit := PackedVector2Array([Vector2(side * 33, -23), Vector2(side * 29, 1),
				Vector2(side * 18, 10), Vector2(side * 11, 5)])
			draw_polyline(conduit, Color(FIRE, 0.42), 3.0)
			var t := fposmod(frame * 2.0, 1.0) * 3.0
			var head := conduit[int(t)].lerp(conduit[int(t) + 1], fposmod(t, 1.0))
			draw_circle(head, 2.0, GOLD)
	if _ship.has_impact_shield():
		draw_circle(Vector2.ZERO, 10.0 + pulse * 6.0, Color(FIRE, pulse * 0.17))
		draw_rect(Rect2(-1, -4, 2, 8), Color(GOLD, pulse * 0.86))
	if emitting:
		var port := Vector2(0, -28)
		draw_circle(port, 11.0 + 3.0 * pulse, Color(FIRE, 0.36))
		draw_line(port - Vector2(11, 0), port + Vector2(11, 0), GOLD, 1.7)
		draw_line(port, port + Vector2(0, -16), Color("#fff3b4"), 3.0)
