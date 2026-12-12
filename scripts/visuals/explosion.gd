extends Node2D

const FRAME_INTERVAL: float = 0.06
const ORDINARY_PATH := "res://assets/sprites/explosion/ordinary_death.png"
const RUPTURE_PATH := "res://assets/sprites/explosion/rupture.png"
const RUPTURE_COLUMNS := 6
const RUPTURE_ROWS := 4
const LEGACY_FRAMES := 8
static var _ordinary_strip: Texture2D = load(ORDINARY_PATH) if ResourceLoader.exists(ORDINARY_PATH) else null
static var _rupture: Texture2D = load(RUPTURE_PATH) if ResourceLoader.exists(RUPTURE_PATH) else null
static var _cached_frames: Array[ImageTexture] = []

@onready var _sprite: Sprite2D = $Sprite2D

var _frame_timer: float = 0.0
var _frame_index: int = 0
var _combat_duration := 0.0
var _debris_radius := 0.0
var _ordinary := false
var _progress := 0.0

func setup_ordinary_death() -> void:
	_ordinary = true
	setup_combat(0.15, 0.82, 37.0)
	if _ordinary_strip:
		var sprite: Sprite2D = $Sprite2D
		sprite.texture = _ordinary_strip
		sprite.hframes = 9

func setup_combat(duration: float, size: float, debris_radius := 0.0) -> void:
	_combat_duration = duration
	_debris_radius = debris_radius
	scale = Vector2.ONE * size
	z_index = -1

func _ready() -> void:
	# 击毁后碎片留在原地，静止爆点没有可供插值的上一帧。
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	z_index = -1
	if _ordinary and _ordinary_strip:
		return
	if not _ordinary and _rupture:
		_sprite.texture = _rupture
		_sprite.hframes = RUPTURE_COLUMNS
		_sprite.vframes = RUPTURE_ROWS
		_sprite.scale = Vector2.ONE * 0.68
		return
	if _cached_frames.is_empty():
		_cached_frames = SpriteFactory.create_explosion_frames()
	if not _cached_frames.is_empty():
		if _combat_duration > 0.0:
			_frame_index = mini(2, _cached_frames.size() - 1)
		_sprite.texture = _cached_frames[_frame_index]

func _process(delta: float) -> void:
	if _sprite.texture == null:
		queue_free()
		return
	_frame_timer += delta
	if _combat_duration > 0.0:
		_progress = _frame_timer / _combat_duration
	else:
		# 旧版母舰、玩家与小行星按八个原画节拍退场。只在节拍间补画中间帧。
		if _frame_timer > FRAME_INTERVAL:
			_frame_timer = 0.0
			_frame_index += 1
		_progress = (_frame_index + minf(_frame_timer / FRAME_INTERVAL, 0.999)) / LEGACY_FRAMES
	if _progress >= 1.0:
		queue_free()
		return
	if _sprite.hframes > 1:
		_sprite.frame = int(_progress * _sprite.hframes * _sprite.vframes)
	else:
		var start := _frame_index if _combat_duration > 0.0 else 0
		var frame := start + int(_progress * (_cached_frames.size() - start))
		_sprite.texture = _cached_frames[mini(frame, _cached_frames.size() - 1)]
	_sprite.modulate.a = 1.0 - _progress * _progress
	if _debris_radius > 0.0:
		queue_redraw()

func _draw() -> void:
	if _debris_radius <= 0.0:
		return
	# 稀疏的装甲片沿径向减速滑开，受光面随翻转变窄，空出中心的补给。
	var t := _progress
	var reach := 1.0 - (1.0 - t) * (1.0 - t)
	var fade := 1.0 - t * t
	var phase := fposmod(position.x * 0.07 + position.y * 0.11, TAU)
	for i in (8 if _ordinary else 16):
		var angle := phase + 2.4 * i
		var dir := Vector2.from_angle(angle)
		var radial := _debris_radius * (0.31 + reach * (0.48 + (i % 3) * 0.10))
		var tip := (dir * radial + dir.orthogonal() * (i % 5 - 2) * 3.0 * t).round()
		var trail := dir * lerpf(3.0 + (i % 4) * 2.0, 1.0, t)
		draw_line((tip - trail).round(), tip, Color("#ff8642", 0.7 * fade), 1.0)
		if i % 3 == 0:
			var edge := Vector2.from_angle(angle + (i % 2 * 2 - 1) * t * 5.0)
			var length := edge * (1.8 if _ordinary else 3.5)
			draw_line(tip - length, tip + length, Color("#843c49", fade), 3)
			draw_line(tip - length, tip + length, Color("#ffda8c", fade), 1)
		else:
			draw_rect(Rect2(tip, Vector2(2, 2)), Color("#fff4b0", fade))
	if t < 0.6:
		var radius := _debris_radius * (0.23 + reach * 0.83)
		for i in 5:
			var angle := phase + TAU * i / 5
			draw_arc(Vector2.ZERO, radius, angle, angle + 0.72 - t, 7,
				Color("#ffbd6d", 0.6 - t), 1.0)
