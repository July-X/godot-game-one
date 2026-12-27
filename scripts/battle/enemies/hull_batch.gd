extends RefCounted
## 机身或单个旋臂的色块按原顺序合并提交。警告线由独立的世界坐标节点绘制。
var _plates: Array[Vector2i] = []
var _points := PackedVector2Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()


func draw(item: RID, angle: float) -> void:
	# 逐架复制坐标，避免转向和复用把上一帧的厚度偏移叠加到模板上。
	var vertices := _points.duplicate()
	var offset := Vector2(1.5, 3.0).rotated(-angle)
	for span in _plates:
		for i in range(span.x, span.y):
			vertices[i] += offset
	RenderingServer.canvas_item_add_triangle_array(item, _indices, vertices, _colors)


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
