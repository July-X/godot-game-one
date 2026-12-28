extends Button
## Native buttons keep touch cancellation, focus navigation and single-release activation.
const Art := preload("res://scripts/visuals/outpost_art.gd")
const Station := preload("res://scripts/persistence/outpost.gd")
enum Kind { BACK, BAY, CREW, MODE, UPGRADE, WORK }
var kind: Kind
var index: int
var station: Station
var atlas: Texture2D
var active := false
var accent := Art.AQUA
var label := "":
	set(value):
		label = value
		accessibility_name = value

func _init(action: Kind, slot: int, state: Station) -> void:
	kind = action
	index = slot
	station = state
	texture_filter = TEXTURE_FILTER_NEAREST
	flat = true
	focus_mode = FOCUS_ALL
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	var blank := StyleBoxEmpty.new()
	for style: String in ["normal", "disabled", "pressed", "focus", "hover", "hover_pressed"]:
		add_theme_stylebox_override(style, blank)

func _draw() -> void:
	var bounds := Rect2(Vector2.ZERO, size)
	var center := size * .5
	var fill := Color("#101f38", .97)
	var edge := Art.EDGE
	var ink := Art.WHITE
	if disabled:
		fill = Color("#101c32", .9)
		ink = Color("#93acc5")
	elif kind == Kind.WORK:
		fill = Art.GOLD
		edge = Color("#ffe7a2")
		ink = Art.DARK
	elif active or kind == Kind.UPGRADE:
		fill = Art.DARK.lerp(accent, .22)
		edge = accent
		ink = accent
	if not disabled:
		if is_pressed():
			fill = fill.darkened(.24)
		elif is_hovered():
			fill = fill.lightened(.09)
		if has_focus() and not is_hovered():
			edge = Color.WHITE
	Art.plate(self, bounds, fill, edge)
	match kind:
		Kind.BAY:
			draw_rect(Rect2(10, center.y-4, 8, 8), accent if station.workers(index) else Art.EDGE)
			Art.caption(self, Station.BAYS[index], Vector2(26, center.y), 20, ink)
			Art.caption(self, "Lv.%d" % station.levels[index], Vector2(size.x-50, center.y), 17, accent)
		Kind.CREW:
			_draw_crew(ink)
		Kind.BACK:
			draw_polyline([Vector2(30, center.y-9), Vector2(20, center.y), Vector2(30, center.y+9)], ink, 3)
			Art.caption(self, "返回", Vector2(44, center.y), 22, ink)
		Kind.WORK:
			Art.caption(self, label, Vector2(0, center.y), 24, ink, size.x, HORIZONTAL_ALIGNMENT_CENTER)
		_:
			Art.caption(self, label, Vector2(0, center.y), 20, ink, size.x, HORIZONTAL_ALIGNMENT_CENTER)

func _draw_crew(ink: Color) -> void:
	var center := size * .5
	if index >= station.posts.size():
		draw_texture_rect_region(atlas, Rect2(center.x-21, 10, 42, 48),
			Rect2(40 + index*28, 668, 28, 32), Color("#536889"))
		Art.caption(self, "待救援", Vector2(0, 78), 17, ink, size.x, HORIZONTAL_ALIGNMENT_CENTER)
		return
	var job: int = Station.SPECIALTY[index]
	var bay := station.posts[index]
	var on_duty := bay != Station.IDLE
	draw_texture_rect_region(atlas, Rect2(7, 7, 42, 48), Rect2(40 + index*28, 668, 28, 32))
	Art.caption(self, Station.NAMES[index], Vector2(53, 20), 19, Art.WHITE)
	Art.caption(self, Station.JOBS[job], Vector2(53, 43), 16, Art.COLORS[job])
	draw_line(Vector2(10, 62), Vector2(size.x - 10, 62), Art.EDGE)
	var tag: String = Station.BAYS[bay] if on_duty else "待命"
	var tint: Color = Art.COLORS[bay] if on_duty else Art.FAINT
	Art.caption(self, tag, Vector2(0, 80), 17, tint, size.x, HORIZONTAL_ALIGNMENT_CENTER)
	if bay == job:
		draw_rect(Rect2(size.x-23, 77, 7, 7), Art.GOLD)
