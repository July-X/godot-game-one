extends Node2D
## 在战斗画布后投影哨站。纵向为航程，高度只参与透视，不参与碰撞。
const PROJECT := preload("res://scripts/visuals/station_depth.gdshader")
const SPACING := 2160.0
const SPEED := 228.0
const HULL := Color("#1b304b")
const INK := Color("#060f20")
const RIM := Color("#365576")
const WINDOW := Color("#559ac1")
const GOLD := Color("#ae7d53")

var _travel := 0.0
var _pan := 0.0
var _vertices := PackedVector2Array()
var _heights := PackedVector2Array()
var _colors := PackedColorArray()

func _ready() -> void:
	# 侧翼要从星空中分离，机库灯仍需暗于炮口与贴边飞过的敌弹。
	modulate = Color(0.73, 0.76, 0.81)
	# 同一份几何供两侧和接缝前后共用。飞行时只更新投影参数。
	_station()
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = _vertices
	data[Mesh.ARRAY_TEX_UV] = _heights
	data[Mesh.ARRAY_COLOR] = _colors
	var hull := ArrayMesh.new()
	hull.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	_vertices.clear()
	_heights.clear()
	_colors.clear()
	for i in 4:
		var station := MeshInstance2D.new()
		station.mesh = hull
		var mat := ShaderMaterial.new()
		mat.shader = PROJECT
		mat.set_shader_parameter(&"side", -1.0 if i < 2 else 1.0)
		station.material = mat
		add_child(station)
	advance(0, 0, false)

func advance(delta: float, lateral: float, in_rift: bool) -> void:
	_pan = lerpf(_pan, clampf(lateral, -1.0, 1.0), 1.0 - exp(-delta * 3.4))
	_travel = fposmod(_travel + SPEED * delta, SPACING)
	# 红焰与母舰入场需要更暗的两翼。离场后从当前航程继续。
	modulate.a = move_toward(modulate.a, 0.22 if in_rift else 1.0, delta)
	position = get_viewport_rect().size * 0.5
	for i in 4:
		var distance := fposmod(_travel + 140.0 + (i / 2) * SPACING * 0.5, SPACING)
		if i % 2 == 0:
			distance -= SPACING
		var station := get_child(i) as MeshInstance2D
		station.material.set_shader_parameter(&"flight", Vector3(position.x, distance, _pan))

func _triangle(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	for v: Vector3 in [a, b, c]:
		_vertices.append(Vector2(v.x, v.y))
		_heights.append(Vector2(v.z, 0))
		_colors.append(color)

func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_triangle(a, b, c, color)
	_triangle(a, c, d, color)

func _panel(x: float, y: float, z: float, w: float, h: float, color: Color) -> void:
	_quad(Vector3(x,y,z), Vector3(x+w,y,z), Vector3(x+w,y+h,z), Vector3(x,y+h,z), color)

func _line(a: Vector3, b: Vector3, ink: Color, width := 2.0) -> void:
	var edge := Vector3.RIGHT if a.z != b.z else Vector3(a.y-b.y, b.x-a.x, 0).normalized()
	var half := edge * width * 0.5
	_quad(a-half, b-half, b+half, a+half, ink)

func _station() -> void:
	# 两条支撑梁从画外伸入，散热板和机库位于不同高度。
	for y in [-54, 42]:
		_panel(-520, y, 0, 498, 22, INK)
		_panel(-520, y, 8, 498, 12, HULL)
		_panel(-520, y, 8, 498, 3, RIM)
		for i in 9:
			var x := -510 + i * 50
			_line(Vector3(x,y,8), Vector3(x+24,y+14,8), RIM)
			_line(Vector3(x+24,y+14,8), Vector3(x+48,y,8), RIM)
	for sign_y: int in [-1, 1]:
		_panel(-18, mini(0, sign_y * 376), 10, 38, 376, INK)
		_panel(-14, mini(0, sign_y * 376), 17, 24, 376, HULL)
		_panel(7, mini(0, sign_y * 376), 17, 5, 376, RIM)
		for i in 3:
			var y := sign_y * (157 + 79 * i) - 32
			_panel(-58, y, 24, 128, 70, INK)
			_panel(-54, y, 28, 119, 62, Color("#1e3454"))
			for rib in 6:
				_panel(-51 + 19 * rib, y, 28, 4, 62, Color("#101e37"))
			for rib in [0, 30, 58]:
				_panel(-54, y+rib, 28, 119, 3, RIM)
			_panel(64, y, 28, 4, 62, HULL)
			_panel(64, y, 28, 4, 10, WINDOW)
		_panel(-20, sign_y * 368 - 8, 33, 40, 20, INK)
		_panel(-15, sign_y * 368 - 8, 34, 30, 6, GOLD)
	_drum(103, 0, 42, HULL)
	_drum(77, 42, 56, INK)
	_drum(60, 56, 89, RIM)
	_drum(49, 89, 94, INK)
	_drum(33, 94, 112, HULL)
	_drum(17, 112, 119, WINDOW)
	_drum(11, 119, 122, INK)
	for x in [-24, 5, 21]:
		var top := 162 if x == 5 else 141
		_line(Vector3(x,0,112), Vector3(x,0,top), INK, 5)
		_line(Vector3(x+2,0,112), Vector3(x+2,0,top), RIM)
		_line(Vector3(x,0,top-6), Vector3(x,0,top), GOLD, 3)

func _drum(radius: float, base: float, roof: float, deck: Color) -> void:
	var top := PackedVector3Array()
	var center := Vector3(0, 0, roof)
	for i in 12:
		var p := Vector2.from_angle((i + 0.5) * TAU / 12) * radius
		var q := p.rotated(TAU / 12)
		var a := Vector3(p.x, p.y, roof)
		var b := Vector3(q.x, q.y, roof)
		var c := Vector3(q.x, q.y, base)
		var d := Vector3(p.x, p.y, base)
		top.append(a)
		_quad(a, b, c, d, INK.lerp(HULL, 0.42 + p.x / radius * 0.35))
		_line(a, d, INK, 2)
		if roof - base > 20:
			var l := a.lerp(d, .46)
			var r := b.lerp(c, .46)
			_quad(a, b, b.lerp(c,.18), a.lerp(d,.18), HULL)
			for j in 5:
				var left := l.lerp(r, .09 + j * .17)
				var right := l.lerp(r, .20 + j * .17)
				_quad(left, right, right-Vector3.BACK*4, left-Vector3.BACK*4, GOLD if i%3 == 0 else WINDOW)
	for i in top.size():
		var a := top[i]
		var b := top[(i+1) % top.size()]
		_triangle(a, b, center, deck.lightened(0.025 * (i % 3)))
		if radius > 40:
			_line(a, b, RIM if i < 6 else HULL, 3)
			_line(a, a.lerp(center, .32), INK)
			_line(a.lerp(center,.13), b.lerp(center,.13), INK, 3)
