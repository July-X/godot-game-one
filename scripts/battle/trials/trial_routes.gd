extends RefCounted
## 编号指向同版的固定短试飞。两版只要阵型相同就共用战斗序列。
const SOLO := {
	"01A": "res://scenes/first_card_trial_a.tscn",
	"01B": "res://scenes/first_card_trial_b.tscn",
	"02A": "res://scenes/offense_window_trial_v1.tscn",
	"02B": "res://scenes/offense_window_trial.tscn",
	"03A": "res://scenes/opening_trial_classic.tscn",
	"03B": "res://scenes/opening_trial.tscn",
	"04A": "res://scenes/elite_close_trial_a.tscn",
	"04B": "res://scenes/elite_close_trial_b.tscn",
	"05": "res://scenes/laser_trial.tscn",
}
const DUAL := "06"
const ESCORT := "07"
const ELITE_SEED := 90220

## 普通局仍走原来的全局随机源。短练习按系统分开，击中、掉落和特效不改下一次转向。
class Rolls:
	var _source: RandomNumberGenerator

	func _init(fixed_seed: int) -> void:
		if fixed_seed != 0:
			_source = RandomNumberGenerator.new()
			_source.seed = fixed_seed

	func unit() -> float:
		return _source.randf() if _source else randf()

	func between(low: float, high: float) -> float:
		return _source.randf_range(low, high) if _source else randf_range(low, high)

	func index(count: int) -> int:
		return (_source.randi() if _source else randi()) % count

var number: String
var fixed_clock: bool
var ticks := 0
var enemies: Rolls
var elite: Rolls
var boss: Rolls
var pilot: Rolls
var _turns: Array[float] = []
var _burst: Array[float] = []

func _init(code := "", solo := false) -> void:
	number = code
	fixed_clock = solo and is_trial()
	enemies = Rolls.new(3108 if is_trial() else 0)
	elite = Rolls.new(ELITE_SEED if is_trial() else 0)
	boss = Rolls.new(1525 if is_trial() else 0)
	pilot = Rolls.new(6829 if is_trial() else 0)
	if code.begins_with("04"):
		# 旧版近身的前三次转向间隔（秒）和第一组三连发偏角（度）。
		# 第一组弹决定玩家能否侧移后再切入，后续继续跟随实际位置。
		_turns = [1.435, 1.832, 2.067]
		_burst = [-2.32, 1.23, 2.38]

func is_trial() -> bool:
	return not number.is_empty()

func is_escort() -> bool:
	return number == ESCORT

func now_usec() -> int:
	return ticks * 1000000 / Engine.physics_ticks_per_second if fixed_clock else Time.get_ticks_usec()

func now_msec() -> int:
	return ticks * 1000 / Engine.physics_ticks_per_second if fixed_clock else Time.get_ticks_msec()

# 固定动作也消耗原来的抽样位置。调整开头的一次转向不能改写后半段的弹流。
func elite_first_delay() -> float:
	var delay := elite.between(.5, 1.5)
	return 1.29 if number.begins_with("03") else delay

func elite_first_side() -> float:
	var side := 1.0 if elite.unit() > .5 else -1.0
	if number.begins_with("03"):
		return 1.0
	if number.begins_with("04"):
		return -1.0
	return side

func elite_turn_delay() -> float:
	var delay := elite.between(1.0, 2.5)
	return _turns.pop_front() if not _turns.is_empty() else delay

func elite_burst_angle() -> float:
	var angle := elite.between(-4.0, 4.0)
	return _burst.pop_front() if not _burst.is_empty() else angle

static func for_scene(path: String) -> String:
	var code = SOLO.find_key(path)
	return code if code != null else ""
