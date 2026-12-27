extends Node
## 升级三选一（升级卡池）
##
## 设计原则（见 docs/Design_Decisions.md「升级卡池」）：
## 1. **每张卡要么改数值，要么改操作方式**——只改数值的卡最多占一半。
##    三个原始属性（扩散/速射/威力）都是线性 DPS 乘法项，"扩散流/速射流/
##    威力流"体感上是同一种 build，玩家感受不到差异，也就没有 build 认同感。
## 2. **不给游戏加操作负担**。本作的契约是"全自动射击 + 只用鼠标走位"，
##    所以卡牌只能改变**走位方式**和**弹幕形态**，不能新增按钮。
##    典型：穿透流逼你贴脸、溅射流逼你精准卡位、追踪流让你站桩——
##    同一套输入，三种截然不同的站位偏好。
## 3. 联机时房主分别为每位玩家抽卡，双方各选各的。

signal card_chosen(peer_id: int, card_id: String, choice_index: int)
signal draft_opened(peer_id: int, cards: Array)

## 卡池定义。字段：
##   id/name/desc  文本
##   kind          "stat"（数值）或 "style"（改变操作方式）
##   max_stacks    可叠加层数上限
const CARDS: Array[Dictionary] = [
	# ── 改变操作方式（构筑的核心）────────────────────────────
	{
		"id": "pierce", "icon": "pierce", "name": "贯穿弹芯", "kind": "style",
		"desc": "对准纵列，一弹多穿一架",
		"max_stacks": 3,
	},
	{
		"id": "splash", "icon": "splash", "name": "溅射弹头", "kind": "style",
		"desc": "等敌机聚拢，一击波及近邻",
		"max_stacks": 2,
	},
	{
		"id": "homing", "icon": "homing", "name": "追踪回路", "kind": "style",
		"desc": "子弹轻微追踪",
		"max_stacks": 2,
	},
	{
		"id": "ricochet", "icon": "ricochet", "name": "回弹弹皮", "kind": "style",
		"desc": "撞墙后散射",
		"max_stacks": 1,
	},
	{
		"id": "graze_focus", "icon": "graze_focus", "name": "擦弹专注", "kind": "style",
		"desc": "贴弹边攒射速，感应圈 +8px",
		"max_stacks": 3,
	},
	# ── 数值（最多一半，与上面混合）──────────────────────────
	{
		"id": "power", "icon": "power", "name": "高爆弹头", "kind": "stat",
		"desc": "威力 +3",
		"max_stacks": 99,
	},
	{
		"id": "firerate", "icon": "firerate", "name": "过载扳机", "kind": "stat",
		"desc": "射速 +2",
		"max_stacks": 8,
	},
	{
		"id": "spread", "icon": "spread", "name": "散射枪管", "kind": "stat",
		"desc": "扩散 +2",
		"max_stacks": 5,
	},
	{
		"id": "vitality", "icon": "vitality", "name": "强化装甲", "kind": "stat",
		"desc": "生命 +20",
		"max_stacks": 8,
	},
	{
		"id": "shield", "icon": "shield", "name": "护盾电容", "kind": "stat",
		"desc": "充能 8s→6s",
		"max_stacks": 2,
	},
]

## 即时收益不占成长池，也不累计层数。按顺序补空位，超时仍会选成长卡。
const RESERVES: Array[Dictionary] = [
	{"id": "overdrive", "icon": "overdrive", "name": "火力支援", "kind": "instant",
		"desc": "全队主炮加速 8 秒"},
	{"id": "bounty", "icon": "bounty", "name": "战功兑换", "kind": "instant",
		"desc": "本机积分 +100"},
]

## 抽卡次数与超时
const DRAFT_POOL_SIZE: int = 3
const DRAFT_TIMEOUT_SECONDS: float = 10.0

var _rng := RandomNumberGenerator.new()

## 编号在本进程内递增，重开也不会让上一局的选择匹配到新批次。
var _last_draft_id := 0
var _drafts: Dictionary = {}
var _queued_upgrades: Dictionary = {}


func _ready() -> void:
	_rng.randomize()


## 为某个 peer 抽 3 张卡。已经满层的卡不再进池，避免"抽到没用的卡"。
func open_draft(peer_id: int, recommended := "", from_job := false) -> Array:
	if has_draft(peer_id):
		_queued_upgrades[peer_id] = int(_queued_upgrades.get(peer_id, 0)) + 1
		return []
	var owned: Dictionary = GameState.get_card_stacks(peer_id)
	var pool: Array = []
	for card: Dictionary in CARDS:
		var cid: String = str(card.id)
		if int(owned.get(cid, 0)) >= int(card.max_stacks) or GameState.card_gain(peer_id, cid) == 0:
			continue
		pool.append(cid)
	if pool.is_empty():
		if GameState.game_running and (not NetworkManager.is_online() or multiplayer.is_server()):
			# After the last useful choice, no future tap will advance the remaining queue.
			var times := 1 + int(_queued_upgrades.get(peer_id, 0))
			_queued_upgrades.erase(peer_id)
			GameState.add_score(GameState.MAXED_UPGRADE_SCORE * times, peer_id)
		return []
	## Fisher-Yates 部分洗牌：从下标 0 向后洗，只洗前 N 个位置。
	##
	## 这里踩过一个很隐蔽的坑：最初写成 `for i in range(DRAFT_POOL_SIZE, pool.size())`，
	## 也就是从前 3 个位置开始洗——但**前 3 个元素永远不会参与任何交换**，
	## 于是每次抽卡返回的都是 pool[0..2] 原样输出，玩家连续 12 级看到的
	## 三张卡完全一样，构筑系统等于不存在。用 Python 复现时一眼就能看出
	## 6 次 trial 结果全部相同。
	##
	## 正确写法是 `for i in range(pool.size() - 1)` 从后往前洗（Knuth 版）：
	## 把 pool[i] 与 pool[randi_range(0, i)] 交换。这样位置 i 上一定
	## 放着一个"从未被选中过"的元素，前 N 个位置的分布才是均匀的。
	for i in range(pool.size() - 1, 0, -1):
		var j: int = _rng.randi_range(0, i)
		var tmp: Variant = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	var has_recommendation := not recommended.is_empty() and pool.has(recommended)
	if has_recommendation:
		pool.erase(recommended)
		pool.push_front(recommended)
	var picks := pool.slice(0, DRAFT_POOL_SIZE)
	for i in DRAFT_POOL_SIZE - picks.size():
		picks.append(RESERVES[i].id)
	return offer_cards(peer_id, picks, has_recommendation, from_job)


## 试飞指定候选，实际选择、超时和加成都走普通升级流程。
func offer_cards(peer_id: int, picks: Array, recommends_first := false, from_job := false) -> Array:
	_last_draft_id += 1
	_drafts[peer_id] = {"id": _last_draft_id, "cards": picks, "left": DRAFT_TIMEOUT_SECONDS, "chosen": false}
	if recommends_first:
		_drafts[peer_id]["recommends_first"] = true
	if from_job:
		_drafts[peer_id]["from_job"] = true
	draft_opened.emit(peer_id, picks)
	return picks


func _process(delta: float) -> void:
	if _drafts.is_empty() or not GameState.game_running:
		return
	var authority := not NetworkManager.is_online() or multiplayer.is_server()
	for peer_id: Variant in _drafts.keys():
		var d: Dictionary = _drafts[peer_id]
		if bool(d.chosen):
			continue
		d.left = maxf(float(d.left) - delta, 0.0)
		if authority and float(d.left) <= 0.0:
			## 超时自动选第一张。必须要有兜底：否则玩家没看到/没空选卡
			## 时会被永久卡住，拿不到升级收益。
			choose_card(int(peer_id), 0, "timeout")


## index 越界或已选过都忽略。来源供观察者在 card_chosen 中读取。
func choose_card(peer_id: int, index: int, source := "direct") -> bool:
	if not has_draft(peer_id):
		return false
	var d: Dictionary = _drafts[peer_id]
	var cards: Array = d.cards
	if index < 0 or index >= cards.size():
		return false
	if NetworkManager.is_online() and not multiplayer.is_server():
		if peer_id != NetworkManager.local_player_id() or rpc_id(1, "_rpc_request_card", d.id, index, source) != OK:
			return false
		d.pending = true
		return true
	d.chosen = true
	d.source = source
	d.index = index
	var card_id: String = str(cards[index])
	GameState.apply_card(peer_id, card_id)
	card_chosen.emit(peer_id, card_id, index)
	# 先把确认和实际卡层一起送达，再推进排队批次。
	if NetworkManager.is_online() and peer_id != NetworkManager.local_player_id():
		var wire := NetworkManager.peer_for_slot(peer_id)
		if wire > 0:
			GameState.force_sync_to_peer(wire)
	var queued := int(_queued_upgrades.get(peer_id, 0))
	if queued > 0:
		if queued == 1:
			_queued_upgrades.erase(peer_id)
		else:
			_queued_upgrades[peer_id] = queued - 1
		open_draft(peer_id)
		# 即时支援可能没有改动机师属性，下一批不能等掉落或受击才送到加入端。
		GameState._mark_dirty()
	return true


func has_draft(peer_id: int) -> bool:
	var draft := get_draft(peer_id)
	return not draft.is_empty() and not bool(draft.chosen) and not bool(draft.get("pending", false))


func get_draft(peer_id: int) -> Dictionary:
	return _drafts.get(peer_id, {})

func release_unconfirmed_choice(peer_id: int) -> void:
	var draft := get_draft(peer_id)
	if not draft.is_empty() and not bool(draft.chosen):
		draft.erase("pending")


func clear_drafts() -> void:
	_drafts.clear()
	_queued_upgrades.clear()


func snapshot() -> Dictionary:
	return _drafts.duplicate(true)


func receive_draft(peer_id: int, incoming: Dictionary) -> void:
	if incoming.is_empty():
		_drafts.erase(peer_id)
		return
	var current := get_draft(peer_id)
	var current_id := int(current.get("id", 0))
	var incoming_id := int(incoming.id)
	if incoming_id < current_id or (incoming_id == current_id and bool(current.chosen)):
		return
	if bool(incoming.chosen):
		_drafts[peer_id] = incoming
		var index := int(incoming.index)
		card_chosen.emit(peer_id, str(incoming.cards[index]), index)
	elif incoming_id > current_id:
		_drafts[peer_id] = incoming
		draft_opened.emit(peer_id, incoming.cards)
	else:
		# 保留本机已提交标记。房主确认前，同批快照仍可能显示未选。
		current.left = incoming.left


@rpc("any_peer", "reliable")
func _rpc_request_card(draft_id: int, index: int, source: String) -> void:
	if not multiplayer.is_server():
		return
	var sender := NetworkManager.gameplay_sender()
	if sender <= 1 or not GameState.game_running or source not in ["tap", "key"]:
		return
	if int(get_draft(sender).get("id", 0)) == draft_id:
		choose_card(sender, index, source)


static func card_by_id(card_id: String) -> Dictionary:
	for card: Dictionary in CARDS:
		if str(card.id) == card_id:
			return card
	for card: Dictionary in RESERVES:
		if card.id == card_id:
			return card
	return {}


func description(card: Dictionary, peer_id: int) -> String:
	if card.kind == "style":
		return card.desc
	var gain := GameState.card_gain(peer_id, card.id)
	if gain == 0:
		return "已满 · +%d 分" % GameState.MAXED_UPGRADE_SCORE
	match card.id:
		"power": return "威力 +%d" % gain
		"firerate": return "射速 +%d" % gain
		"spread": return "扩散 +%d" % gain
		"vitality": return "生命 +%d" % gain
		"shield": return "充能时间减 %d 秒" % gain
	return card.desc

## 供 UI 读取
static func card_texts() -> Array:
	var out: Array = []
	for card: Dictionary in CARDS:
		out.append({
			"id": card.id, "icon": card.get("icon", card.id), "name": card.name,
			"desc": card.desc, "kind": card.kind,
		})
	return out
