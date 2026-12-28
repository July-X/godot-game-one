extends CharacterBody2D
## 房主和加入端用同一套激光时序。读取窗口信息无需提前实例化母舰或载入光束。

enum AttackWindow { UNKNOWN, OPEN, CHARGING, SWEEP, HOLD }
const ATTACK_WINDOW_LABELS := ["", "", "激光蓄力", "激光推进", "激光持续"]
const WINDOWS_PER_CYCLE := AttackWindow.HOLD - AttackWindow.OPEN + 1

const BOSS_ULTIMATE_LASER_CHARGE: float = 2.0
const BOSS_ULTIMATE_LASER_TRAVEL: float = 3.0
const BOSS_ULTIMATE_LASER_WIDTH: float = 110.0
const BOSS_ULTIMATE_LASER_HOLD_SECONDS: float = 10.0

var entity_id: int = 0
var _network_window_stamp := -1
var _finished_laser_cycles := 0

var _is_network_ghost: bool = false

var _laser_locked_direction := Vector2.ZERO
var _ultimate_laser_charging: bool = false
var _ultimate_laser_firing: bool = false
var _ultimate_laser_charge_timer: float = 0.0
var _ultimate_laser_fire_timer: float = 0.0
var _ultimate_laser_start: Vector2 = Vector2.ZERO
var _ultimate_laser_end: Vector2 = Vector2.ZERO

func get_entity_id() -> int:
	return entity_id

func get_attack_window() -> AttackWindow:
	if _is_network_ghost:
		return window_from_stamp(_network_window_stamp)
	if _ultimate_laser_charging:
		return AttackWindow.CHARGING
	if not _ultimate_laser_firing:
		return AttackWindow.OPEN
	return AttackWindow.SWEEP if _ultimate_laser_fire_timer > BOSS_ULTIMATE_LASER_HOLD_SECONDS else AttackWindow.HOLD

static func window_from_stamp(stamp: int) -> AttackWindow:
	if stamp < 0:
		return AttackWindow.UNKNOWN
	return (AttackWindow.OPEN + stamp % WINDOWS_PER_CYCLE) as AttackWindow

## 同步中的客机和本地母舰共享同一段稳定镜头时间。
func uses_steady_hit_feedback() -> bool:
	return get_attack_window() >= AttackWindow.CHARGING

func get_attack_window_stamp() -> int:
	if _is_network_ghost:
		return _network_window_stamp
	return _finished_laser_cycles * WINDOWS_PER_CYCLE + get_attack_window() - AttackWindow.OPEN

func apply_network_attack_window(stamp: int) -> void:
	_network_window_stamp = stamp
	if get_attack_window() == AttackWindow.OPEN:
		_laser_locked_direction = Vector2.ZERO
	queue_redraw()

func get_laser_visual_age() -> float:
	if _ultimate_laser_charging:
		return BOSS_ULTIMATE_LASER_CHARGE - _ultimate_laser_charge_timer
	return BOSS_ULTIMATE_LASER_TRAVEL + BOSS_ULTIMATE_LASER_HOLD_SECONDS - _ultimate_laser_fire_timer
