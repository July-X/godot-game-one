extends RefCounted
## Local station. No timers, global random draws, combat attributes or network state.
signal changed

enum Bay { MINE, FORGE, DOCK }
const ALL := -1
const IDLE := -1
const BAYS := ["采矿台", "精炼炉", "装配坞"]
const JOBS := ["矿工", "精炼师", "船匠"]
const NAMES := ["阿澈", "云舟", "琥珀", "凛", "石青", "小满"]
const SPECIALTY := [Bay.FORGE, Bay.MINE, Bay.DOCK, Bay.MINE, Bay.DOCK, Bay.FORGE]
const PAINT_AT := 4
const RING_AT := 12
const MAX_LEVEL := 3
const LIMIT := 999999
const SECTION := "outpost"
const SCHEMA := 1

var cores := 0
var ore := 6
var plates := 0
var cells := 3
var ships := 0
var levels: Array[int] = [1, 1, 1]
# Position in this array is a permanent roster index, value is the current berth.
var posts: Array[int] = [Bay.FORGE]

func workers(bay: int) -> int:
	return posts.count(bay)

func berths(bay: int) -> int:
	return mini(2, levels[bay])

func rank() -> int:
	return levels[0] + levels[1] + levels[2] - 2

## Manufacturing is unavailable during flight. Comparing the local stock at launch and
## landing also handles full cargo, a full roster, or several grants in one reconnect.
func cargo() -> Vector4i:
	return Vector4i(cores, ore, cells, posts.size())

func manifest_since(before: Vector4i, name_recruit := true) -> String:
	var gain := cargo() - before
	var labels := ["舰芯", "星矿", "电池", "机组"]
	var report := PackedStringArray()
	for i in labels.size():
		if gain[i] <= 0:
			continue
		if i == 3 and name_recruit and gain.w == 1:
			report.append(NAMES[posts.size()-1] + "入驻")
		else:
			report.append("%s +%d" % [labels[i], gain[i]])
	return "    ".join(report) if not report.is_empty() else "哨所库存已满"

func _rescue(count: int) -> void:
	# A full crew salvages the remaining pods. A new specialist never displaces a pilot's assignment.
	var hired := mini(NAMES.size() - posts.size(), count)
	for i in hired:
		var home: int = SPECIALTY[posts.size()]
		posts.append(home if workers(home) < berths(home) else IDLE)
	ore = mini(LIMIT, ore + 3 * (count - hired))

func receive(clears: int, jobs: int, pods: int) -> void:
	if clears < 0 or jobs < 0 or pods < 0 or pods > jobs or clears + jobs == 0:
		return
	cores = mini(LIMIT, cores + clears)
	ore = mini(LIMIT, ore + 6 * clears)
	cells = mini(LIMIT, cells + jobs + 4 * clears)
	_rescue(clears + pods)
	changed.emit()

func assign(person: int, bay: int) -> bool:
	if person < 0 or person >= posts.size() or bay < 0 or bay >= BAYS.size():
		return false
	var previous := posts[person]
	if previous == bay:
		posts[person] = IDLE
	else:
		if workers(bay) == berths(bay):
			# Prefer swapping a non-specialist when both berths are occupied.
			var replace := posts.find(bay)
			for i in posts.size():
				if posts[i] == bay and SPECIALTY[i] != bay:
					replace = i
					break
			posts[replace] = previous
		posts[person] = bay
	changed.emit()
	return true

func can_upgrade(bay: int) -> bool:
	if bay < 0 or bay >= BAYS.size():
		return false
	var level := levels[bay]
	return level < MAX_LEVEL and cores >= level and plates >= level * 2

func upgrade(bay: int) -> bool:
	if not can_upgrade(bay):
		return false
	cores -= levels[bay]
	plates -= levels[bay] * 2
	levels[bay] += 1
	changed.emit()
	return true

## Net changes (ore, plates, freighters). Preview and execution share the entire recipe.
## Process upstream bays first so a single shift can supply its own downstream inputs.
func preview(only := ALL) -> Vector3i:
	var start := Vector3i(ore, plates, ships)
	var stock := start
	for bay in BAYS.size():
		if only != ALL and bay != only:
			continue
		var batches := workers(bay)
		if batches == 0:
			continue
		var experts := 0
		for i in posts.size():
			if posts[i] == bay and SPECIALTY[i] == bay:
				experts += 1
		if levels[bay] == MAX_LEVEL:
			batches += 1
		for batch in batches:
			var expert := batch < experts
			match bay:
				Bay.MINE:
					stock.x = mini(LIMIT, stock.x + (5 if expert else 3))
				Bay.FORGE:
					var cost := 2 if expert else 3
					if stock.x >= cost and stock.y < LIMIT:
						stock += Vector3i(-cost, 1, 0)
				Bay.DOCK:
					var cost := 1 if expert else 2
					if stock.y >= cost and stock.z < LIMIT:
						stock += Vector3i(0, -cost, 1)
	return stock - start

func produce(only := ALL) -> Vector3i:
	if cells <= 0:
		return Vector3i.ZERO
	var delta := preview(only)
	if delta != Vector3i.ZERO:
		ore += delta.x
		plates += delta.y
		ships += delta.z
		cells -= 1
		changed.emit()
	return delta

func write_to(file: ConfigFile) -> void:
	file.set_value(SECTION, "schema", SCHEMA)
	for key: String in ["cores", "ore", "plates", "cells", "ships", "levels", "posts"]:
		file.set_value(SECTION, key, get(key))

## Called on a fresh station. Reject the whole section on corruption or unknown versions.
func read_from(file: ConfigFile) -> bool:
	if file.get_value(SECTION, "schema", -1) != SCHEMA:
		return false
	var stock := {}
	for key: String in ["cores", "ore", "plates", "cells", "ships"]:
		var n: Variant = file.get_value(SECTION, key, -1)
		if not n is int or n < 0 or n > LIMIT:
			return false
		stock[key] = n
	var tiers: Variant = file.get_value(SECTION, "levels", [])
	var roster: Variant = file.get_value(SECTION, "posts", [])
	if not tiers is Array or tiers.size() != BAYS.size() or not roster is Array \
			or roster.is_empty() or roster.size() > NAMES.size():
		return false
	for bay in BAYS.size():
		var level: Variant = tiers[bay]
		if not level is int or level < 1 or level > MAX_LEVEL or roster.count(bay) > mini(2, level):
			return false
	for value: Variant in roster:
		if not value is int or value < IDLE or value >= BAYS.size():
			return false
	for key: String in stock:
		set(key, stock[key])
	levels.assign(tiers)
	posts.assign(roster)
	return true
