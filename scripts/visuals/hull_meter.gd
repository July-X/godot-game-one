extends ProgressBar
## 血条以飞机中心为轴，抵消机体转向。随父节点移动，不读取或修改战斗坐标。
@onready var _hull: Node2D = get_parent()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	pivot_offset = -position
	rotation = -_hull.rotation
	z_index = -1

func _process(_delta: float) -> void:
	if visible and not is_equal_approx(rotation, -_hull.rotation):
		rotation = -_hull.rotation
