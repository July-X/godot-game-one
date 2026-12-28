extends Node
## 移动控制器
##
## 处理方向键、鼠标惯性移动和移动端摇杆移动，
## 包含屏幕边界限制。

@onready var _player: CharacterBody2D = get_parent() as CharacterBody2D

signal stick_applied(delay_usec: int)
var _last_stick_usec := 0

@export var move_speed: float = 260.0
@export var friction: float = 500.0
@export var mouse_sensitivity: float = 0.008
const EDGE_MARGIN := 24.0
const TOUCH_DEAD_ZONE := 0.05
const FULL_TILT := 0.80
const TOUCH_RESPONSE := 26.0
const BRAKE_SECONDS := 0.045
const KEY_RAMP_SECONDS := 0.05
const ARROWS := {KEY_LEFT: Vector2.LEFT, KEY_RIGHT: Vector2.RIGHT, KEY_UP: Vector2.UP, KEY_DOWN: Vector2.DOWN}

var mouse_vel: Vector2 = Vector2.ZERO
var mouse_enabled := true
var mobile_vel: Vector2 = Vector2.ZERO
var touch_move: Vector2 = Vector2.ZERO
var mobile_mode: bool = false
var _held: Dictionary[Key, Vector2] = {}
var _tap := Vector2.ZERO
var key_axis := Vector2.ZERO
var _key_gain := 0.0


func _ready() -> void:
	get_window().focus_exited.connect(clear_steering)
	if OS.has_feature("android") or OS.has_feature("ios"):
		mobile_mode = true


func handle_mouse_motion(event: InputEventMouseMotion) -> void:
	if mobile_mode or not mouse_enabled or not _held.is_empty() or not _tap.is_zero_approx():
		return
	mouse_vel += event.relative * mouse_sensitivity * move_speed


func handle_mobile_move(vec: Vector2) -> void:
	# 一步内可能收到多次拖动。只计控制器实际采用的最后一个方向，包括松手。
	if stick_applied.has_connections():
		_last_stick_usec = Time.get_ticks_usec()
	touch_move = vec


func handle_arrow(event: InputEventKey) -> void:
	if event.echo:
		return
	if event.pressed:
		_held[event.keycode] = ARROWS[event.keycode]
	else:
		_held.erase(event.keycode)
	mouse_vel = Vector2.ZERO
	key_axis = Vector2.ZERO
	for direction: Vector2 in _held.values():
		key_axis += direction
	key_axis = key_axis.normalized()
	# 合并掉的极短按键也要有反馈，最多保留到下一次物理更新。
	if event.pressed:
		_tap = key_axis
	if key_axis.is_zero_approx():
		_key_gain = 0.0


func arrow_direction() -> Vector2:
	return _tap if _held.is_empty() else key_axis


func clear_steering() -> void:
	_last_stick_usec = 0
	_held.clear()
	_tap = Vector2.ZERO
	key_axis = Vector2.ZERO
	_key_gain = 0.0
	mouse_vel = Vector2.ZERO
	mobile_vel = Vector2.ZERO
	touch_move = Vector2.ZERO


func stick_active() -> bool:
	return touch_move.length_squared() > TOUCH_DEAD_ZONE * TOUCH_DEAD_ZONE


## ── 闪避（Dash）────────────────────────────────────────
##
## 为什么需要它：本作原本只有"鼠标惯性走位"，速度上限就是 move_speed（260），
## 而敌弹速度 430~950。**玩家跑不过子弹**，遇到必须闪的弹型就只能挨打——
## 这是"明明看着有空间却还是被打死"的根本原因。
##
## 闪避不是"加速"，而是**短时间位移 + 无敌帧**：
## 只加速不给无敌帧，玩家冲进弹幕里照样死；只给无敌帧不给位移，
## 则变成原地免疫。两者必须同时给。
##
## 1.1 秒冷却是关键：CD 太短等于常驻无敌，太长则救不了场。
## 0.22 秒无敌 / 1.1 秒 CD ≈ 20% 的时间可以免疫，配合 950px/s 的位移
## 足以从弹幕缝隙里穿出去。
const DASH_SPEED: float = 950.0
const DASH_DURATION: float = 0.16
const DASH_COOLDOWN: float = 1.1
## 无敌帧比位移略长一点，手感更宽容（冲刺末尾擦到弹也不死）
const DASH_IFRAMES: float = 0.22

var _dash_left: float = 0.0
var _dash_cd: float = 0.0
var _dash_dir: Vector2 = Vector2.UP
## 本次闪避是否刚结束（用于给一点收尾减速，避免松手瞬间急停）
var _dash_recover: float = 0.0


func can_dash() -> bool:
	return _dash_left <= 0.0 and _dash_cd <= 0.0


func get_dash_cooldown_ratio() -> float:
	if _dash_cd <= 0.0:
		return 0.0
	return clampf(_dash_cd / DASH_COOLDOWN, 0.0, 1.0)


## 触发闪避。dir 为零时用当前朝向。
## 返回 true 表示这次闪避真的触发了（用于播音效/特效）。
func try_dash(dir: Vector2 = Vector2.ZERO) -> bool:
	if not can_dash():
		return false
	_dash_dir = dir.normalized() if dir.length() > 0.01 else _dash_dir_from_velocity()
	if _dash_dir.length() < 0.01:
		_dash_dir = Vector2.UP
	_dash_left = DASH_DURATION
	_dash_cd = DASH_COOLDOWN
	_dash_recover = 0.0
	## 闪避期间清掉鼠标惯性，否则冲刺结束后会被旧速度拽回原处
	if not mobile_mode:
		mouse_vel = Vector2.ZERO
	return true


func _dash_dir_from_velocity() -> Vector2:
	if _player == null or not is_instance_valid(_player):
		return Vector2.UP
	if _player.velocity.length() > 5.0:
		return _player.velocity.normalized()
	## 完全静止时按飞机当前朝向（rotation 指向机头）
	return Vector2.from_angle(_player.rotation - PI * 0.5)


func is_dashing() -> bool:
	return _dash_left > 0.0


func stop_for_downed() -> void:
	_dash_left = 0.0
	_dash_recover = 0.0
	_player.velocity = Vector2.ZERO
	clear_steering()


func _tick_dash(delta: float) -> void:
	if _dash_cd > 0.0:
		_dash_cd = maxf(_dash_cd - delta, 0.0)
	if _dash_left <= 0.0:
		if _dash_recover > 0.0:
			_dash_recover = maxf(_dash_recover - delta, 0.0)
		return
	# 闪避锁定方向，放手不截短冲刺，但不能在结束后重新带回摇杆的旧速度。
	if mobile_mode and not stick_active():
		mobile_vel = Vector2.ZERO
	_dash_left = maxf(_dash_left - delta, 0.0)
	if _dash_left <= 0.0:
		## 冲刺结束的收尾减速：保留一小段惯性，手感才不会"急停"
		_dash_recover = 0.18


func update(delta: float, speed_multiplier: float, screen_size: Vector2) -> void:
	_tick_dash(delta)
	var arrow := arrow_direction()
	_tap = Vector2.ZERO
	if not mobile_mode:
		mouse_vel = mouse_vel.lerp(Vector2.ZERO, 1.5 * delta)

	if _dash_left > 0.0:
		_player.velocity = _dash_dir * DASH_SPEED
		_player.rotation = _dash_dir.angle() + PI * 0.5
	elif not arrow.is_zero_approx():
		_key_gain = minf(1.0, _key_gain + delta / KEY_RAMP_SECONDS)
		_player.velocity = arrow * move_speed * speed_multiplier * _key_gain
		_player.rotation = arrow.angle() + PI * 0.5
		if _held.is_empty():
			_key_gain = 0.0
	elif not _held.is_empty():
		_player.velocity = Vector2.ZERO
	elif mobile_mode:
		_update_mobile(delta, speed_multiplier)
		if _last_stick_usec != 0:
			stick_applied.emit(Time.get_ticks_usec() - _last_stick_usec)
			_last_stick_usec = 0
	else:
		_update_desktop(delta, speed_multiplier)

	_player.move_and_slide()
	_clamp_to_bounds(screen_size)


func _update_desktop(delta: float, speed_multiplier: float) -> void:
	_player.velocity = mouse_vel.limit_length(move_speed * speed_multiplier)
	if _player.velocity.length() > 10.0:
		_player.rotation = _player.velocity.angle() + PI * 0.5


func _update_mobile(delta: float, speed_multiplier: float) -> void:
	var top_speed := move_speed * speed_multiplier
	if stick_active():
		# 保留原始摇杆向量供触摸反馈与闪避取向，单独映射推力。
		var tilt := clampf(inverse_lerp(TOUCH_DEAD_ZONE, FULL_TILT, touch_move.length()), 0.0, 1.0)
		var thrust := lerpf(tilt, smoothstep(0.0, 1.0, tilt), 0.38)
		var direction := touch_move.normalized()
		# 小幅修正保持顺滑。转角从 45° 接近 90° 时逐渐消去旧方向的漂移。
		var alignment := mobile_vel.normalized().dot(direction)
		mobile_vel *= smoothstep(0.0, cos(PI / 4.0), alignment)
		mobile_vel = mobile_vel.lerp(direction * top_speed * thrust, 1.0 - exp(-TOUCH_RESPONSE * delta))
		_player.rotation = mobile_vel.angle() + PI * 0.5
	else:
		mobile_vel = mobile_vel.move_toward(Vector2.ZERO, top_speed * delta / BRAKE_SECONDS)
	_player.velocity = mobile_vel


func _clamp_to_bounds(screen_size: Vector2) -> void:
	if _player.global_position.x < EDGE_MARGIN:
		_player.global_position.x = EDGE_MARGIN
		_player.velocity.x = abs(_player.velocity.x) * 0.5
	elif _player.global_position.x > screen_size.x - EDGE_MARGIN:
		_player.global_position.x = screen_size.x - EDGE_MARGIN
		_player.velocity.x = -abs(_player.velocity.x) * 0.5
	if _player.global_position.y < EDGE_MARGIN:
		_player.global_position.y = EDGE_MARGIN
		_player.velocity.y = abs(_player.velocity.y) * 0.5
	elif _player.global_position.y > screen_size.y - EDGE_MARGIN:
		_player.global_position.y = screen_size.y - EDGE_MARGIN
		_player.velocity.y = -abs(_player.velocity.y) * 0.5
