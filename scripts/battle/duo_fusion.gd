extends Node
## 普通双人母舰战。只有房主可以改变阶段、批准开火或决定解体位置。
const Wings := preload("res://scripts/visuals/fusion_wings.gd")
const PanelKey := preload("res://scripts/ui/fusion_button.gd")
const DURATION := 8.0
const INVITE := 6.0
const FULL := 1.8
const MINIMUM := 0.6
const ASSIST := 0.6
const POWER := 0.045
const SEPARATION := 88.0

@onready var battle := get_parent() as Node2D
var panel := PanelKey.new()
var wings := Wings.new()
var available := false
var active := false
var invite_from := 0
var left := 0.0
var charge := 0.0
var epoch := 0
var shots := 0
var _eid := 0
var _spent := 0
var _guest := 0
var _refresh := 0.0
var _ticket := 0

func _ready() -> void:
	battle._hud.add_child(panel)
	panel.action.connect(press)
	add_child(wings)

func _input(event: InputEvent) -> void:
	if panel.visible and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE:
		get_viewport().set_input_as_handled()
		press()

func _can_play() -> bool:
	return NetworkManager.is_online() and GameState.game_running and battle._lan_frozen_frame < 0 \
		and NetworkManager.recovery.deadline == 0 and not battle._fallback_in_progress

func _pair_ready() -> bool:
	var boss: Node = battle._boss
	if not is_instance_valid(boss) or boss.is_queued_for_deletion() or boss.get_network_health() <= 0.0:
		return false
	if boss._entry_tween and boss._entry_tween.is_running():
		return false
	if not battle._player_entry_ready or battle._alive_players.size() != 2:
		return false
	for slot: int in [1, NetworkManager.recovery.guest_slot]:
		var pilot: Node = battle._players.get(slot)
		if not is_instance_valid(pilot) or pilot.is_downed or not battle._alive_players.has(slot) \
				or not GameState.is_player_alive(slot):
			return false
	return true

func _physics_process(delta: float) -> void:
	if not _can_play():
		return
	if multiplayer.is_server():
		if not _pair_ready():
			finish()
			return
		var eid: int = battle._boss.entity_id
		if _eid != eid:
			finish()
			_eid = eid
			_guest = NetworkManager.recovery.guest_slot
			shots = 0
		if not active and not available and _spent != eid:
			available = true
			_publish()
	if not active and not available:
		return
	if active:
		var driver: Node2D = battle._players.get(1)
		var gunner: Node2D = battle._players.get(_guest)
		if is_instance_valid(driver) and is_instance_valid(gunner):
			gunner.global_position = driver.global_position
		charge = minf(FULL, charge + delta)
		if wings.energy < 1.0 and charge >= FULL and not multiplayer.is_server():
			SFX.play_ui_select()
		wings.energy = charge / FULL
	if active or invite_from != 0:
		left = maxf(0.0, left - delta)
		if multiplayer.is_server():
			if left == 0.0:
				if active:
					finish()
				else:
					invite_from = 0
					_ticket += 1
					_publish()
			elif active:
				_refresh -= delta
				if _refresh <= 0.0:
					_publish()
	panel.sync(self, battle._hud)

func press() -> void:
	if not _can_play() or not (available or active):
		return
	if multiplayer.is_server():
		if not active:
			_confirm(1)
	elif not active or charge >= MINIMUM:
		_request.rpc_id(1, GameState.get_sync_round(), _eid, _ticket, active, shots)

@rpc("any_peer", "reliable", "call_remote")
func _request(round_id: int, eid: int, ticket: int, fire: bool, shot: int) -> void:
	if not multiplayer.is_server():
		return
	if not _can_play() or round_id != GameState.get_sync_round() or eid != _eid or ticket != _ticket:
		return
	var sender := NetworkManager.gameplay_sender()
	if sender <= 1 or sender != _guest or not _pair_ready() or battle._boss.entity_id != eid:
		return
	if not fire:
		_confirm(sender)
	elif active and shot == shots and charge >= MINIMUM and left > 0.0:
		_fire()

func _confirm(slot: int) -> void:
	if not available or not _pair_ready() or battle._boss.entity_id != _eid or slot == invite_from:
		return
	if invite_from == 0:
		invite_from = slot
		left = INVITE
	else:
		invite_from = 0
		_spent = _eid
		available = false
		left = DURATION
		charge = FULL
		_ticket += 1
		_set_active(true)
	_publish()

func assist() -> void:
	if active and multiplayer.is_server() and _can_play():
		charge = minf(FULL, charge + ASSIST)
		wings.boost()
		_publish("boost")

func _fire() -> void:
	var boss: Node2D = battle._boss
	var strength := charge / FULL
	charge = 0.0
	shots += 1
	var target := boss.global_position
	var driver: Node2D = battle._players[1]
	var offset := driver.global_position - target
	# 将亮点放在迎弹侧，避免被母舰不透明的中心完全遮住。
	var radius := 68.0 if boss.has_impact_shield() else 36.0
	target += offset.limit_length(radius) * minf(1.0, offset.length() / 125.0)
	# 先发射再扣血，致命一炮同步在母舰退场之前。
	wings.fire(target, strength)
	_publish("fire", target, strength)
	boss.take_damage(boss.get_network_max_health() * POWER * strength * strength, _guest)

func _set_active(value: bool, release := Vector2.ZERO) -> void:
	if active == value:
		return
	active = value
	var driver: Node2D = battle._players.get(1)
	var gunner: Node2D = battle._players.get(_guest)
	battle._player_target_positions.erase(_guest)
	if value:
		wings.mount(driver, gunner)
	if is_instance_valid(gunner):
		gunner.set_gunner(value, driver.global_position if value else release)
	if value:
		SFX.play_fusion()
	else:
		wings.unmount()
		if is_instance_valid(gunner):
			battle._player_target_positions[_guest] = release
	battle._hud._skill_bar.visible = not (active and NetworkManager.local_player_id() == _guest)

func finish(notify := true) -> void:
	if not active and not available:
		return
	var release := Vector2.ZERO
	if active:
		var driver: Node2D = battle._players.get(1)
		var field := NetworkManager.battle_size(battle)
		release = driver.global_position if is_instance_valid(driver) else field * 0.5
		release.x += SEPARATION if release.x < field.x * 0.5 else -SEPARATION
		epoch += 1
		_set_active(false, release)
	available = false
	invite_from = 0
	_ticket += 1
	left = 0.0
	charge = 0.0
	panel.hide()
	if notify and multiplayer.is_server() and _can_play():
		_publish("end", release)

## 换线时双方都收起合体，重连只恢复已消费的次数、输入代次和真实分离位置。
func suspend() -> void:
	finish(false)
	wings.clear_effects()

func checkpoint() -> Dictionary:
	return {"spent": _spent, "epoch": epoch, "ticket": _ticket}

func restore(state: Dictionary) -> void:
	suspend()
	_spent = state.spent
	epoch = state.epoch
	_ticket = state.ticket

func _publish(event := "", at := Vector2.ZERO, strength := 0.0) -> void:
	_refresh = 0.25
	_receive.rpc(GameState.get_sync_round(), _eid, _ticket, epoch, _guest, available, active,
		invite_from, left, charge, shots, event, at, strength)
	panel.sync(self, battle._hud)

@rpc("authority", "reliable", "call_remote")
func _receive(round_id: int, eid: int, ticket: int, generation: int, guest: int, offered: bool,
		docked: bool, inviter: int, remaining: float, energy: float, count: int,
		event: String, at: Vector2, strength: float) -> void:
	if not _can_play() or round_id != GameState.get_sync_round() or ticket < _ticket or eid < _eid:
		return
	if event != "end" and (not is_instance_valid(battle._boss) or battle._boss.entity_id != eid):
		return
	if guest != NetworkManager.local_player_id() or (docked and (
			not is_instance_valid(battle._players.get(1)) or not is_instance_valid(battle._players.get(guest)))):
		return
	_eid = eid
	_guest = guest
	_ticket = ticket
	epoch = generation
	available = offered
	invite_from = inviter
	left = remaining
	charge = energy
	shots = count
	_set_active(docked, at)
	if event == "fire":
		wings.fire(at, strength)
	elif event == "boost":
		wings.boost()
	panel.sync(self, battle._hud)
