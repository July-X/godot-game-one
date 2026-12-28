extends Node2D

# Vector drawing uses pixel coordinates so the hulls stay legible at the
# original sprite scale. The hurtbox still belongs to Enemy.
const INK := Color("#101828")
const HOT := Color("#ffbf76")
const COOL := Color("#6ae6f1")
const Palette = preload("res://scripts/visuals/palette.gd")
const HullBatch := preload("res://scripts/battle/enemies/hull_batch.gd")
const CHARGE_COLORS := [Palette.ENEMY_BULLET_FAST, Palette.ENEMY_BULLET_MID, Palette.ENEMY_BULLET_SLOW]
const GLOW_SEGMENTS := 64

var ship: Node2D
var drawn_warning_stamp := -1
var warning_visible_usec := 0
var _age := 0.0
var _flight_time := 0.0
var _next_draw := 0.0
var _charge := Node2D.new()
var _ring_hub: Node2D
static var _glow_disk: ArrayMesh
# 巡航只按机型、尾焰帧缓存顶点，不把角度、时间或节点存入键。蓄力与开火按实时状态绘制。
static var _flight_shapes: Dictionary[Vector4i, HullBatch] = {}
var _hull_batch: HullBatch
var _jet_frame := 0

func _ready() -> void:
	# 同一编队的巡航尾焰错开刷新。出招仍由 phase_changed 当帧重画整机和预警。
	_next_draw = (1 + ship.get_index() % 3) / 60.0
	if ship.enemy_type == 2 and not ship.is_transport and not ship.is_sentry:
		# 圆盘跟随机身变换，旋臂和亮芯刷新时不用重新生成三圈底色。
		_ring_hub = Node2D.new()
		_ring_hub.show_behind_parent = true
		_ring_hub.draw.connect(_draw_hub)
		add_child(_ring_hub)
	_charge.z_index = -1
	_charge.draw.connect(_draw_charge)
	add_child(_charge)
	_charge.set_as_top_level(true)
	_charge.global_transform = Transform2D.IDENTITY

func _process(delta: float) -> void:
	# 掩护试飞先救队友，后翼的预警与房主的开火时钟一起停住。
	if ship.attack_phase == ship.AttackPhase.FOLLOW_THROUGH and GameState.rescue_peer_id and GameState.flight.is_escort():
		return
	var previous_age := _age
	_age += delta
	_flight_time += delta
	if ship.attack_release and previous_age < 0.10 and _age >= 0.10:
		queue_redraw()
	if ship.attack_phase in [ship.AttackPhase.PREPARE, ship.AttackPhase.FOLLOW_THROUGH]:
		_charge.queue_redraw()
	elif ship.attack_phase == ship.AttackPhase.FLIGHT:
		_next_draw -= delta
		if _next_draw <= 0.0:
			_next_draw = 1.0 / 20.0
			queue_redraw()

func phase_changed() -> void:
	_age = 0.0
	warning_visible_usec = 0
	queue_redraw()
	_charge.queue_redraw()

func _draw() -> void:
	var phase: int = ship.attack_phase
	var preparing: bool = phase == ship.AttackPhase.PREPARE
	var following: bool = phase == ship.AttackPhase.FOLLOW_THROUGH
	var recovering: bool = phase == ship.AttackPhase.RECOVER
	var firing: bool = ship.attack_release and _age < 0.10
	var flying: bool = phase == ship.AttackPhase.FLIGHT and not firing
	_jet_frame = int(fmod(_flight_time * 22.0, 5.0)) if ship.is_transport else int(fmod(_flight_time * 18.0, 4.0))
	var key := Vector4i(ship.enemy_type, int(ship.is_sentry), int(ship.is_transport), _jet_frame)
	if flying and _flight_shapes.has(key):
		_hull_batch = _flight_shapes[key]
	else:
		_hull_batch = HullBatch.new()
		_build_shape(preparing, following, firing, recovering)
		if flying:
			_flight_shapes[key] = _hull_batch
	if _ring_hub:
		_draw_ring(preparing or following)
	else:
		_hull_batch.draw(get_canvas_item(), global_rotation)

func _build_shape(preparing: bool, following: bool, firing: bool, recovering: bool) -> void:
	var charging := preparing or following
	if ship.is_transport:
		_draw_transport()
	elif ship.is_sentry:
		if ship.enemy_type == 1:
			_draw_claw(charging, firing, recovering)
		else:
			_draw_echo(preparing, following, firing, recovering)
	else:
		match ship.enemy_type:
			0: _draw_needle(charging, firing, recovering)
			1: _draw_shear(charging, firing, recovering, charging and ship.attack_first_count == 2)
			2: _draw_ring_arm(charging, firing, recovering)

func _draw_transport() -> void:
	# 两节方货舱与并列短尾迹使用同一轴线，静音时也能看出行进方向。
	_hull([Vector2(-10, -20), Vector2(10, -20), Vector2(18, -10), Vector2(18, 17),
		Vector2(11, 20), Vector2(-11, 20), Vector2(-18, 17), Vector2(-18, -10)], Color("#78504a"))
	_rect(-9, -18, 18, 7, INK)
	_rect(-7, -17, 14, 3, COOL)
	_rect(-5, -17, 6, 1, Color("#e6fff7"))
	for y in [-9, 4]:
		_rect(-12, y, 24, 11, INK)
		_rect(-11, y + 1, 22, 8, Color("#dea659"))
		_rect(-11, y + 1, 22, 2, Color("#ffe7a5"))
		_rect(-11, y + 8, 22, 1, Color("#996141"))
		for x in [-8, 5]:
			_rect(x, y, 3, 10, Color("#714546"))
			_rect(x, y + 1, 2, 3, Color("#fff5c2"))
	for side in [-1, 1]:
		_hull_batch.stroke([Vector2(10 * side, -18), Vector2(16 * side, -9), Vector2(16 * side, 13)],
			Color("#edbd7d"), 2.0)
		_rect(side * 9 - 3, 15, 6, 5, INK)
	for x: float in [-11.0, 7.0]:
		_rect(x, 19, 4, 8, COOL)
		_rect(x, 31, 4, 6 + _jet_frame, Color(0.42, 0.90, 0.95, 0.45))

func _draw_charge() -> void:
	var preparing: bool = ship.attack_phase == ship.AttackPhase.PREPARE
	var following: bool = ship.attack_phase == ship.AttackPhase.FOLLOW_THROUGH
	if not preparing and not following:
		return
	if preparing and drawn_warning_stamp != ship.attack_stamp:
		drawn_warning_stamp = ship.attack_stamp
		if not ship._is_network_ghost and not RenderingServer.frame_post_draw.is_connected(_mark_warning_visible):
			RenderingServer.frame_post_draw.connect(_mark_warning_visible, CONNECT_ONE_SHOT)
	var first: int = ship.attack_first_count
	var tint: Color = CHARGE_COLORS[ship.enemy_type]
	if ship.is_sentry and not GameState.flight.is_escort():
		_draw_bonus(ship.attack_origin)
	var duration: float = ship.FOLLOW_THROUGH_SECONDS if following else ship.warning_duration()
	var heat := smoothstep(0.0, duration, _age)
	for index in range(first if following else 0, ship.attack_angles.size()):
		var dir := Vector2.from_angle(ship.attack_angles[index])
		var at: Vector2 = ship.attack_muzzle(index) + dir * 3.0
		# 补射口先留微光，轮到这一批才开始聚拢。每颗火星都留在机身附近。
		if not following and index >= first:
			_glow(at, 2.0, Color(tint, 0.62))
			continue
		var radius := 2.2 + heat * 1.9
		_glow(at, radius * 2.5, Color(tint, .12 + .08 * heat))
		_glow(at, radius * 1.55, Color(tint, .35))
		_glow(at, radius, tint)
		_glow(at, radius * .57, Color("#fff1d2"))
		if heat < .94:
			for side in [-1.0, 1.0]:
				var offset := dir.rotated(side * (.72 - .45 * heat)) * (15.0 - 12.0 * heat)
				_glow(at + offset, 1.2, Color(tint, .86))

# 各个炮口和火星只变换大小、位置与颜色，共用一个单位圆。
func _glow(at: Vector2, radius: float, tint: Color) -> void:
	if not _glow_disk:
		var vertices := PackedVector2Array()
		for i in GLOW_SEGMENTS:
			vertices.append(Vector2.from_angle(i * TAU / GLOW_SEGMENTS))
		var data := []
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX] = vertices
		data[Mesh.ARRAY_INDEX] = Geometry2D.triangulate_polygon(vertices)
		_glow_disk = ArrayMesh.new()
		_glow_disk.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	_charge.draw_mesh(_glow_disk, null, Transform2D(0.0, Vector2.ONE * radius, 0.0, at), tint)

func _draw_bonus(origin: Vector2) -> void:
	# ×2 与横向血条保持同向，避开筹备中的炮口。上边界附近放到舰体下方。
	var at := origin.round() + Vector2(-12, -52 if origin.y > 56 else 38)
	var gold := Color("#ffe49a")
	_charge.draw_rect(Rect2(at - Vector2(3, 2), Vector2(30, 18)), Color("#101828d9"))
	_charge.draw_line(at + Vector2(0, 2), at + Vector2(10, 12), gold, 2)
	_charge.draw_line(at + Vector2(10, 2), at + Vector2(0, 12), gold, 2)
	_charge.draw_polyline([at + Vector2(14, 1), at + Vector2(23, 1), at + Vector2(23, 7),
		at + Vector2(15, 7), at + Vector2(15, 13), at + Vector2(24, 13)], gold, 3)

func _mark_warning_visible() -> void:
	if ship.attack_phase == ship.AttackPhase.PREPARE and drawn_warning_stamp == ship.attack_stamp:
		warning_visible_usec = Time.get_ticks_usec()

func _rect(x: float, y: float, w: int, h: int, color: Color) -> void:
	_hull_batch.rect(Rect2(Vector2(x, y), Vector2(w, h)), color)

func _hull(points: PackedVector2Array, color: Color) -> void:
	_hull_batch.plate(points, color, INK)

func _jet(at: Vector2, recovering: bool) -> void:
	var length := 3 if recovering else 6 + _jet_frame
	# 针尖的命中火花会出现在尾端半径 20 处。实色焰芯留在半径内，外侧只画薄光。
	var core := mini(length, 4) if ship.enemy_type == 0 else length
	_hull_batch.polygon([at + Vector2(-4, 0), at + Vector2(4, 0),
		at + Vector2(0, length * 1.7)], Color("#56caff55"))
	_rect(at.x - 3, at.y, 6, core, Color("#245777"))
	_rect(at.x - 1, at.y, 2, core - 1, COOL)

func _muzzle(at: Vector2, charging: bool, firing: bool) -> void:
	_rect(at.x - 3, at.y, 6, 7, INK)
	_rect(at.x - 1, at.y + 1, 2, 4, HOT if charging or firing else Color("#b2d4dd"))
	if charging:
		_hull_batch.polygon([at + Vector2(0, -8), at + Vector2(6, -2),
			at + Vector2(0, 5), at + Vector2(-6, -2)], Color("#ff92453d"))
		_rect(at.x - 3, at.y - 3, 6, 2, HOT)
		_rect(at.x - 1, at.y - 4, 2, 4, Color("#fff8d4"))
	if firing:
		_rect(at.x - 4, at.y - 8, 8, 4, HOT)
		_rect(at.x - 1, at.y - 13, 2, 8, Color("#fff2bd"))

func _draw_needle(charging: bool, firing: bool, recovering: bool) -> void:
	var wing := 12 if recovering else 9
	if not charging:
		_jet(Vector2(0, 15), recovering)
	_hull([Vector2(0, -22), Vector2(6, -10), Vector2(wing, 8), Vector2(wing, 13),
		Vector2(4, 10), Vector2(3, 17), Vector2(-3, 17), Vector2(-4, 10),
		Vector2(-wing, 13), Vector2(-wing, 8), Vector2(-6, -10)], Color("#873857"))
	for side in [-1, 1]:
		_hull_batch.polygon([Vector2(0, -19), Vector2(side * 5, -9), Vector2(side * (wing - 1), 9),
			Vector2(side * 3, 4)], Color("#ff926a") if side < 0 else Color("#d85056"))
		_hull_batch.stroke([Vector2(0, -18), Vector2(side * 5, -7), Vector2(side * (wing - 1), 9)],
			Color("#ffd3ab"), 1)
		_hull_batch.stroke([Vector2(side * 4, 3), Vector2(side * (wing - 2), 9)], INK, 1)
	_hull([Vector2(0, -12), Vector2(4, -3), Vector2(3, 7), Vector2(0, 10),
		Vector2(-3, 7), Vector2(-4, -3)], Color("#ffab81"))
	_rect(-1, -6, 2, 7, Color("#fff4c5"))
	_rect(-2, 4, 4, 2, Color("#992743"))
	_rect(-2, 11, 4, 2, INK)
	_rect(-2, 14, 4, 1, HOT)
	_muzzle(Vector2(0, -22), charging, firing)

func _draw_claw(charging: bool, firing: bool, recovering: bool) -> void:
	# 两根前伸的橙色叉臂，中央留空，对应实际弹道的缺口。
	var reach := 19 if charging else (9 if recovering else 14)
	for side: int in [-1, 1]:
		if not charging:
			_jet(Vector2(8 * side, 13), recovering)
		_hull([Vector2(4*side, -2), Vector2(12*side, -8), Vector2(15*side, -reach),
			Vector2(20*side, -reach), Vector2(18*side, 4), Vector2(9*side, 14),
			Vector2(4*side, 10)], Color("#b4563c"))
		_hull_batch.stroke([Vector2(6*side, 4), Vector2(14*side, -3),
			Vector2(17*side, 2-reach)], Color("#ffce77"), 3)
		_rect(14*side-2, 1, 4, 4, INK)
		_rect(14*side-1, 1, 2, 2, COOL)
		_muzzle(Vector2(16*side, -reach), charging, firing)
	_hull([Vector2(-4,-6), Vector2(4,-6), Vector2(8,5), Vector2(5,14),
		Vector2(-5,14), Vector2(-8,5)], Color("#633851"))
	_rect(-4, -3, 8, 11, INK)
	_rect(-3, -2, 6, 7, HOT if charging else COOL)
	_rect(-2, -2, 3, 3, Color("#fff5ce"))
	_rect(-3, 10, 6, 2, HOT)

func _draw_echo(preparing: bool, following: bool, firing: bool, recovering: bool) -> void:
	# 机头朝上时负角在左。首轮后左侧收拢，右侧展开，炮口预告仍取世界坐标。
	if not preparing and not following:
		_jet(Vector2(0, 14), recovering)
	_hull([Vector2(0,-19), Vector2(8,-5), Vector2(6,12), Vector2(0,17),
		Vector2(-6,12), Vector2(-8,-5)], Color("#61539f"))
	_rect(-3, -8, 6, 16, INK)
	_rect(-2, -6, 4, 7, COOL)
	_rect(-2, -6, 3, 3, Color("#defaff"))
	for side: int in [-1, 1]:
		var armed := preparing if side == -1 else following
		var fired := firing and (following == (side == -1))
		var width := 19 if armed else (12 if recovering else 15)
		_hull([Vector2(5*side,-5), Vector2(11*side,-16), Vector2(width*side,-10),
			Vector2((width+2)*side,0), Vector2(width*side,10), Vector2(11*side,16),
			Vector2(5*side,5)], Color("#8658a3"))
		_hull_batch.stroke([Vector2(11*side,-14), Vector2((width-2)*side,-8),
			Vector2((width-1)*side,6)], Color("#f3bcf7"), 2)
		for row in [-1, 0, 1]:
			var x := (width - 3 * absi(row)) * side
			_rect(x-3, row*10-3, 6, 6, INK)
			_rect(x-2, row*10-2, 4, 4, HOT if armed or fired else Color("#b9adff"))

func _draw_shear(charging: bool, firing: bool, recovering: bool, split: bool) -> void:
	var tip := 26 if charging else (17 if recovering else 21)
	for side in [-1, 1]:
		var skew := -5 if split and side * sin(ship.attack_angles[1] - ship.attack_heading) > 0.0 else 0
		if not charging:
			_jet(Vector2(side * 11, 11), recovering)
		_hull([Vector2(side * 5, -9), Vector2(side * tip, -6 + skew), Vector2(side * tip, 1 + skew),
			Vector2(side * 15, 9), Vector2(side * 6, 8)], Color("#589f8c"))
		_hull_batch.polygon([Vector2(side * 7, -8), Vector2(side * (tip - 1), -5 + skew),
			Vector2(side * 13, 1 + skew), Vector2(side * 8, 3)], Color("#99dcb3"))
		_hull_batch.stroke([Vector2(side * 14, 7), Vector2(side * (tip - 1), skew)], Color("#ffbe73"), 1)
		_rect(side * 13 - 2, 1 + skew, 4, 6, Color("#215264"))
		_rect(side * 13 - 1, 1 + skew, 2, 4, COOL)
		_rect(side * 15 - 3, -4 + skew, 6, 2, Color("#ebefbe"))
		_muzzle(Vector2(side * 11, -14 + skew), charging, firing)
	_hull([Vector2(-4, -16), Vector2(4, -16), Vector2(9, -4), Vector2(7, 12),
		Vector2(-7, 12), Vector2(-9, -4)], Color("#375b60"))
	_hull_batch.polygon([Vector2(-4, -14), Vector2(-7, -4), Vector2(-5, 10),
		Vector2(-2, 5), Vector2(-2, -13)], Color("#75a79b"))
	for side in [-1, 1]:
		_hull_batch.stroke([Vector2(2 * side, -14), Vector2(7 * side, -4), Vector2(5 * side, 5)],
			Color("#b6f2c6"), 1)
	_rect(-3, -10, 6, 12, INK)
	_rect(-2, -9, 4, 8, COOL)
	_rect(-2, -9, 3, 3, Color("#e5ffe1"))
	for y in [4, 7]:
		_rect(-3, y, 6, 1, INK)


func _draw_hub() -> void:
	_ring_hub.draw_circle(Vector2.ZERO, 10, INK)
	_ring_hub.draw_circle(Vector2.ZERO, 7, Color("#8b75ba"))
	_ring_hub.draw_circle(Vector2.ZERO, 5, INK)


func _draw_ring(charging: bool) -> void:
	var radius := 17.0 if charging else 11.0
	var spin := 0.0 if charging else _flight_time * 1.8
	draw_rect(Rect2(-3, -3, 6, 6), HOT if charging else COOL)
	draw_rect(Rect2(-2, -2, 2, 2), Color("#ffe8dc"))
	_hull_batch.draw_ring(get_canvas_item(), global_rotation, spin, radius)


func _draw_ring_arm(charging: bool, firing: bool, recovering: bool) -> void:
	if not charging:
		_jet(Vector2(0, 8), recovering)
	_hull([Vector2(-6, -5), Vector2(6, -5), Vector2(8, 3), Vector2(4, 9),
		Vector2(-4, 9), Vector2(-8, 3)], Color("#a083bd"))
	_hull_batch.polygon([Vector2(-6, -4), Vector2(-2, -4), Vector2(-4, 6),
		Vector2(-7, 3)], Color("#f4ccee"))
	_hull_batch.stroke([Vector2(6, 1), Vector2(3, 7)], Color("#efd4ad"), 1)
	_rect(-3, -5, 6, 2, Color("#d8b3f1"))
	_rect(-4, -2, 9, 6, Color("#573661"))
	_rect(-3, -1, 7, 3, HOT if charging or firing else Color("#fbb5de"))
	_rect(-2, 5, 4, 2, INK)


static func show_intercept(battle: Node, at: Vector2, text := "截击 ×2") -> void:
	var tag := Label.new()
	tag.text = text
	tag.z_index = -1
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.add_theme_font_size_override("font_size", 17)
	tag.add_theme_color_override("font_color", Color("#ffe49a"))
	tag.add_theme_constant_override("outline_size", 4)
	var bounds := NetworkManager.battle_size(battle)
	tag.position = (at - Vector2(31, 40)).clamp(Vector2(6, 28), bounds - Vector2(70, 32))
	battle.add_child(tag)
	var tween := tag.create_tween()
	tween.tween_property(tag, "position:y", tag.position.y - 22.0, 0.66)
	tween.parallel().tween_property(tag, "modulate:a", 0.0, 0.35).set_delay(0.31)
	tween.tween_callback(tag.queue_free)
