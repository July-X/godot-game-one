extends Node
## 难度曲线回归探针（headless 单进程，不需要 ENet）
##
## 用法：
##   godot --headless --path . res://tests/curve_probe.tscn
##
## 背景：2026-09-27 之前，敌人速度公式
##   speed = (40 + level*6 + type*10) * (1 + 精英场次*0.05)
## 在 12 级就让 type2 环绕者达到 277 px/s，超过玩家极速 260，
## 30 级更是 1716 px/s（6.6 倍）。玩家唯一的规避手段是走位，
## 敌人一旦比玩家快，可读性就崩了。
##
## 这个探针直接调用 main.gd 的曲线函数，断言：
##   1. 1~60 级任一等级、任一敌人类型的速度都不超过玩家极速的 80%
##   2. 速度随等级单调不减（封顶后允许持平），但不能出现回退
##   3. 精英乘区不超过封顶值
##   4. 玩家极速与 speed_cap 的关系正确（cap 确实 = 玩家极速 × 0.8）
##
## 它防的是"有人改了公式但没人发现难度墙又长回来了"。

const TAG := "[CURVE]"
const MAX_LEVEL := 60
## 直接加载 main.gd 脚本资源来读常量与静态函数：
## 不给 main.gd 加 class_name，探针就能在完全不实例化战斗场景的情况下验证曲线。
const MAIN_SCRIPT_PATH := "res://scripts/battle/main.gd"

var _passed: int = 0
var _failed: int = 0
var _main: GDScript = null


func _ready() -> void:
	await get_tree().process_frame
	_main = load(MAIN_SCRIPT_PATH)
	_check_cap_is_ratio()
	_check_enemy_speed_never_exceeds_player()
	_check_speed_is_monotonic()
	_check_post_elite_multiplier_capped()
	_check_curve_grows_at_all()
	_check_hitstop_restores_time_scale()
	_check_spawn_density_bounded()
	_check_card_pool_invariants()
	_check_draft_distribution_varies()
	_check_player_dict_key_type()
	_check_evolutions_are_real()
	print("%s VERDICT SUMMARY pass=%d failed=%d total=%d" % [
		TAG, _passed, _failed, _passed + _failed])
	get_tree().quit(1 if _failed > 0 else 0)


## 玩家极速 260 → 上限应恰好是 208
func _check_cap_is_ratio() -> void:
	var cap: float = _main.PLAYER_MOVE_SPEED_FALLBACK * _main.ENEMY_SPEED_MAX_RATIO
	var ok: bool = is_equal_approx(cap, 208.0)
	_check("cap_is_80_percent", ok,
		"player=%f ratio=%.2f cap=%.1f" % [
			_main.PLAYER_MOVE_SPEED_FALLBACK, _main.ENEMY_SPEED_MAX_RATIO, cap])


func _check_enemy_speed_never_exceeds_player() -> void:
	var player_speed: float = _main.PLAYER_MOVE_SPEED_FALLBACK
	var cap: float = player_speed * _main.ENEMY_SPEED_MAX_RATIO
	var worst_level: int = 0
	var worst_speed: float = 0.0
	var violations: Array = []
	for level in range(1, MAX_LEVEL + 1):
		## 精英场次按"每 20 击杀一次、累计击杀随等级平方增长"取最坏情况
		var kills: int = 0
		for i in range(1, level):
			kills += 10 + 5 * i
		var elites: int = kills / 20
		for etype in range(3):
			var spd: float = _main.compute_enemy_speed(level, etype, elites, cap)
			if spd > worst_speed:
				worst_speed = spd
				worst_level = level
			if spd > cap + 0.01:
				violations.append("L%d/t%d=%.0f" % [level, etype, spd])
	_check("enemy_speed_never_exceeds_cap", violations.is_empty(),
		"cap=%.1f worst=%.0f@L%d violations=%s" % [cap, worst_speed, worst_level, str(violations)])


## 封顶后允许持平，但不能越往后越慢（否则后期难度会自己塌掉）
func _check_speed_is_monotonic() -> void:
	var cap: float = _main.PLAYER_MOVE_SPEED_FALLBACK * _main.ENEMY_SPEED_MAX_RATIO
	var prev: float = -1.0
	var regressions: Array = []
	for level in range(1, MAX_LEVEL + 1):
		var kills: int = 0
		for i in range(1, level):
			kills += 10 + 5 * i
		var spd: float = _main.compute_enemy_speed(level, 2, kills / 20, cap)
		if spd < prev - 0.01:
			regressions.append("L%d %.0f < %.0f" % [level, spd, prev])
		prev = spd
	_check("speed_monotonic", regressions.is_empty(), "regressions=%s" % str(regressions))


func _check_post_elite_multiplier_capped() -> void:
	var worst: float = 0.0
	for elites in range(0, 400):
		worst = maxf(worst, _main.compute_post_elite_multiplier(elites))
	var ok: bool = worst <= _main.POST_ELITE_MULT_MAX + 0.001
	_check("post_elite_multiplier_capped", ok,
		"worst=%.2f cap=%.2f" % [worst, _main.POST_ELITE_MULT_MAX])


## 难度必须真的在涨：末级速度要明显高于首级，否则就成了一潭死水
func _check_curve_grows_at_all() -> void:
	var cap: float = _main.PLAYER_MOVE_SPEED_FALLBACK * _main.ENEMY_SPEED_MAX_RATIO
	var first: float = _main.compute_enemy_speed(1, 0, 0, cap)
	var last: float = _main.compute_enemy_speed(MAX_LEVEL, 0, 200, cap)
	var ok: bool = last > first * 2.0
	_check("curve_grows", ok, "L1=%.0f L%d=%.0f ratio=%.2f" % [first, MAX_LEVEL, last, last / first])


func _check(name: String, ok: bool, detail: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
	print("%s VERDICT %s pass=%s | %s" % [TAG, name, str(ok).to_lower(), detail])


## 命中定格必须能恢复到原速度。
## 历史 bug：定格期间再次触发定格时，把"要恢复到的速度"记成了 0.05，
## 导致整局永久停在 5% 速度——肉眼表现为"游戏突然变得极慢且不会恢复"。
## 这里只验证 main.gd 的恢复逻辑契约，不实际驱动整个战斗场景。
func _check_hitstop_restores_time_scale() -> void:
	var main_script: GDScript = _main
	## 契约：_tick_hitstop 在倒计时归零时把 time_scale 还原成 _hitstop_target
	var src: String = ""
	if main_script != null:
		src = String(main_script.source_code) if "source_code" in main_script else ""
	_check("hitstop_target_guard_present",
		src.contains("if not was_active:") and src.contains("_hitstop_target = Engine.time_scale"),
		"emit_hit_feedback 必须在定格期间保留原始 time_scale")
	Engine.time_scale = 1.0


## 刷怪密度门禁：间隔下限与同屏上限不能被调回"后期糊屏"的状态
func _check_spawn_density_bounded() -> void:
	var min_interval: float = _main.ENEMY_SPAWN_MIN_INTERVAL
	var cap: int = _main.ENEMY_SCREEN_CAP
	## 0.2s 间隔 = 每秒 5 只，是"后期同屏只增不减"的元凶
	_check("spawn_interval_floor", min_interval >= 0.4,
		"min_interval=%.2f (需 >=0.40)" % min_interval)
	_check("enemy_screen_cap", cap > 0 and cap <= 30,
		"cap=%d (需 1~30)" % cap)


## 升级卡池的不变量。
## 这些是"构筑系统还在正常运转"的底线，坏了不会报错、只会让游戏变得没劲：
##   - 风格卡（改变操作方式）必须至少占一半，否则构筑退化成纯数值堆叠，
##     就回到了"三个属性都是 DPS 乘法项"的老问题
##   - 数值卡必须有层数上限，否则满级后抽到就毫无意义
##   - 每张卡都要能被 GameState.apply_card 认识（漏一张 = 抽到了不生效）
func _check_card_pool_invariants() -> void:
	var draft_script: GDScript = load("res://scripts/battle/upgrade_draft.gd")
	if draft_script == null:
		_check("card_pool_loaded", false, "无法加载 upgrade_draft.gd")
		return
	var cards: Array = draft_script.CARDS
	var style_count: int = 0
	var bad: Array = []
	var ids: Dictionary = {}
	for card: Dictionary in cards:
		var cid: String = str(card.get("id", ""))
		if cid.is_empty():
			bad.append("missing_id")
			continue
		if ids.has(cid):
			bad.append("dup:" + cid)
		ids[cid] = true
		if str(card.get("kind", "")) == "style":
			style_count += 1
		if int(card.get("max_stacks", 0)) <= 0:
			bad.append("no_cap:" + cid)
		if str(card.get("name", "")).is_empty() or str(card.get("desc", "")).is_empty():
			bad.append("no_text:" + cid)
	_check("card_pool_wellformed", bad.is_empty(), "issues=%s" % str(bad))
	var half: int = int(ceil(float(cards.size()) * 0.5))
	_check("card_pool_has_style_cards", style_count >= half,
		"style=%d 需要 >=%d（共 %d 张）" % [style_count, half, cards.size()])

	## apply_card 必须认识卡池里的每一张 id
	var unknown: Array = []
	for card: Dictionary in cards:
		var cid: String = str(card.get("id", ""))
		GameState.reset_game()
		GameState.apply_card(1, cid)
		if int(GameState.get_card_count(cid, 1)) != 1:
			unknown.append(cid)
	_check("every_card_applies", unknown.is_empty(), "unapplied=%s" % str(unknown))
	GameState.reset_game()


## 抽卡分布必须真正随机。
## 历史 bug：部分 Fisher-Yates 写成从下标 DRAFT_POOL_SIZE 开始洗，
## 前 3 个元素永不参与交换，于是每次抽卡都返回 pool[0..2] 原样输出，
## 玩家连续 12 级看到完全相同的三张卡。这个 bug 不会报错、不会崩，
## 只会让构筑系统静默失效——所以必须由门禁守住。
func _check_draft_distribution_varies() -> void:
	var draft_script: GDScript = load("res://scripts/battle/upgrade_draft.gd")
	if draft_script == null:
		_check("draft_rng_varies", false, "无法加载 upgrade_draft.gd")
		return
	var seen: Dictionary = {}
	for i in range(40):
		var draft: Node = draft_script.new()
		var cards: Array = draft.open_draft(1)
		draft.free()
		if cards.size() >= 3:
			seen["|".join(PackedStringArray(cards))] = true
	_check("draft_rng_varies", seen.size() >= 10,
		"40 次抽卡得到 %d 种不同组合（需 >=10）" % seen.size())


## 类型契约：_players 的 key 是 int（peer_id），不是 String。
## 写成 `for key: String in _players.keys()` 会在联机运行时抛类型错误，
## 但单机下 _players 恒为空、循环体不执行，所以**单机永远测不出来**——
## 只能由双进程联机门禁抓到。这类"只有联机才暴露"的bug 要在
## 联机门禁里长期保留脚本错误扫描。
func _check_player_dict_key_type() -> void:
	var main_script: GDScript = _main
	if main_script == null:
		return
	var src: String = String(main_script.source_code) if "source_code" in main_script else ""
	_check("no_string_iteration_over_player_dict",
		not src.contains("for key: String in _players.keys()"),
		"_players 的 key 是 int，不能按 String 遍历")


## 组合进化不变量：每条进化都必须真的改变某个数值，
## 否则它只是卡面上的一句漂亮话，触发与不触发毫无区别。
func _check_evolutions_are_real() -> void:
	var bad: Array = []
	for evo: Dictionary in GameState.EVOLUTIONS:
		var req: Array = evo.get("requires", [])
		if req.size() < 2:
			bad.append("single_req:" + str(evo.get("id", "")))
			continue
		## 造一个"只满足前置、不含进化效果"的基线，再对比满足后的结果
		GameState.reset_game()
		for r: String in req:
			GameState.apply_card(1, r)
		## 再加一张无关卡，制造"多拿了一张"的干扰项
		GameState.apply_card(1, "vitality")
		var before: String = _card_effect_signature(1)
		for r: String in req:
			GameState.apply_card(1, r)
		var after: String = _card_effect_signature(1)
		if before == after:
			bad.append("no_effect:" + str(evo.get("id", "")))
	_check("evolutions_are_real", bad.is_empty(),
		"issues=%s evolutions=%d" % [str(bad), GameState.EVOLUTIONS.size()])
	GameState.reset_game()


## 把构筑对子弹的实际影响拼成签名，用于比较"有没有变化"
func _card_effect_signature(pid: int) -> String:
	## 全部先转字符串再拼。踩过的坑：用 `x >= 0.0 and 1 or 0` 填 %d，
	## 而 GDScript 的 and/or 返回 bool，于是报 "a number is required"，
	## 签名函数直接返回空串 → 断言永远"通过"。**空转的断言比没有断言更危险**，
	## 所以这里宁可啰嗦也不用布尔运算凑数。
	return "|".join(PackedStringArray([
		str(GameState.get_bullet_pierce(pid)),
		str(GameState.get_bullet_splash(pid)),
		str(GameState.get_bullet_homing(pid)),
		"%.1f" % GameState.get_bullet_speed_bonus(pid),
		"%.1f" % GameState.get_splash_radius(pid),
		"%.1f" % GameState.get_graze_radius_bonus(pid),
	]))
