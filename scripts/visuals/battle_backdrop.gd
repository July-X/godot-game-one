extends CanvasLayer
## 星云和天体在同一画布取样。星尘独立移动，战斗暂停时所有层一起停下。

## 三张长卷由主场景并行读取，切换母舰时无需再读盘。
@export_storage var cruise_texture: Texture2D
@export_storage var rift_texture: Texture2D
@export_storage var drift_texture: Texture2D
const ORBIT := preload("res://scripts/visuals/orbit_scroll.gdshader")
const Station := preload("res://scripts/visuals/orbital_station.gd")
# 长卷按原画像素计速，星尘按画布像素计速。使用不同周期，避免整屏同时重复。
const CLOUD_SPEED := 12.0
const CRUISE_SPEED := 39.0
const RIFT_SPEED := 23.0
const RIFT_START := 192.0
const FAR_SPEED := 117.0
const NEAR_SPEED := 316.0
const FADE_SECONDS := 0.92

@onready var _panorama: TextureRect = $Panorama
var _previous := TextureRect.new()
var _far_stars: Sprite2D
var _near_stars: Sprite2D
var _cloud_y := 0.0
var _cruise_y := 0.0
var _rift_y := 0.0
var _station := Station.new()

func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21112026
	_far_stars = _make_star_layer(rng, 768, 104, false)
	_near_stars = _make_star_layer(rng, 896, 34, true)
	_panorama.texture = cruise_texture
	for layer: TextureRect in [_panorama, _previous]:
		layer.stretch_mode = TextureRect.STRETCH_SCALE
		layer.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		var mat := ShaderMaterial.new()
		mat.shader = ORBIT
		mat.set_shader_parameter(&"drift", drift_texture)
		layer.material = mat
	_previous.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_previous.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_previous.hide()
	_panorama.add_child(_previous)
	_previous.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panorama.add_child(_station)
	_bind_route(_panorama)
	_resize_stars()
	get_viewport().size_changed.connect(_resize_stars)

func set_boss_mode(active: bool) -> void:
	var next := rift_texture if active else cruise_texture
	if next == _panorama.texture:
		return
	# 快照可能在渐变中途反向切场。交换上下层，沿用屏幕上的比例，避免跳亮。
	_previous.modulate.a = 1.0 - _previous.modulate.a if _previous.visible else 1.0
	_previous.texture = _panorama.texture
	_previous.show()
	_panorama.texture = next
	_bind_route(_previous)
	_bind_route(_panorama)

func _bind_route(layer: TextureRect) -> void:
	layer.material.set_shader_parameter(&"rift", layer.texture == rift_texture)
	_update_offset(layer)

func _update_offset(layer: TextureRect) -> void:
	var y := _rift_y - RIFT_START if layer.texture == rift_texture else _cruise_y
	layer.material.set_shader_parameter(&"scroll_px", Vector2(_cloud_y, y))

func scroll(delta: float, lateral := 0.0) -> void:
	_station.advance(delta, lateral, _panorama.texture == rift_texture)
	_cloud_y = fposmod(_cloud_y + CLOUD_SPEED * delta, drift_texture.get_height())
	# 渐变时两条航线都在飞。退场后保存原位置，再次出现时接着走。
	var fade_delta := minf(delta, _previous.modulate.a * FADE_SECONDS) if _previous.visible else 0.0
	var cruise_dt := delta if _panorama.texture == cruise_texture else fade_delta
	var rift_dt := delta if _panorama.texture == rift_texture else fade_delta
	_cruise_y = fposmod(_cruise_y + CRUISE_SPEED * cruise_dt, cruise_texture.get_height())
	_rift_y = fposmod(_rift_y + RIFT_SPEED * rift_dt, rift_texture.get_height())
	_update_offset(_panorama)
	if _previous.visible:
		_update_offset(_previous)
		_previous.modulate.a = maxf(0.0, _previous.modulate.a - delta / FADE_SECONDS)
		if _previous.modulate.a <= 0.0:
			_previous.hide()
	_far_stars.position.y = fposmod(_far_stars.position.y + FAR_SPEED * delta, _far_stars.texture.get_height())
	_near_stars.position.y = fposmod(_near_stars.position.y + NEAR_SPEED * delta, _near_stars.texture.get_height())

func _resize_stars() -> void:
	for field: Sprite2D in [_far_stars, _near_stars]:
		var size := get_viewport().get_visible_rect().size - field.offset
		field.region_rect = Rect2(Vector2.ZERO, size)

func _make_star_layer(rng: RandomNumberGenerator, tile: int, count: int, near: bool) -> Sprite2D:
	var image := Image.create(tile, tile, false, Image.FORMAT_RGBA8)
	var tint := Color("#92badc") if near else Color("#7298bd")
	for i in count:
		var length := rng.randi_range(4, 11) if near else rng.randi_range(1, 3)
		var x := rng.randi_range(1, tile - 2)
		var y := rng.randi_range(length, tile - 1)
		var alpha := rng.randf_range(0.34, 0.68) if near else rng.randf_range(0.21, 0.57)
		for j in length:
			var ink := Color(tint, alpha * (1.0 - float(j) / length))
			image.set_pixel(x, y - j, ink)
			if near and length >= 8:
				image.set_pixel(x + 1, y - j, Color(ink, ink.a * 0.42))
	var star_field := Sprite2D.new()
	star_field.texture = ImageTexture.create_from_image(image)
	star_field.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	star_field.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	star_field.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	star_field.centered = false
	star_field.region_enabled = true
	star_field.offset = Vector2(0, -tile)
	add_child(star_field)
	return star_field
