extends RefCounted
## 机身或三根旋臂的色块按原顺序合并提交。警告线由独立的世界坐标节点绘制。
const ARM_COUNT := 3

var _plates: Array[Vector2i] = []
var _points := PackedVector2Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()
var _arm_indices := PackedInt32Array()
var _arm_colors := PackedColorArray()


func draw(item: RID, angle: float) -> void:
	RenderingServer.canvas_item_add_triangle_array(item, _indices, _raised(angle), _colors)


func draw_ring(item: RID, rotation: float, spin: float, radius: float) -> void:
	# 三根旋臂共用同一份轮廓。每个模板只展开一次索引和颜色，角度和支点逐帧计算。
	if _arm_indices.is_empty():
		for index in ARM_COUNT:
			var base := index * _points.size()
			for point in _indices:
				_arm_indices.append(base + point)
			_arm_colors.append_array(_colors)
	var vertices := PackedVector2Array()
	for index in ARM_COUNT:
		var angle := TAU * index / ARM_COUNT + spin
		var at := (Vector2.DOWN.rotated(angle) * radius).round()
		vertices.append_array(Transform2D(angle, at) * _raised(rotation + angle))
	RenderingServer.canvas_item_add_triangle_array(item, _arm_indices, vertices, _arm_colors)


func _raised(angle: float) -> PackedVector2Array:
	# 逐架复制坐标，避免转向和复用把上一帧的厚度偏移叠加到模板上。
	var vertices := _points.duplicate()
	var offset := Vector2(1.5, 3.0).rotated(-angle)
	for span in _plates:
		for i in range(span.x, span.y):
			vertices[i] += offset
	return vertices


func plate(points: PackedVector2Array, color: Color, edge: Color) -> void:
	_plates.append(Vector2i(_points.size(), _points.size() + points.size()))
	polygon(points, color.darkened(0.55))
	polygon(points, color)
	points.append(points[0])
	stroke(points, edge, 2.0)


func polygon(points: PackedVector2Array, color: Color) -> void:
	var base := _points.size()
	for index in Geometry2D.triangulate_polygon(points):
		_indices.append(base + index)
	_points.append_array(points)
	for i in points.size():
		_colors.append(color)


func rect(area: Rect2, color: Color) -> void:
	var p := area.position
	var end := area.end
	var base := _points.size()
	_points.append_array(PackedVector2Array([p, Vector2(end.x, p.y), Vector2(p.x, end.y), end]))
	_colors.append_array(PackedColorArray([color, color, color, color]))
	_join(base)


func stroke(points: PackedVector2Array, color: Color, width: float) -> void:
	# 相邻边的法向在接点平分夹角，斜边和机翼折角的轮廓保持等宽。
	var normal := points[0].direction_to(points[1]).orthogonal()
	var closed := points[0] == points[-1]
	if closed:
		normal = points[-2].direction_to(points[0]).orthogonal()
	for i in points.size():
		var next := normal
		if i + 1 < points.size():
			next = points[i].direction_to(points[i + 1]).orthogonal()
		elif closed:
			next = points[0].direction_to(points[1]).orthogonal()
		var offset := (normal + next) * (width * 0.5 / maxf(0.001, 1.0 + normal.dot(next)))
		if i > 0:
			_join(_points.size() - 2)
		_points.append((points[i] + offset))
		_points.append((points[i] - offset))
		_colors.append(color)
		_colors.append(color)
		normal = next


func _join(base: int) -> void:
	_indices.append_array(PackedInt32Array([base, base + 1, base + 2, base + 2, base + 1, base + 3]))
