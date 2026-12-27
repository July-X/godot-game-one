extends Node2D
## 双喷口的航迹只用已经飞过的位置。坐标校正、复活和急转时不跨屏连线。
const SAMPLES := 13
const NOZZLE_X := 7.25
const NOZZLE_Y := 26.0
const ICE := Color("#50ccff")
const IRIS := Color("#b599ff")
const PARTNER_ALPHA := 0.5

@onready var _pilot: CharacterBody2D = get_parent()
@onready var _hull: Sprite2D = _pilot.get_node("Sprite2D")
var _poses: Array[Transform2D] = []
var _boost := 0.0
var _ink := ICE
var _partner := false

func _ready() -> void:
	z_index = -3
	_ink = ICE if _pilot.peer_id == 1 else IRIS
	# 使用跨重连保持不变的槽位。只给航迹本身混色，机身与喷口仍由各自节点绘制。
	_partner = NetworkManager.is_online() and _pilot.peer_id != NetworkManager.local_player_id() \
		and "--full-partner-wake" not in OS.get_cmdline_user_args()
	set_shared_hull(false)

func set_shared_hull(shared: bool) -> void:
	self_modulate.a = PARTNER_ALPHA if _partner and not shared else 1.0

func ignite() -> void:
	# 先留下起飞点。下一物理帧才有真实的位移和朝向。
	_poses.clear()
	_poses.append(_pilot.global_transform)
	_boost = 0.30

func _physics_process(delta: float) -> void:
	if not _pilot.visible or _pilot.is_downed or not GameState.game_running:
		if not _poses.is_empty():
			_poses.clear()
			_boost = 0.0
			queue_redraw()
		return
	var pose := _pilot.global_transform
	if not _poses.is_empty():
		var shift := pose.origin.distance_to(_poses.back().origin)
		if shift > 48.0:
			_poses.clear()
			_boost = 0.0
		elif shift < 0.25 and _boost == 0.0 and _poses.size() == 1:
			_poses[0] = pose
			return
	_boost = maxf(0.0, _boost - delta)
	_poses.push_back(pose)
	if _poses.size() > SAMPLES:
		_poses.pop_front()
	if _poses.size() == SAMPLES and _poses.front().origin.distance_to(pose.origin) < 1.0:
		_poses.clear()
		_poses.append(pose)
	queue_redraw()

func _draw() -> void:
	if _poses.size() < 2:
		return
	var local := global_transform.affine_inverse()
	var power := smoothstep(0.0, 0.13, _boost)
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var glints := PackedColorArray()
	var haze := PackedColorArray()
	var previous := Vector2.ZERO
	for i in range(_poses.size() - 1, -1, -1):
		var pose := local * _poses[i]
		var age := _poses.size() - 1 - i
		# 飞船能原地掉头。截断旧航向，尾光不能扫过机头。
		if pose.y.dot(Vector2.DOWN) < 0.25 or (age > 0 and pose.origin.y < previous.y - 2.0):
			break
		if age > 0 and pose.origin.distance_squared_to(previous) < 0.25:
			continue
		previous = pose.origin
		var strength := 1.0 - float(age) / (SAMPLES - 1)
		var spread := NOZZLE_X + (1.0 - strength) * power * 4.0
		left.append(pose * Vector2(-spread, NOZZLE_Y))
		right.append(pose * Vector2(spread, NOZZLE_Y))
		var tint := _ink.lerp(Color.WHITE, strength * 0.82)
		glints.append(Color(tint, strength * (0.58 + power * 0.4)))
		haze.append(Color(_ink, strength * strength * (0.18 + power * 0.18)))
		if power > 0.0 and age in [3, 6, 9] and _hull.texture:
			draw_set_transform_matrix(pose.scaled_local(_hull.scale))
			draw_texture(_hull.texture, -_hull.texture.get_size() * 0.5, Color(_ink, power * strength * 0.43))
			draw_set_transform_matrix(Transform2D.IDENTITY)
	if left.size() < 2:
		return
	for trail in [left, right]:
		draw_polyline_colors(trail, haze, 6.0 + power * 5.0)
		draw_polyline_colors(trail, glints, 1.6 + power)
		if power > 0.0:
			# 从翼尖抛出的流线逐渐解体，避免把闪避画成一发直射弹。
			var side := signf(trail[0].x)
			for j in range(1, trail.size(), 2):
				var point: Vector2 = trail[j] + Vector2(side * (12.0 + j * 0.7), -21)
				draw_line(point, point + Vector2(-side * 0.8, 4 + j % 5),
					Color(_ink, power * (1.0 - j / float(SAMPLES)) * 0.76), 1.5)
