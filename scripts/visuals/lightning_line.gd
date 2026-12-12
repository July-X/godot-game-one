extends Node2D

var _points: PackedVector2Array = PackedVector2Array()
const DURATION := 0.15
var _lifetime := DURATION

func setup(from: Vector2, to: Vector2) -> void:
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	global_position = from
	z_index = -1
	var segments: int = 7
	var points: PackedVector2Array = [Vector2.ZERO]
	# 主弧保留原本的采样次数，枝杈只由相邻折点派生。
	for i in range(1, segments):
		var t: float = float(i) / (segments - 1)
		var jitter: float = 20.0 * (1.0 - abs(t - 0.5) * 2.0)
		var px: float = from.x + (to.x - from.x) * t + randf_range(-jitter, jitter)
		var py: float = from.y + (to.y - from.y) * t + randf_range(-jitter, jitter)
		points.append(to_local(Vector2(px, py)))
	_points = points

func _process(delta: float) -> void:
	_lifetime -= delta
	if _lifetime <= 0:
		queue_free()
	queue_redraw()

func _draw() -> void:
	if _points.size() < 2:
		return
	var heat := clampf(_lifetime / DURATION, 0.0, 1.0)
	var pulse := smoothstep(0.03, 0.54, heat)
	draw_polyline(_points, Color(0.34, 0.21, 1.0, heat * 0.36), 9.0)
	draw_polyline(_points, Color(0.52, 0.57, 1.0, pulse * 0.9), 3.5)
	draw_polyline(_points, Color(0.88, 1.0, 1.0, pulse), 1.5)
	for i in [1, 3, 5]:
		var root := _points[i]
		var direction := root.direction_to(_points[i + 1])
		var kink := direction.orthogonal() * (9.0 if i == 3 else -9.0)
		var joint := root + 7.0 * direction + kink
		draw_polyline(PackedVector2Array([root, joint, joint + 5.0 * direction,
			joint + 8.0 * direction + kink * 0.7]), Color(0.46, 0.77, 1.0, heat * 0.84), 1.4)
		draw_rect(Rect2(root - Vector2.ONE, Vector2(3, 3)), Color(0.9, 1.0, 1.0, pulse))
