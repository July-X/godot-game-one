extends Node
## All persistence checks use throwaway profiles, including malformed and legacy cases.
const Station := preload("res://scripts/persistence/outpost.gd")
const Profile := preload("res://scripts/persistence/flight_paint.gd")
const MINE := Station.Bay.MINE
const FORGE := Station.Bay.FORGE
const DOCK := Station.Bay.DOCK
var _passed := 0
var _failed := 0

func _ready() -> void:
	_check("no_access_to_pilot", FlightPaint._file.is_empty())
	_first_ship()
	_shifts()
	_legacy()
	_invalid()
	print("[OUTPOST_PROFILE] SUMMARY pass=%d failed=%d" % [_passed, _failed])
	get_tree().quit(int(_failed != 0))

func _first_ship() -> void:
	var station := Station.new()
	_check("starter", station.rank() == 1 and station.cores == 0 and station.posts == [FORGE])
	_check("unmanned_bay_costs_nothing", station.produce(MINE) == Vector3i.ZERO and station.cells == 3)
	_check("specialist_preview_has_no_side_effect", station.preview(FORGE) == Vector3i(-2,1,0)
		and station.ore == 6 and station.plates == 0 and station.cells == 3)
	for i in 2:
		station.produce(FORGE)
	_check("no_free_upgrade", not station.upgrade(FORGE) and station.plates == 2)
	_check("transfer", station.assign(0, DOCK) and station.workers(FORGE) == 0)
	_check("first_ship", station.produce(DOCK) == Vector3i(0,-2,1) and station.ore == 2
		and station.cells == 0 and station.plates == 0 and station.ships == 1)
	station.assign(0, MINE)
	_check("no_power_no_production", station.produce() == Vector3i.ZERO and station.ore == 2)
	station.receive(0, 1, 0)
	_check("job_restores_shift", station.cells == 1 and station.produce() == Vector3i(3,0,0))
	station.receive(0, 1, 1)
	_check("new_recruit_preserves_assignment", station.posts == [MINE, Station.IDLE])
	station.assign(1, MINE)
	_check("full_swap", station.posts == [Station.IDLE, MINE] and station.preview() == Vector3i(5,0,0))
	station.assign(1, MINE)
	_check("unassign", station.posts.count(Station.IDLE) == 2 and station.produce() == Vector3i.ZERO
		and station.cells == 1)
	_check("invalid_input", not station.assign(-1, MINE) and not station.assign(4, MINE)
		and not station.assign(1, 3) and not station.upgrade(-1) and station.produce(10) == Vector3i.ZERO)

func _shifts() -> void:
	var station := Station.new()
	station.receive(2, 0, 0)
	_check("auto_staff_first_three", station.posts == [FORGE, MINE, DOCK] and station.cores == 2)
	_check("same_shift_supply", station.preview() == Vector3i(3,0,1) and station.produce() == Vector3i(3,0,1)
		and station.ships == 1 and station.plates == 0 and station.cells == 10)
	for i in 2:
		station.produce(FORGE)
	_check("first_extension", station.upgrade(FORGE) and station.posts.size() == 3 and station.rank() == 2
		and station.berths(FORGE) == 2 and station.plates == 0 and station.cores == 1)
	_check("no_double_spend", not station.upgrade(FORGE) and station.levels[FORGE] == 2)
	station.receive(0, 3, 3)
	_check("six_crew", station.posts == [FORGE, MINE, DOCK, -1, -1, FORGE])
	var before := station.ore
	station.receive(1, 2, 1)
	_check("full_roster_converts_pods", station.posts.size() == 6 and station.ore == before + 12)
	station.produce(FORGE)
	station.produce(FORGE)
	_check("automation", station.upgrade(FORGE) and station.cores == 0 and station.plates == 0
		and station.preview(FORGE) == Vector3i(-7,3,0))
	station.receive(10, 0, 0)
	for i in 3:
		station.produce(FORGE)
	_check("no_level_four", not station.upgrade(FORGE) and station.plates == 9 and station.cores == 10)
	for person in [0, 5]:
		station.assign(person, FORGE)
	_check("automation_requires_operator", station.preview(FORGE) == Vector3i.ZERO)
	station.assign(1, FORGE)
	station.assign(0, FORGE)
	station.ore = 2
	_check("prioritize_expert", station.preview(FORGE) == Vector3i(-2, 1, 0))
	station.ore = 0
	_check("no_inputs_no_debit", station.produce(FORGE) == Vector3i.ZERO)
	station.ore = Station.LIMIT - 1
	station.assign(3, MINE)
	_check("cap_predictable", station.produce(MINE).x == 1 and station.ore == Station.LIMIT)
	station.receive(100, 100, 100)
	_check("bounded_salvage", station.ore == Station.LIMIT and station.preview(MINE) == Vector3i.ZERO)
	var stock := station.cargo()
	station.receive(2, 3, 1)
	_check("receipt_excludes_overflow_and_counts_multiple_wins",
		station.manifest_since(stock) == "舰芯 +2    电池 +11")

func _path() -> String:
	return OS.get_cache_dir().path_join("station-%d-%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()])

func _legacy() -> void:
	var path := _path()
	var config := ConfigFile.new()
	config.set_value("paint", "unlocked", 2)
	config.set_value("paint", "selected", 2)
	_check("write_legacy", config.save(path) == OK)
	var pilot := Profile.new()
	pilot.open_profile(path)
	var home := pilot.station
	_check("migrate_two_wins", pilot.selected == 2 and pilot.unlocked == 2 and home.cores == 2
		and home.cells == 11 and home.ore == 18 and home.posts.size() == 3)
	var first := Profile.new()
	first.open_profile(path)
	_check("grant_once", first.station.cells == 11 and first.station.ore == 18 and first.station.cores == 2)
	first.free()
	for i in 4:
		home.produce()
	pilot.next()
	_check("fleet_paint_skips_locked_boss_paint", pilot.selected == 4 and pilot.unlocked == 2
		and not pilot.available(3) and pilot.paint_count() == 3)
	home.produce(FORGE)
	home.produce(FORGE)
	home.upgrade(DOCK)
	home.assign(1, DOCK)
	var reopened := Profile.new()
	reopened.open_profile(path)
	var restored := reopened.station
	_check("save_together", reopened.selected == 4 and restored.posts == home.posts and restored.levels == home.levels
		and restored.cells == home.cells and restored.ore == home.ore and restored.plates == 0
		and restored.cores == 1 and restored.ships == 4 and not reopened.save_error)
	_check("next_boss_independent", reopened.earn() == "蔷薇" and reopened.unlocked == 3 and restored.cores == 2)
	reopened.next()
	_check("stock_still_available", reopened.selected == 0)
	reopened.free()
	pilot.free()
	_check("remove_test_file", DirAccess.remove_absolute(path) == OK)

func _invalid() -> void:
	var config := ConfigFile.new()
	var path := _path()
	Station.new().write_to(config)
	for pair: Array in [["schema", 2], ["levels", [1,2]], ["levels", [0,3,4]], ["posts", [1,1]],
			["posts", [9]], ["posts", [{}]], ["ore", -1], ["ships", "4"], ["cells", Station.LIMIT+1]]:
		config.set_value("outpost", pair[0], pair[1])
		_check("reject_bad_" + pair[0], not Station.new().read_from(config))
		Station.new().write_to(config)
	config.set_value("outpost", "schema", 2)
	_check("save_future_schema", config.save(path) == OK)
	var original := FileAccess.get_file_as_bytes(path)
	var profile := Profile.new()
	profile.open_profile(path)
	profile.earn()
	profile.station.produce()
	_check("unknown_schema_untouched", profile.save_error and profile._file.is_empty()
		and original == FileAccess.get_file_as_bytes(path))
	profile.free()
	_check("remove_protected_fixture", DirAccess.remove_absolute(path) == OK)

func _check(label: String, condition: bool) -> void:
	_passed += int(condition)
	_failed += int(not condition)
	print("[OUTPOST_PROFILE] ", label, " pass=", condition)
