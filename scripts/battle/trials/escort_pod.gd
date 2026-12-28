extends "res://scripts/battle/star_jobs.gd"
## 只飞一趟。沿用委托的传感器、双锁移动、受击与接应，绕过正式奖励和下一份委托。
enum Cover { INBOUND, LIVE, STOPPED, RELEASED, CANCELLED }
signal intercepted(count: int)

const SALVO := 6
var collector := 0
var interceptor := 0
var fired := 0
var cover := Cover.INBOUND

func _ready() -> void:
	super._ready()
	if _authority():
		_order.assign([Job.POD])
		_begin_next()

func _advance(delta: float) -> void:
	if kind == Job.POD:
		super._advance(delta)
	else:
		# 先接到人时，哨兵仍按原来的时刻开火。
		_sync_in -= delta
		if _sync_in <= 0.0:
			_sync()

func _finish(reward: Reward, pilot_id := 0) -> void:
	if kind != Job.POD or not _authority():
		return
	kind = Job.REST
	if reward == Reward.RESCUE:
		collector = pilot_id
		_celebrate()
	_sync()

func _celebrate() -> void:
	if is_instance_valid(_world._players.get(collector)):
		_burst(_world._players[collector].global_position, Art.RELAY)
	SFX.play_passenger()

func record_round() -> void:
	fired += 1
	if fired == SALVO:
		cover = Cover.RELEASED
	# 只在每一翼完全出膛后通知对面，不按弹发送额外的可靠消息。
	if fired == SALVO / 2 or fired == SALVO:
		_sync()

func mark_cover(next: Cover, who := 0) -> void:
	if cover in [Cover.STOPPED, Cover.RELEASED, Cover.CANCELLED]:
		return
	cover = next
	interceptor = who
	if next == Cover.STOPPED:
		intercepted.emit(cuts())
	_sync()

func cuts() -> int:
	return SALVO - fired if cover == Cover.STOPPED else 0

func checkpoint() -> Dictionary:
	var state := super.checkpoint()
	state.escort = [collector, interceptor, fired, cover]
	return state

func restore(data: Dictionary, play := false) -> void:
	# 只有本试飞的一份委托。进度可以重发，送达过的乘员不能重新上船。
	if not data.has("escort") or data.count != 0 or data.clears != 0 or data.id < _serial:
		return
	var extra: Array = data.escort
	if extra.size() != 4 or extra[2] < fired or (collector != 0 and extra[0] != collector):
		return
	var arrived: bool = collector == 0 and extra[0] > 0
	var stopped: bool = cover != Cover.STOPPED and extra[3] == Cover.STOPPED
	if cover != extra[3]:
		_world._cues.queue_redraw()
	super.restore(data, play)
	collector = extra[0]
	interceptor = extra[1]
	fired = extra[2]
	cover = int(extra[3]) as Cover
	if play and arrived:
		_celebrate()
	if play and stopped:
		intercepted.emit(cuts())

func has_notice() -> bool:
	return not _blocked and not GameState.rescue_peer_id and _world._player_entry_ready

func seconds() -> float:
	return left

func ratio() -> float:
	return left / DURATIONS[Job.POD]

func stamps() -> int:
	return int(hp.x == 0) + int(hp.y == 0) + int(collector > 0)

## 超时后委托已转入 REST。快照仍有每把锁的最终耐久，不能按剩余时间或开火次数推断。
func pickup_review(timed_out: bool) -> String:
	if collector > 0:
		return "%s 接到乘员" % _world._hud._peer_label(collector)
	if not timed_out:
		return "未接到乘员"
	if hp.x > 0 and hp.y > 0:
		return "还剩 2 把锁"
	if hp.x > 0 or hp.y > 0:
		return "只剩左边的锁" if hp.x > 0 else "只剩右边的锁"
	return "双锁已开，还需进圈接人"

func ink() -> Color:
	return Art.RELAY if hp == Vector2i.ZERO else Art.LOCK

func message() -> String:
	if collector > 0:
		return _world._hud._peer_label(collector) + " 已接到乘员"
	if hp == Vector2i.ZERO:
		return "双锁已开 · 飞入绿圈接人"
	return "救生舱 · 拆锁 %d / 2" % stamps()

func cargo_notice() -> String:
	match cover:
		Cover.INBOUND: return "左翼将有回声哨兵"
		Cover.LIVE: return "左翼已发 3 弹 · 还能截断 3 发" if fired else "左侧回声 · 开火前击破可截断 6 发"
		Cover.STOPPED: return "%s 截断 %d 发 · 已发 %d 发" % [_world._hud._peer_label(interceptor), cuts(), fired]
		Cover.RELEASED: return "六发已出膛 · 可绕行接应"
		Cover.CANCELLED: return "预警未确认 · 齐射取消"
	return ""
