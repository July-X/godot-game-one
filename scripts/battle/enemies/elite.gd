extends CharacterBody2D

const Palette := preload("res://scripts/visuals/palette.gd")

signal elite_died
signal shield_broken_window_started

const MAX_SHIELD: int = 80
const DODGE_RANGE: float = 280.0
const ELITE_CLOSE_ESCAPE_DIST: float = 165.0
const ELITE_CLOSE_ESCAPE_COOLDOWN: float = 0.9
const ELITE_CLOSE_ESCAPE_PUSH: float = 260.0
const ELITE_CLOSE_ESCAPE_STRAFE: float = 170.0
var BASE_SPEED: float = 50.0
const MAX_DIFFICULTY := 2.8
const MIN_FOCUS_SECONDS := 4.0
const MAX_FOCUS_SECONDS := 14.0
const FOCUS_RAMP_END := 15
const SUSTAINED_SECONDS := 6.8
var _counterattack := false
var _counter_ring_fired := false
var difficulty_scale := 1.0
var CHASE_SPEED: float = 65.0
const SHIELD_REGEN_TIME: float = 3.0
const PHASE_B_EXPOSE_DURATION: float = 4.0

var _health: int = 50
var _max_health: int = 50
var _shield: int = MAX_SHIELD
var _max_shield: int = MAX_SHIELD
var _target: Node2D = null
var _shoot_timer: float = 0.0
var entity_id: int = 0

func get_entity_id() -> int:
	return entity_id

func get_network_health() -> float:
	return float(_health)

func get_network_max_health() -> float:
	return float(_max_health)

func has_impact_shield() -> bool:
	return _shield > 0

func get_network_shield() -> float:
	return float(_shield)

func get_network_max_shield() -> float:
	return float(_max_shield)

func apply_network_health(hp: float, max_hp: float) -> void:
	_max_health = max(int(max_hp), 1)
	_health = clampi(int(hp), 0, _max_health)
	_update_health_bar()

func apply_network_shield(shield: float, max_shield: float) -> void:
	var previous := _shield
	_max_shield = max(int(max_shield), 1)
	_shield = clampi(int(shield), 0, _max_shield)
	if _shield > 0:
		_shield_break_played = false
		if _is_network_ghost and _shield < previous:
			SFX.play_shield_hit()
	if _is_network_ghost and previous > 0 and _shield <= 0:
		_clear_route_dodge_preview()
		_play_shield_break_feedback()
		shield_broken_window_started.emit()
	_update_shield_visual_color(0.45)
	_update_shield_bar()

var _is_network_ghost: bool = false
var _attack_pattern: int = 0
var _pattern_timer: float = 0.0
var _dodge_direction: float = 1.0
var _dodge_timer: float = 0.0
var _angry_mode: bool = false
var _dead: bool = false
var _shield_regen_timer: float = SHIELD_REGEN_TIME
var _laser_angle: float = 0.0
var _laser_active: bool = false
var _laser_fire_timer: float = 0.0
var _summon_timer: float = 0.0
var _health_at_phase_change: bool = false
var _close_escape_cooldown: float = 0.0
var _phase_b_timer: float = 0.0
var _phase_c_drone_timer: float = 1.6
var _shield_break_played := false

var _bullet_scene = preload("res://scenes/entities/bullet.tscn")
var _explosion_scene = preload("res://scenes/effects/explosion.tscn")
var _powerup_scene = preload("res://scenes/entities/powerup.tscn")
var _enemy_scene = preload("res://scenes/entities/enemy.tscn")
var _shield_shatter_scene = preload("res://scripts/visuals/shield_shatter_burst.gd")

@onready var _sprite: Sprite2D = $Sprite2D
@onready var _shield_sprite: Sprite2D = $ShieldSprite
var _shield_circle: Node2D = null
@onready var _health_bar: ProgressBar = $HealthBar
@onready var _shield_bar: ProgressBar = $ShieldBar
@onready var _turret_l: Node2D = $TurretL
@onready var _turret_r: Node2D = $TurretR

func _ready() -> void:
	add_to_group("enemies")
	_sprite.texture = SpriteFactory.create_elite_sprite()
	_hide_square_shield_sprite()
	_shield_circle = Node2D.new()
	_shield_circle.set_script(preload("res://scripts/visuals/shield_circle.gd"))
	_shield_circle.z_index = -1
	_shield_circle.position = Vector2(0, 0)
	add_child(_shield_circle)
	_shield_circle.setup(80.0, Color(1.0, 0.7, 0.15, 0.5))
	_shoot_timer = GameState.flight.elite_first_delay()
	_dodge_direction = GameState.flight.elite_first_side()
	_update_health_bar()
	_update_shield_bar()

func set_target(target: Node2D) -> void:
	_target = target

## 普通局中后期，近距离平行齐射基本全中，追踪可收回部分外侧弹道。
## 每位机师单独计算，不把擦弹、主动技能或溅射当成常驻火力。
static func _focused_dps(slot: int, steady: float) -> float:
	var lanes := float(GameState.get_bullet_count(slot))
	if GameState.get_shoot_level(slot) >= 8:
		if not GameState.get_bullet_homing(slot):
			return steady
		lanes *= 0.8
	return maxf(steady, minf(lanes, 5.0) * GameState.get_bullet_damage(slot)
		/ GameState.get_base_shoot_cooldown(slot))

func set_difficulty(mult: float) -> void:
	difficulty_scale = clampf(mult, 1.0, MAX_DIFFICULTY)
	var coop := NetworkManager.is_online()
	var slots: Array[int] = [1]
	if coop:
		for wire in NetworkManager.connected_peers:
			slots.append(NetworkManager.slot_for_peer(wire))
	var progress := 0.0
	if GameState.normal_growth_enabled:
		progress = clampf(inverse_lerp(GameState.FIRST_BOSS_LEVEL, FOCUS_RAMP_END, GameState.level), 0.0, 1.0)
	_counterattack = progress > 0.0
	_counter_ring_fired = false
	var budget := _durability(slots, coop, progress)
	_health = roundi(budget * 2.5 / 3.5)
	_max_health = _health
	_shield = roundi(budget) - _health
	_max_shield = _shield
	_shield_break_played = false
	BASE_SPEED = 50.0 * difficulty_scale
	CHASE_SPEED = 65.0 * difficulty_scale

func _durability(slots: Array[int], coop: bool, progress: float) -> float:
	var total_hp := 0
	var firepower := 0.0
	var focused := 0.0
	for slot in slots:
		if coop and not GameState.is_player_alive(slot):
			continue
		total_hp += GameState.get_max_health(slot)
		var steady := GameState.steady_cannon_dps(slot, coop)
		firepower += steady
		focused += _focused_dps(slot, steady)
	var cap := firepower * MAX_FOCUS_SECONDS
	var floor_hp := lerpf(firepower * MIN_FOCUS_SECONDS, minf(focused * SUSTAINED_SECONDS, cap), progress)
	return clampf(total_hp * 3.5 * difficulty_scale, floor_hp, cap)

func _physics_process(delta: float) -> void:
	if not GameState.game_running or _dead or is_queued_for_deletion():
		return
	if _is_network_ghost:
		if _route_weapon:
			_route_weapon.tick_preview(delta)
		_update_health_bar()
		_update_shield_bar()
		return

	_handle_movement(delta)
	if route_evasion:
		_tick_route_evasion(delta)
	else:
		_handle_dodge(delta)
		_apply_close_range_escape(delta)
	_update_phase_timers(delta)
	if route_evasion:
		_route_weapon.tick(delta, _phase_b_timer > 0.0, _route_dodge_cue > 0.0 or _route_dodge_left > 0.0)
		if _route_weapon.attack_pending():
			velocity = Vector2.ZERO
	else:
		_handle_attacks(delta)
	_update_shield(delta)
	_update_angry_mode()
	_update_health_bar()
	_shoot_timer -= delta
	_close_escape_cooldown = max(_close_escape_cooldown - delta, 0.0)
	_pattern_timer += delta

	move_and_slide()

	_screen_clamp()

	if _target and is_instance_valid(_target):
		var angle: float = global_position.angle_to_point(_target.global_position) + PI * 0.5
		rotation = angle

func _handle_movement(delta: float) -> void:
	if not _target or not is_instance_valid(_target):
		velocity = velocity.move_toward(Vector2.ZERO, 30.0 * delta)
		return

	var to_target: Vector2 = global_position.direction_to(_target.global_position)
	var dist: float = global_position.distance_to(_target.global_position)
	var speed: float = CHASE_SPEED if _angry_mode else BASE_SPEED
	if _phase_b_timer > 0.0:
		speed *= 0.65

	if dist > 400.0:
		velocity = velocity.lerp(to_target * speed, 0.8 * delta)
	elif dist < 200.0:
		velocity = velocity.lerp(-to_target * speed * 0.5, 0.8 * delta)
	else:
		var perp: Vector2 = Vector2(-to_target.y, to_target.x).normalized()
		var strafe_dir: Vector2 = perp * _dodge_direction
		velocity = velocity.lerp(strafe_dir * speed * 0.6, 0.8 * delta)

const RouteAggro := preload("res://scripts/battle/enemies/boss/boss_aggro.gd")
const RouteWeapon := preload("res://scripts/battle/enemies/rift_hunter_attack.gd")
var route_evasion := false
var _route_aggro := RouteAggro.new()
var _route_weapon: RouteWeapon

var _route_pressure_left := 0.0
var _route_pressure_hits := 0
var _route_dodge_cd := 0.0
var _route_dodge_left := 0.0
var _route_dodge_vector := Vector2.ZERO
var _route_dodge_cue := 0.0
var _route_dodge_flash: Tween
var _route_pressure_slot := 0
const ROUTE_DODGE_CUE_SECONDS := 0.20
# 横移要真正绕出原有瞄准线，不只是让机体抖一下。
const ROUTE_DODGE_SECONDS := 0.34
const ROUTE_DODGE_SPEED := 300.0
const ROUTE_DODGE_CLEARANCE := ROUTE_DODGE_SECONDS * ROUTE_DODGE_SPEED + 5.0
signal route_dodge_charging(seconds: float)
signal route_evaded
signal route_attack_changed(snapshot: Dictionary)

func enable_route_combat(entry_seconds: float) -> void:
	route_evasion = true
	_route_weapon = _create_route_weapon(entry_seconds)
	_route_weapon.preview_changed.connect(func(state: Dictionary): route_attack_changed.emit(state))

func _create_route_weapon(entry_seconds: float) -> RouteWeapon:
	var weapon := RouteWeapon.new()
	weapon.configure(self, entry_seconds)
	add_child(weapon)
	return weapon

func route_attack_preview() -> Dictionary:
	return _route_weapon.snapshot() if _route_weapon and not _is_network_ghost else {}

func apply_route_attack_preview(state: Dictionary, recovering: bool) -> void:
	if is_queued_for_deletion():
		return
	if not _route_weapon:
		_route_weapon = _create_route_weapon(0.0)
	_route_weapon.apply_preview(state, recovering)

func _tick_route_evasion(delta: float) -> void:
	if NetworkManager.is_online():
		_route_aggro.advance(delta)
	_route_pressure_left = maxf(0.0, _route_pressure_left - delta)
	_route_dodge_cd = maxf(0.0, _route_dodge_cd - delta)
	if _route_pressure_left <= 0.0:
		_route_pressure_hits = 0
	if _shield <= 0 or _phase_b_timer > 0.0:
		_route_dodge_cue = 0.0
		_route_dodge_left = 0.0
		return
	if _route_weapon.attack_pending():
		return
	if _route_dodge_cue > 0.0:
		_route_dodge_cue = maxf(0.0, _route_dodge_cue - delta)
		if _route_dodge_cue == 0.0:
			_route_dodge_left = ROUTE_DODGE_SECONDS
			route_evaded.emit()
	if _route_dodge_left > 0.0:
		_route_dodge_left = maxf(0.0, _route_dodge_left - delta)
		velocity = _route_dodge_vector * ROUTE_DODGE_SPEED
		return
	if _route_dodge_cue > 0.0 or _route_dodge_cd > 0.0 or _route_pressure_hits < 3:
		return
	var pilot := _target
	if NetworkManager.is_online() and _route_pressure_slot > 0:
		var attacker: Node2D = get_parent()._players.get(_route_pressure_slot)
		if is_instance_valid(attacker) and not GameState.is_player_downed(_route_pressure_slot):
			pilot = attacker
	if not is_instance_valid(pilot):
		return
	var side := pilot.global_position.direction_to(global_position).orthogonal()
	var bounds := Rect2(Vector2(64, 70), NetworkManager.battle_size(self) - Vector2(128, 140))
	var left := global_position + side * ROUTE_DODGE_CLEARANCE
	var right := global_position - side * ROUTE_DODGE_CLEARANCE
	if side.is_zero_approx() or not (bounds.has_point(left) or bounds.has_point(right)):
		return
	_route_dodge_vector = side if bounds.has_point(left) and (not bounds.has_point(right)
		or left.distance_squared_to(bounds.get_center()) < right.distance_squared_to(bounds.get_center())) else -side
	_route_pressure_hits = 0
	_route_dodge_cd = 4.0
	_route_dodge_cue = ROUTE_DODGE_CUE_SECONDS
	play_route_dodge_preview(_route_dodge_cue)
	route_dodge_charging.emit(_route_dodge_cue)

func get_route_dodge_cue_left() -> float:
	return _route_dodge_cue if _shield > 0 and not _dead else 0.0

func play_route_dodge_preview(seconds: float) -> void:
	if _dead or _shield <= 0 or seconds <= 0.0:
		return
	_clear_route_dodge_preview()
	_render_route_dodge_preview(seconds)
	_route_dodge_flash = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_route_dodge_flash.tween_method(_render_route_dodge_preview, seconds, 0.0, seconds)

func _render_route_dodge_preview(left: float) -> void:
	var elapsed := ROUTE_DODGE_CUE_SECONDS - left
	var intensity := minf(elapsed / 0.12, left / 0.08)
	modulate = Color.WHITE.lerp(Color(0.55, 1.0, 1.0), clampf(intensity, 0.0, 1.0))

func _clear_route_dodge_preview() -> void:
	if _route_dodge_flash and _route_dodge_flash.is_running():
		_route_dodge_flash.kill()
		modulate = Color.WHITE

var _dodge_frame_skip: int = 0

func _handle_dodge(delta: float) -> void:
	_dodge_timer -= delta
	if _dodge_timer <= 0:
		_dodge_direction *= -1.0
		_dodge_timer = GameState.flight.elite_turn_delay()
	_dodge_frame_skip += 1
	if _dodge_frame_skip % 6 == 0:
		dodge_nearby_bullets()

func _apply_close_range_escape(delta: float) -> void:
	if _close_escape_cooldown > 0.0:
		return
	if not _target or not is_instance_valid(_target):
		return
	var dist: float = global_position.distance_to(_target.global_position)
	if dist > ELITE_CLOSE_ESCAPE_DIST:
		return
	var to_target: Vector2 = global_position.direction_to(_target.global_position)
	var away: Vector2 = -to_target
	var side: Vector2 = Vector2(-to_target.y, to_target.x) * _dodge_direction
	var escape_vel: Vector2 = away * ELITE_CLOSE_ESCAPE_PUSH + side * ELITE_CLOSE_ESCAPE_STRAFE
	velocity += escape_vel * delta
	_close_escape_cooldown = ELITE_CLOSE_ESCAPE_COOLDOWN
	_dodge_direction *= -1.0

func dodge_nearby_bullets() -> void:
	if not _target or not is_instance_valid(_target):
		return
	var bullets := get_tree().get_nodes_in_group("player_bullets")
	var dodge_force: Vector2 = Vector2.ZERO
	for bullet in bullets:
		if not bullet.is_inside_tree():
			continue
		var to_bullet: Vector2 = global_position.direction_to(bullet.global_position)
		var dist: float = global_position.distance_to(bullet.global_position)
		if dist < DODGE_RANGE:
			var intensity: float = 1.0 - dist / DODGE_RANGE
			var dodge_dir: Vector2 = Vector2(-to_bullet.y, to_bullet.x).normalized()
			dodge_force += dodge_dir * intensity * 300.0
	if dodge_force != Vector2.ZERO:
		var step := get_physics_process_delta_time() if GameState.flight.fixed_clock else get_process_delta_time()
		velocity += dodge_force * step

func _handle_attacks(delta: float) -> void:
	if _shoot_timer <= 0.0 and _target and is_instance_valid(_target):
		if _shield > 0:
			_shoot_timer = 2.2
			_attack_narrow_fan()
			return
		var hp_ratio: float = float(_health) / max(float(_max_health), 1.0)
		# 集火可能在冷却内直接打到残血。先用这一轮打缺口环射，下一轮再预判。
		if _counterattack and hp_ratio <= 0.7 and not _counter_ring_fired:
			_counter_ring_fired = true
			_shoot_timer = 1.5
			_attack_ring()
			return
		if _phase_b_timer > 0.0 and (not _counterattack or hp_ratio > 0.35):
			_shoot_timer = 1.8
			_attack_targeted_burst()
			return
		if hp_ratio > 0.35:
			_shoot_timer = 3.0
			_attack_ring()
		else:
			_shoot_timer = 1.4
			_attack_triple_predictive()

func _get_fire_rate() -> float:
	var base: float = 1.5 if not _angry_mode else 0.8
	return base + GameState.flight.elite.between(-0.2, 0.3)

func _spawn_enemy_bullet(pos: Vector2, angle: float, damage: float, speed := 600.0,
		color := Color.WHITE, reliable := false) -> void:
	var bullet := Pool.acquire("bullet", _bullet_scene)
	get_tree().current_scene.add_child(bullet)
	bullet.setup(pos, angle, damage, false, 1, speed)
	bullet.modulate = color
	if NetworkManager.is_online():
		var scene := get_tree().current_scene
		if scene and scene.has_method("register_bullet_spawn"):
			scene.register_bullet_spawn(pos, angle, damage, false, 1, speed, color, -1, reliable)

func route_live_pilots() -> Array[Node2D]:
	var pilots: Array[Node2D] = []
	if not NetworkManager.is_online():
		if is_instance_valid(_target) and not _target.is_queued_for_deletion():
			pilots.append(_target)
		return pilots
	var actors: Dictionary = get_parent()._players
	for slot in GameState.get_alive_player_ids():
		var actor: Node2D = actors.get(slot)
		if is_instance_valid(actor) and not actor.is_queued_for_deletion() and not GameState.is_player_downed(slot):
			pilots.append(actor)
	return pilots

func choose_route_line_target(pilots: Array[Node2D]) -> Node2D:
	if pilots.size() == 1:
		return pilots[0]
	var scores := {}
	var positions := {}
	var actors: Dictionary = get_parent()._players
	for pilot in pilots:
		var slot: int = pilot.peer_id
		positions[slot] = pilot.global_position
		scores[slot] = 1.0 - clampf(absf(global_position.distance_to(pilot.global_position) - 340.0) / 650.0, 0.0, 1.0)
	var ranked := _route_aggro.rank("line", scores, positions, _max_health + _max_shield)
	_route_aggro.select("line", ranked[0])
	return actors[ranked[0]]

func _attack_narrow_fan() -> void:
	var pilot := _target
	if not is_instance_valid(pilot):
		return
	var angle: float = global_position.angle_to_point(pilot.global_position)
	var count: int = 5
	var spread_angle: float = deg_to_rad(22.0)
	var start_a: float = angle - spread_angle * 0.5
	var step: float = spread_angle / max(count - 1, 1)
	for i in range(count):
		var a: float = start_a + step * i
		_spawn_enemy_bullet(global_position + Vector2.from_angle(a) * 28, a, 2.0, 520.0, Palette.ENEMY_BULLET_MID)
	SFX.play_enemy_volley()

func _attack_targeted_burst() -> void:
	var pilot := _target
	if not is_instance_valid(pilot):
		return
	var burst_count: int = 3
	for i in range(burst_count):
		var angle: float = global_position.angle_to_point(pilot.global_position)
		var spread_offset: float = deg_to_rad(GameState.flight.elite_burst_angle())
		var a: float = angle + spread_offset
		_spawn_enemy_bullet(global_position + Vector2.from_angle(a) * 28, a, 3.0, 620.0, Color(1.0, 0.18, 0.15, 1.0))
	SFX.play_enemy_volley()

func _attack_ring() -> void:
	var count: int = 14
	for i in range(count):
		if i % 7 == 0:
			continue
		var a: float = float(i) * TAU / float(count)
		_spawn_enemy_bullet(global_position + Vector2.from_angle(a) * 28, a, 1.0, 380.0, Palette.ENEMY_BULLET_SLOW)
	SFX.play_enemy_volley()
	var scene_d := get_tree().current_scene
	if scene_d != null and scene_d.has_method("emit_hit_feedback"):
		scene_d.emit_hit_feedback(scene_d.SHAKE_ELITE_DEATH, 0.12, false)

func _attack_triple_predictive() -> void:
	var pilot := _target
	if not is_instance_valid(pilot):
		return
	var target_vel := Vector2.ZERO
	var maybe_velocity: Variant = pilot.get("velocity")
	if typeof(maybe_velocity) == TYPE_VECTOR2:
		target_vel = maybe_velocity
	var lead_target: Vector2 = pilot.global_position + target_vel * 0.35
	var base: float = global_position.angle_to_point(lead_target)
	for i in range(3):
		var offset := (i - 1) * 0.08
		var a: float = base + offset
		_spawn_enemy_bullet(global_position + Vector2.from_angle(a) * 30, a, 3.0, 620.0, Color(1.0, 0.1, 0.12, 1.0))
	SFX.play_enemy_volley()

func _attack_summon_minions() -> void:
	var battle := get_tree().current_scene as Node2D
	for i in range(2):
		var enemy := _enemy_scene.instantiate()
		enemy.position = battle.to_local(global_position + Vector2(GameState.flight.elite.between(-40, 40), GameState.flight.elite.between(-40, 40)))
		enemy.enemy_type = GameState.flight.elite.index(3)
		enemy.health = 2
		enemy.move_speed = 50.0
		enemy.shoot_cooldown = 1.8
		enemy.drop_chance = 0.0
		if _target and is_instance_valid(_target):
			enemy.set_target(_target)
		battle.add_enemy(enemy)

func _update_angry_mode() -> void:
	_angry_mode = _health <= _max_health * 0.35 and _shield <= 0

func _update_phase_timers(delta: float) -> void:
	if _phase_b_timer > 0.0:
		_phase_b_timer = max(_phase_b_timer - delta, 0.0)
	var hp_ratio: float = float(_health) / max(float(_max_health), 1.0)
	if _shield <= 0 and hp_ratio <= 0.7 and hp_ratio > 0.35:
		_phase_c_drone_timer -= delta
		if _phase_c_drone_timer <= 0.0:
			if route_evasion and _route_weapon.attack_pending():
				return
			_phase_c_drone_timer = 6.0
			_attack_summon_minions()
			if route_evasion:
				_route_weapon.delay_after_summon()

func _update_shield(delta: float) -> void:
	if _dead:
		return
	if _shield <= 0 and _health > 0:
		_shield_regen_timer -= delta
		if _shield_regen_timer <= 0:
			_shield_regen_timer = SHIELD_REGEN_TIME
	if _shield > 0:
		var alpha: float = 0.25 + 0.25 * abs(sin(Time.get_ticks_msec() * 0.003))
		_update_shield_visual_color(alpha)
		_update_shield_bar()
	else:
		_hide_square_shield_sprite()
		_update_shield_bar()

func take_bomb_damage(slot: int) -> void:
	take_damage(floori(_max_shield * 0.60 if _shield > 0 else _max_health * 0.20), slot, true)

func take_damage(amount: int = 1, killer_peer_id: int = -1, bomb := false) -> void:
	if _dead:
		return
	if _shield > 0:
		if route_evasion and amount > 0:
			if _route_pressure_hits == 0:
				_route_pressure_left = 1.0
			_route_pressure_hits += 1
			_route_pressure_slot = killer_peer_id
		if route_evasion and NetworkManager.is_online():
			_route_aggro.record_damage(killer_peer_id, minf(_shield, amount))
		_shield -= amount
		if _shield > 0:
			SFX.play_shield_hit()
		if _shield_circle: _shield_circle.set_color(Color(1.0, 0.9, 0.5, 0.9))
		_flash_shield_bar()
		_update_shield_bar()
		var tween := create_tween()
		tween.tween_callback(func(): if _shield_circle: _shield_circle.set_color(Color(0.8, 0.5, 0.1, 0.5)))
		if _shield <= 0:
			if route_evasion:
				_route_weapon.cancel()
				if _route_dodge_left > 0.0:
					velocity = Vector2.ZERO
				_route_dodge_cue = 0.0
				_route_dodge_left = 0.0
			_clear_route_dodge_preview()
			_shield_break_effect()
			_phase_b_timer = PHASE_B_EXPOSE_DURATION
			if _counterattack:
				_shoot_timer = minf(_shoot_timer, 1.15)
			shield_broken_window_started.emit()
			## 破盾是玩家集火成功的里程碑：给强震屏 + 短定格，
			## 让"打穿了"这个瞬间有分量，能直观告诉玩家现在是输出窗口
			var scene := get_tree().current_scene
			if scene != null and scene.has_method("emit_hit_feedback"):
				scene.emit_hit_feedback(scene.SHAKE_ELITE_SHIELD_BREAK, 0.09, false)
		return
	var applied_damage: int = amount
	if _phase_b_timer > 0.0 and not bomb:
		applied_damage = int(ceil(float(amount) * 1.25))
	if route_evasion and NetworkManager.is_online():
		_route_aggro.record_damage(killer_peer_id, minf(_health, applied_damage))
	_health -= applied_damage
	modulate = Color(2, 2, 2, 1)
	var tween := create_tween()
	tween.tween_property(self, "modulate", Color(1, 1, 1, 1), 0.08)
	if _health <= 0:
		_die(killer_peer_id)

func _shield_break_effect() -> void:
	_play_shield_break_feedback()
	_shield_regen_timer = SHIELD_REGEN_TIME
	if _shield_circle:
		_shield_circle.set_color(Color(0, 0, 0, 0))
	_update_shield_bar()

func force_network_shield_destroyed() -> void:
	_shield = 0
	_clear_route_dodge_preview()
	_play_shield_break_feedback()
	_update_shield_visual_color(0.0)
	_update_shield_bar()

## 可靠快照和显式破盾通知都可能先到，两端共用一次表现。
func _play_shield_break_feedback() -> void:
	if _shield_break_played:
		return
	_shield_break_played = true
	SFX.play_shield_break()
	var burst = _shield_shatter_scene.new()
	burst.z_index = -1
	get_tree().current_scene.add_child(burst)
	burst.global_position = global_position
	burst.setup(78.0, Color(1.0, 0.72, 0.18, 0.85), 22, true)

func _update_health_bar() -> void:
	if _health_bar:
		_health_bar.max_value = _max_health
		_health_bar.value = _health

func _hide_square_shield_sprite() -> void:
	## 旧 ShieldSprite 使用方形渐变纹理，在 Android 双屏测试里会露出外框。
	## 精英盾只保留 shield_circle.gd 绘制的圆形光晕。
	if _shield_sprite:
		_shield_sprite.visible = false

func _update_shield_visual_color(alpha: float) -> void:
	_hide_square_shield_sprite()
	if _shield_circle == null:
		return
	if _shield <= 0:
		_shield_circle.visible = false
		return
	_shield_circle.visible = true
	var shield_ratio: float = float(_shield) / max(float(_max_shield), 1.0)
	var intensity: float = 0.4 + (1.0 - shield_ratio) * 0.5
	_shield_circle.set_color(Color(0.8 + intensity * 0.2, 0.5 + intensity * 0.3, 0.1, alpha))

func _update_shield_bar() -> void:
	_hide_square_shield_sprite()
	if _shield_circle:
		_shield_circle.visible = _shield > 0
	if _shield_bar == null:
		return
	_shield_bar.max_value = _max_shield
	_shield_bar.value = _shield
	_shield_bar.visible = _shield > 0
	if _shield > 0:
		var ratio: float = float(_shield) / max(float(_max_shield), 1.0)
		_shield_bar.modulate = Color(1.0, 0.78 + ratio * 0.22, 0.2 + ratio * 0.08, 1.0)
	else:
		_shield_bar.modulate = Color(1, 1, 1, 0.0)

func _flash_shield_bar() -> void:
	if _shield_bar == null or _shield <= 0:
		return
	_shield_bar.modulate = Color(1.4, 1.1, 0.5, 1.0)
	var tween := create_tween()
	tween.tween_property(_shield_bar, "modulate", Color(1.0, 0.85, 0.3, 1.0), 0.08)
	tween.tween_property(_shield_bar, "modulate", Color(1.0, 0.78 + (float(_shield) / max(float(_max_shield), 1.0)) * 0.22, 0.2 + (float(_shield) / max(float(_max_shield), 1.0)) * 0.08, 1.0), 0.16)

func _die(killer_peer_id: int = -1) -> void:
	_dead = true
	if route_evasion:
		_route_weapon.cancel()
	elite_died.emit()
	GameState.add_kill(killer_peer_id)
	GameState.add_score(1000 * GameState.level, killer_peer_id)
	call_deferred("play_death_feedback")
	call_deferred("_spawn_rewards")
	queue_free()

func play_death_feedback() -> void:
	for i in 4:
		var exp = _explosion_scene.instantiate()
		if i == 0:
			exp.setup_combat(0.25, 1.05, 73.0)
		else:
			exp.setup_combat(0.25, 0.52)
		get_tree().current_scene.add_child(exp)
		exp.global_position = global_position + Vector2(randf_range(-17, 17), randf_range(-17, 17))
	SFX.play_elite_death()

func _spawn_rewards() -> void:
	var types: Array[String] = ["heal", "bomb", "spread", "speed", "heal", "power", "heal", "power", "speed", "spread", "heal", "bomb"]
	var alive_ids: Array[int] = []
	if NetworkManager.is_online() and multiplayer.is_server():
		alive_ids = GameState.get_alive_player_ids()
	var assign_idx: int = 0
	for i in range(types.size()):
		var type: String = types[i]
		var pu = _powerup_scene.instantiate()
		get_tree().current_scene.add_child(pu)
		var step: float = PI / max(float(types.size() - 1), 1.0)
		var angle: float = -PI * 0.85 + step * float(i)
		var offset := Vector2(cos(angle), sin(angle)) * GameState.flight.elite.between(26.0, 58.0)
		pu.global_position = global_position + offset
		pu.setup(type)
		if alive_ids.size() > 0:
			var assigned_peer_id: int = alive_ids[assign_idx % alive_ids.size()]
			pu.set_meta("assigned_peer_id", assigned_peer_id)
			assign_idx += 1
		if NetworkManager.is_online() and multiplayer.is_server():
			var scene := get_tree().current_scene
			if scene and scene.has_method("register_powerup_entity"):
				scene.register_powerup_entity(pu, type)

func _screen_clamp() -> void:
	var screen := NetworkManager.battle_size(self)
	var margin: float = 60.0
	if global_position.x < margin:
		global_position.x = margin
		velocity.x = abs(velocity.x) * 0.5
	elif global_position.x > screen.x - margin:
		global_position.x = screen.x - margin
		velocity.x = -abs(velocity.x) * 0.5
	if global_position.y < margin:
		global_position.y = margin
		velocity.y = abs(velocity.y) * 0.5
	elif global_position.y > screen.y - margin:
		global_position.y = screen.y - margin
		velocity.y = -abs(velocity.y) * 0.5
