extends RefCounted
## 只记录开场选卡后的第一组。后续同名队形和已出膛的弹都不能改写结果。
const LANES := ["左路", "中路", "右路"]

var _lane_by_ship: Dictionary[int, int] = {}
var _counts := [0, 0, 0]
var _cut := [false, false, false]
var _lost := false
var _hull := GameState.get_current_health(1)
var _shield := GameState.get_shield_layers(1)

func _init(fighters: Dictionary, spawn: int) -> void:
	var emitters: Array[Dictionary] = []
	for order: Dictionary in fighters.values():
		if order.spawn == spawn and order.fire > spawn and is_instance_valid(order.ship):
			emitters.append(order)
	emitters.sort_custom(func(a, b): return a.target.x < b.target.x)
	if emitters.size() != LANES.size():
		return
	for i in emitters.size():
		_lane_by_ship[emitters[i].ship.get_instance_id()] = i
	GameState.health_changed.connect(_on_hull)
	GameState.shield_changed.connect(_on_shield)

func fired(ship: Node) -> void:
	var lane: int = _lane_by_ship.get(ship.get_instance_id(), -1)
	if lane >= 0:
		_counts[lane] += 1

func interrupted(ship: Node) -> void:
	var lane: int = _lane_by_ship.get(ship.get_instance_id(), -1)
	if lane >= 0:
		_cut[lane] = true

func _on_hull(current: int, _maximum: int) -> void:
	_lost = _lost or current < _hull
	_hull = current

func _on_shield(pid: int, layers: int) -> void:
	if pid == 1:
		_lost = _lost or layers < _shield
		_shield = layers

func describe() -> String:
	var stopped := PackedStringArray()
	var fired_lanes := PackedStringArray()
	for lane in LANES.size():
		if _cut[lane] and _counts[lane] == 0:
			stopped.append(LANES[lane])
		elif not _cut[lane] and _counts[lane] == 3:
			fired_lanes.append(LANES[lane])
		else:
			# 没等到蓄力就被击毁，或记录有缺口时，宁可只报整局总数。
			return ""
	match stopped.size():
		0:
			return "三路齐射，共 9 发。" if _lost else "三路齐射，9 发全出。你没掉盾，也没失血。"
		1:
			return "%s少了 3 发，%s照常开火。" % [stopped[0], "和".join(fired_lanes)]
		2:
			return "%s都没开火，只有%s射出 3 发。" % ["和".join(stopped), fired_lanes[0]]
		_:
			return "三路蓄力全被截断，9 发都没射出。"
