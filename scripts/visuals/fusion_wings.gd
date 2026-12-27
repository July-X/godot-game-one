extends Node2D
## 合体左右炮架随驾驶员转动，射线在发射瞬间锁定世界坐标。
const BLUE := Color("#46ccff")
const VIOLET := Color("#ae7dff")
const GOLD := Color("#ffbc57")
const STEEL := Color("#192743")
const FLASH := 0.26
var energy := 0.0
var _driver: Node2D
var _age := 0.0
var _boost := 0.0
var _beam := 0.0
var _power := 0.0
var _origin := Vector2.ZERO
var _target := Vector2.ZERO
var _arrival := Vector2.ZERO
var _wing_texture: Texture2D
var _wing_scale := Vector2.ONE
var _wing_angle := 0.0
var _muzzles := PackedVector2Array()

func _ready() -> void:
	z_index = -1
	set_process(false)

func mount(driver: Node2D, gunner: Node2D) -> void:
	_driver = driver
	_driver.get_node("FlightWake").set_shared_hull(true)
	var sprite := gunner.get_node("Sprite2D") as Sprite2D
	_arrival = to_local(gunner.global_position)
	_wing_angle = gunner.rotation
	_wing_texture = sprite.texture
	_wing_scale = sprite.scale
	_age = 0.0
	energy = 1.0
	set_process(true)

func unmount() -> void:
	if is_instance_valid(_driver):
		_driver.get_node("FlightWake").set_shared_hull(false)
	_driver = null
	_wing_texture = null
	_boost = 0.0
	queue_redraw()

func clear_effects() -> void:
	unmount()
	_beam = 0.0
	set_process(false)

func boost() -> void:
	_boost = 0.32

func fire(target: Vector2, strength: float) -> void:
	if not is_instance_valid(_driver):
		return
	_power = strength
	_beam = FLASH
	_origin = to_local(_driver.global_position)
	_muzzles.clear()
	for side: float in [-1, 1]:
		_muzzles.append(_origin + Vector2(42 * side, -38).rotated(_driver.rotation))
	_target = to_local(target)
	SFX.play_cannon(strength)
	queue_redraw()

func _process(delta: float) -> void:
	_age += delta
	_boost = maxf(0.0, _boost - delta)
	_beam = maxf(0.0, _beam - delta)
	queue_redraw()
	if not is_instance_valid(_driver) and _beam == 0:
		set_process(false)

func _draw() -> void:
	if _beam > 0.0:
		_draw_beam()
	if not is_instance_valid(_driver):
		return
	var center := to_local(_driver.global_position)
	var open := smoothstep(0.0, 0.34, _age)
	if open < 1.0 and _wing_texture:
		_draw_arrival(center, open)
	var offset := 36.0 * (1.0 - open)
	for side: float in [-1, 1]:
		var base := center + Vector2(side * offset, offset * 0.6 + _beam * 21).rotated(_driver.rotation)
		draw_set_transform(base, _driver.rotation, Vector2(side, 1.0))
		_draw_fin(BLUE if side < 0 else VIOLET)
	draw_set_transform(Vector2.ZERO)
	if _boost > 0.0 or open < 1.0:
		var ratio := maxf(_boost / 0.32, 1.0 - open)
		for side: float in [0, PI]:
			draw_arc(center, 39 + ratio * 46, side + 0.2, side + 2.94, 24, Color(BLUE, ratio * 0.8), 2)

func _draw_arrival(center: Vector2, progress: float) -> void:
	# 僚机已经退出碰撞。只画半透明的合体路径，不让它看起来还在受击。
	var arc := _arrival.lerp(center, 0.5) + Vector2.DOWN * minf(92, _arrival.distance_to(center) * 0.28)
	var start := _arrival.bezier_interpolate(arc, arc, center, progress)
	for i in range(4, -1, -1):
		var t := maxf(0.0, progress - i * 0.045)
		var point := _arrival.bezier_interpolate(arc, arc, center, t)
		var angle := lerp_angle(_wing_angle, _driver.rotation, t)
		draw_set_transform(point, angle, _wing_scale * (1.0 - t * 0.42))
		draw_texture(_wing_texture, -_wing_texture.get_size() * 0.5,
			Color(VIOLET, (0.74 if i == 0 else 0.2) * (1.0 - progress)))
	draw_set_transform(Vector2.ZERO)
	draw_line(start, center, Color(VIOLET, 0.55 * (1.0 - progress)), 1.5)

func _draw_fin(ink: Color) -> void:
	# 切面、反推喷口和三格弹仓共用同一局部坐标，另一翼镜像绘制。
	var outline := PackedVector2Array([Vector2(12, 7), Vector2(32, -9), Vector2(42, -41),
		Vector2(48, -33), Vector2(48, -6), Vector2(62, 12), Vector2(56, 34),
		Vector2(38, 22), Vector2(32, 29), Vector2(18, 18), Vector2(12, 7)])
	draw_colored_polygon(outline, STEEL)
	draw_polyline(outline, ink.darkened(0.16), 1.6)
	draw_colored_polygon([Vector2(22, 8), Vector2(36, -6), Vector2(42, -36),
		Vector2(44, 4), Vector2(33, 14)], ink)
	draw_colored_polygon([Vector2(44, 1), Vector2(59, 13), Vector2(55, 27)], ink.darkened(0.36))
	draw_polyline([Vector2(35, -4), Vector2(42, -36), Vector2(43, -14)], Color.WHITE, 2)
	draw_line(Vector2(31, 16), Vector2(43, 6), Color("#071122"), 6)
	for i in 3:
		var p := Vector2(31 + i * 5, 16 - i * 4)
		draw_line(p, p + Vector2(2, 3), GOLD if energy * 3.0 >= i + 1 else ink.darkened(0.6), 3)
	var exhaust := 42 + 4 * sin(_age * 38) + 38 * _boost
	draw_colored_polygon([Vector2(45, 26), Vector2(53, 30), Vector2(50, exhaust)], Color(ink, 0.8))
	draw_line(Vector2(49, 28), Vector2(50, exhaust - 6), Color.WHITE, 2)
	if energy >= 1.0:
		draw_line(Vector2(42, -44), Vector2(42, -28), GOLD, 2.5)
		draw_line(Vector2(38, -38), Vector2(46, -38), Color.WHITE, 1.5)

func _draw_beam() -> void:
	var axis := _origin.direction_to(_target)
	if axis.is_zero_approx():
		return
	var fade := sqrt(_beam / FLASH)
	var width := 2.0 + 7.0 * _power
	var cross := axis.orthogonal()
	draw_line(_origin, _target, Color(VIOLET, fade * 0.23), width * 3.6)
	for side: float in [-1, 1]:
		var shift := cross * width * side
		var tint := BLUE if side < 0 else VIOLET
		draw_polyline([_muzzles[0 if side < 0 else 1], _origin.lerp(_target, 0.16) + shift,
			_origin.lerp(_target, 0.81) + shift, _target], Color(tint, fade), 3.5 * fade)
	draw_line(_origin, _target, Color(Color.WHITE, fade), width * fade)
	for i in 12:
		var ray := Vector2.from_angle(i * TAU / 12)
		var start := _target + ray * (1.0 - fade) * 43.0
		draw_line(start, start + ray * (16 + 22 * (i % 2)) * fade, Color(GOLD, fade), 2.6)
