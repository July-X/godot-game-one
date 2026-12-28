extends Node2D

const Boss = preload("res://scripts/battle/enemies/boss/boss.gd")
const BEAM_SHADER := preload("res://scripts/battle/enemies/boss/boss_laser_beam.gdshader")
const EMBER := Color("#f16c36")
const AMBER := Color("#ffb86b")
const PIXEL := Vector2.ONE * 2.0
const COOL_SECONDS := 0.22
const WIND_DOWN_SECONDS := 2.0
enum VisualMode { CHARGE, BEAM, COOLING }

var authority_boss: Boss
var _mode := VisualMode.CHARGE
var _age := 0.0
var _duration := 0.0
var _travel_time := 0.0
var _beam_start := Vector2.ZERO
var _beam_end := Vector2.ZERO
var _beam_width := 0.0
var _draw_length := 0.0
var _charge_direction := Vector2.ZERO

func _ready() -> void:
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	z_index = -2

func setup_charge(pos: Vector2, duration: float, age := 0.0) -> void:
	_mode = VisualMode.CHARGE
	global_position = pos
	_duration = duration
	_age = age

func setup_beam(from: Vector2, to: Vector2, travel_time: float, width: float, hold_duration: float, age := 0.0) -> void:
	_mode = VisualMode.BEAM
	global_position = from
	global_rotation = from.angle_to_point(to)
	_beam_start = from
	_beam_end = to
	_travel_time = travel_time
	_duration = travel_time + hold_duration
	_beam_width = width
	_age = age
	var beam := ShaderMaterial.new()
	beam.shader = BEAM_SHADER
	beam.set_shader_parameter("outer_radius", width * 0.5)
	beam.set_shader_parameter("core_radius", width * 0.5 * Boss.ULTIMATE_LASER_INNER_RATIO)
	material = beam
	_draw_length = 0.0
	_update_beam()

func advance_to_age(age: float) -> void:
	if age > _age:
		_age = age
		if _mode == VisualMode.BEAM:
			_update_beam()

func set_charge_direction(direction: Vector2) -> void:
	_charge_direction = direction.normalized()
	queue_redraw()

func finish_beam() -> bool:
	if _mode != VisualMode.BEAM:
		return false
	# 抢在下一次重绘前关掉缓存中的光束矩形。
	(material as ShaderMaterial).set_shader_parameter("beam_open", false)
	_mode = VisualMode.COOLING
	_age = 0.0
	_duration = COOL_SECONDS
	queue_redraw()
	return true

func _process(delta: float) -> void:
	var previous := _age
	if _mode != VisualMode.COOLING and is_instance_valid(authority_boss):
		_age = authority_boss.get_laser_visual_age()
	else:
		_age += delta
	if _mode == VisualMode.BEAM:
		if _age != previous:
			_update_beam()
		return
	if _age >= _duration:
		queue_free()
	queue_redraw()

func _draw() -> void:
	match _mode:
		VisualMode.CHARGE: _draw_charge()
		VisualMode.BEAM: _draw_beam()
		VisualMode.COOLING:
			material = null
			_draw_cooling()

func _draw_charge() -> void:
	var level := clampf(_age / _duration, 0.0, 1.0)
	if not _charge_direction.is_zero_approx():
		# 炮口前只在锁向后给出短引线，预告与实际推进共用方向。
		var sideways := _charge_direction.orthogonal() * Boss.BOSS_ULTIMATE_LASER_WIDTH * 0.5
		for edge in [sideways, -sideways]:
			draw_dashed_line(edge + _charge_direction * 58.0, edge + _charge_direction * 210.0,
				Color(AMBER, 0.46), 2.0, 13.0)
	var time := floorf(_age * 30.0) / 30.0
	# 对转的两圈弧片在收能末尾靠近。只在真实锁向后点亮两列导引刻度。
	var aperture := lerpf(110.0, 53.0, level * level)
	for i in 6:
		var start := time * 0.65 + i * TAU / 6.0
		var opposite := i * TAU / 6.0 - time * 0.9
		var inner := aperture - 12.0
		draw_arc(Vector2.ZERO, aperture, start, start + 0.54, 12, Color(EMBER, 0.16 + 0.48 * level), 2.0)
		draw_arc(Vector2.ZERO, inner, opposite, opposite + 0.29, 7, Color(AMBER, 0.15 + 0.72 * level), 2.0)
		var arm := Vector2.from_angle(start)
		draw_line(arm * aperture, arm * (aperture + 7.0), Color(AMBER, level * 0.86), 2.0)
	if not _charge_direction.is_zero_approx():
		var normal := _charge_direction.orthogonal()
		var gate := Boss.BOSS_ULTIMATE_LASER_WIDTH * 0.5
		for sign_y: float in [-1.0, 1.0]:
			for i in 3:
				var point := _charge_direction * (84.0 + i * 16.0) + normal * gate * sign_y
				draw_line(point, point - normal * sign_y * (10.0 - i * 2.0) - _charge_direction * 6.0,
					Color(AMBER, 0.86 - i * 0.21), 2.0)
	for i in 28:
		var amount := fposmod(time * (1.25 + (i % 5) * 0.17) + i * 0.618, 1.0)
		var axis := Vector2.from_angle(i * 2.4 + amount * 0.32)
		var radius := lerpf(14.0, lerpf(53.0, 75.0, level) + (i % 3) * 7.0, 1.0 - amount)
		var alpha := sin(amount * PI) * lerpf(0.72, 1.0, level)
		for step in 3:
			var center := (axis * (radius + step * 4.0)).snapped(PIXEL)
			var tone := AMBER if step == 0 else EMBER
			draw_rect(Rect2(center - PIXEL, PIXEL * 2.0), Color(tone, alpha / (1.0 + step)))
	# 从舰体后方出光，让外沿随收能逐渐变暖。
	var halo := 28.0 + level * 14.0
	draw_circle(Vector2.ZERO, halo + 8.0, Color(EMBER, 0.05 + level * 0.10))
	draw_circle(Vector2.ZERO, halo, Color(EMBER, 0.10 + level * 0.16))
	# 晚段的短亮点加快，外缘维持同样的低亮度。
	var beat := fposmod(time * time * 1.6, 1.0)
	for i in 12:
		var arc := i * TAU / 12.0 + time * 0.9
		var radius := lerpf(56.0, 31.0, beat)
		var point := (Vector2.from_angle(arc) * radius).snapped(PIXEL)
		draw_rect(Rect2(point, PIXEL), Color(AMBER, level * (1.0 - beat) * 0.72))

## 推进结束后矩形不变，仍按房主时钟更新焰纹和退火。到期立即清除旧绘制命令。
func _update_beam() -> void:
	var path_length := _beam_start.distance_to(_beam_end) * clampf(_age / _travel_time, 0.0, 1.0)
	if path_length * path_length <= 0.001 or _age >= _duration:
		_draw_length = 0.0
		queue_redraw()
		return
	var beam := material as ShaderMaterial
	if _draw_length != path_length:
		_draw_length = path_length
		beam.set_shader_parameter("path_length", path_length)
		queue_redraw()
	beam.set_shader_parameter("age", _age)
	# The same authoritative or recovered beam age drives the exit; no extra event or timer.
	var wind_down := minf(WIND_DOWN_SECONDS, _duration - _travel_time)
	var elapsed := _age - (_duration - wind_down)
	beam.set_shader_parameter("wind_down", clampf(elapsed / wind_down, 0.0, 1.0) if wind_down > 0.0 else 0.0)

func _draw_beam() -> void:
	if _draw_length > 0.0:
		var radius := _beam_width * 0.5
		draw_rect(Rect2(-radius, -radius, _draw_length + 2.0 * radius, _beam_width), Color.WHITE)

func _draw_cooling() -> void:
	var heat := 1.0 - clampf(_age / _duration, 0.0, 1.0)
	# Finish where the fading front exited; do not relight the muzzle.
	var tip := to_local(_beam_end)
	draw_rect(Rect2(tip - PIXEL * 2.0, PIXEL * 4.0), Color(EMBER, 0.18 * heat * heat))
