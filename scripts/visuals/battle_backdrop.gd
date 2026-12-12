extends CanvasLayer
## 本机装饰画布。两层星点尝试的是视差，战场和全局随机源由游戏自己控制。

const CRUISE := preload("res://assets/background/cruise.png")
const RIFT := preload("res://assets/background/rift.png")
const TILE := 512
const FAR_SPEED := Vector2(1.8, 12.0)
const NEAR_SPEED := Vector2(4.2, 28.0)
const FADE_SECONDS := 0.92

@onready var _panorama: TextureRect = $Panorama
var _previous := TextureRect.new()
var _far_stars: Sprite2D
var _near_stars: Sprite2D

func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21112026
	_far_stars = _make_star_layer(rng, 27, 1, Color("#5a7495b3"))
	_near_stars = _make_star_layer(rng, 9, 2, Color("#83a5c8b3"))
	_panorama.texture = CRUISE
	_panorama.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_previous.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_previous.stretch_mode = _panorama.stretch_mode
	_previous.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_previous.hide()
	_panorama.add_child(_previous)
	_previous.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_resize_stars()
	get_viewport().size_changed.connect(_resize_stars)

func set_boss_mode(active: bool) -> void:
	var next := RIFT if active else CRUISE
	if next == _panorama.texture:
		return
	# 快照可能在渐变中途反向切场。交换上下层，沿用屏幕上的比例，避免跳亮。
	_previous.modulate.a = 1.0 - _previous.modulate.a if _previous.visible else 1.0
	_previous.texture = _panorama.texture
	_previous.show()
	_panorama.texture = next

func scroll(delta: float) -> void:
	if _previous.visible:
		_previous.modulate.a = maxf(0.0, _previous.modulate.a - delta / FADE_SECONDS)
		if _previous.modulate.a <= 0.0:
			_previous.hide()
	_far_stars.position = (_far_stars.position + FAR_SPEED * delta).posmod(TILE)
	_near_stars.position = (_near_stars.position + NEAR_SPEED * delta).posmod(TILE)

func _resize_stars() -> void:
	var size := get_viewport().get_visible_rect().size + Vector2.ONE * TILE
	_far_stars.region_rect = Rect2(Vector2.ZERO, size)
	_near_stars.region_rect = Rect2(Vector2.ZERO, size)

func _make_star_layer(rng: RandomNumberGenerator, count: int, width: int, tint: Color) -> Sprite2D:
	var image := Image.create(TILE, TILE, false, Image.FORMAT_RGBA8)
	for i in count:
		var pos := Vector2i(rng.randi_range(1, TILE - width - 1), rng.randi_range(1, TILE - width - 1))
		var ink := tint
		ink.a *= rng.randf_range(0.4, 1.0)
		image.fill_rect(Rect2i(pos, Vector2i(width, width)), ink)
	var star_field := Sprite2D.new()
	star_field.texture = ImageTexture.create_from_image(image)
	star_field.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	star_field.centered = false
	star_field.region_enabled = true
	star_field.offset = -Vector2.ONE * TILE
	add_child(star_field)
	return star_field
