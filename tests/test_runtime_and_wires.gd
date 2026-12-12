extends SceneTree

var _passed: int = 0
var _failed: int = 0


func _assert_true(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("FAIL: " + msg)
		print("FAIL: " + msg)


func _assert_eq(a, b, msg: String) -> void:
	if a == b:
		_passed += 1
	else:
		_failed += 1
		var detail := "%s (got %s, expected %s)" % [msg, str(a), str(b)]
		push_error("FAIL: " + detail)
		print("FAIL: " + detail)


var _ran_scene_tests: bool = false


func _initialize() -> void:
	_test_fast_wire_v2_basics()
	_test_fast_wire_v2_crossing_and_ports()
	_test_fast_wire_v2_perf_5000()


func _process(_delta: float) -> bool:
	if not _ran_scene_tests:
		_ran_scene_tests = true
		_test_scenes_instantiate_cleanly()
		print("RUNTIME & WIRE SUITE: %d passed, %d failed" % [_passed, _failed])
		quit(0 if _failed == 0 else 1)
		return true
	return false


func _test_fast_wire_v2_basics() -> void:
	var ws := FastWireSystem.new()
	_assert_true(ws != null, "FastWireSystem instantiates")

	# WIRE_DIRS returns Vector2i (fixes Q/E rotation bug)
	var dirs: Array = ws.get_wire_dirs_const()
	_assert_eq(dirs.size(), 8, "WIRE_DIRS has 8 entries")
	_assert_true(dirs[0] is Vector2i, "WIRE_DIRS[0] is Vector2i")
	_assert_eq(dirs.find(Vector2i(1, 0)), 0, "WIRE_DIRS finds Vector2i(1,0)")

	# Index modulo clamping (fixes OOB crash)
	ws.set_current_wire_dir_index(-1)
	_assert_eq(ws.get_current_wire_dir_index(), 7, "current_wire_dir_index clamps -1 -> 7")
	ws.set_current_wire_dir_index(10)
	_assert_eq(ws.get_current_wire_dir_index(), 2, "current_wire_dir_index clamps 10 -> 2")

	# Wire creation, tier, overwrite without leak, clear
	ws.set_wire(Vector2i(0, 0), Vector2i(1, 0), 1)
	ws.set_wire(Vector2i(1, 0), Vector2i(1, 0), 2)
	_assert_true(ws.has_wire(Vector2i(0, 0)), "wire placed at (0,0)")
	_assert_eq(ws.get_wire_type(Vector2i(0, 0)), "wire", "wire type is wire")
	_assert_eq(ws.get_wire_tier(Vector2i(1, 0)), 2, "wire tier is 2")
	_assert_eq(ws.get_wire_count(), 2, "wire count is 2")

	# MathValuePOD rational transport + inspect_wire
	var accepted: bool = ws.accept_math_item(Vector2i(0, 0), Vector2i(1, 0), MathValue.Kind.RATIONAL, 3, 4, 0.75, 0, 5)
	_assert_true(accepted, "wire accepts rational 3/4")
	var info: Dictionary = ws.inspect_wire(Vector2i(0, 0))
	_assert_true(info.get("has_wire", false), "inspect_wire reports has_wire")
	_assert_eq(int(info.get("item_count", 0)), 1, "inspect_wire shows 1 item")

	# Overwrite wire with junction & serialize/deserialize
	ws.set_junction(Vector2i(1, 0), Vector2i(1, 0), 2)
	ws.add_junction_dir(Vector2i(1, 0), Vector2i(0, 1))
	_assert_eq(ws.get_wire_type(Vector2i(1, 0)), "junction", "overwritten to junction")
	var saved_w: Array = ws.serialize_wires()
	ws.clear()
	_assert_eq(ws.get_wire_count(), 0, "clear removes all wires")
	ws.deserialize_wires(saved_w)
	_assert_eq(ws.get_wire_count(), 2, "deserialize restores 2 wires")
	ws.free()


func _test_fast_wire_v2_crossing_and_ports() -> void:
	var ws := FastWireSystem.new()
	# Horizontal lane: (-1,0) -> (0,0) crossing -> (1,0) port building 100 port 0
	# Vertical lane:   (0,-1) -> (0,0) crossing -> (0,1) port building 200 port 0
	ws.set_wire(Vector2i(-1, 0), Vector2i(1, 0), 3)
	ws.set_crossing(Vector2i(0, 0), 3)
	ws.set_wire(Vector2i(0, -1), Vector2i(0, 1), 3)

	ws.register_input_port(Vector2i(1, 0), 100, 0, Vector2i(-1, 0))
	ws.register_input_port(Vector2i(0, 1), 200, 0, Vector2i(0, -1))
	ws.set_port_can_accept(100, 0, true)
	ws.set_port_can_accept(200, 0, true)

	_assert_true(ws.accept_math_item(Vector2i(-1, 0), Vector2i(1, 0), MathValue.Kind.INT, 42, 1, 42.0, 0, 2), "inject 42 on horizontal")
	_assert_true(ws.accept_math_item(Vector2i(0, -1), Vector2i(0, 1), MathValue.Kind.INT, 99, 1, 99.0, 0, 3), "inject 99 on vertical")

	var got_100 := -1
	var got_200 := -1
	for _i in range(40):
		ws.step_sim(0.05, 1.0)
		var delivered: Array = ws.drain_deliveries()
		for row in delivered:
			var bid: int = int(row[0])
			var num_val: int = int(row[3])
			if bid == 100:
				got_100 = num_val
			elif bid == 200:
				got_200 = num_val

	_assert_eq(got_100, 42, "CROSSING delivers horizontal 42 to building 100 without mixing")
	_assert_eq(got_200, 99, "CROSSING delivers vertical 99 to building 200 without mixing")

	ws.unregister_building_ports(100)
	ws.unregister_building_ports(200)
	ws.free()


func _test_fast_wire_v2_perf_5000() -> void:
	var ws := FastWireSystem.new()
	# Build 50 parallel chains of 100 tiles = 5,000 wires with 5,000 items
	for row in range(50):
		for col in range(100):
			ws.set_wire(Vector2i(col, row), Vector2i(1, 0), 2)
			ws.accept_math_item(Vector2i(col, row), Vector2i(1, 0), MathValue.Kind.INT, row * 100 + col, 1, float(row * 100 + col), 0, 1)
	_assert_eq(ws.get_wire_count(), 5000, "perf grid has 5,000 wires")
	_assert_eq(ws.get_active_item_count(), 5000, "perf grid has 5,000 items")

	var t0 := Time.get_ticks_usec()
	for _i in range(20):
		ws.step_sim(0.05, 1.0)
	var elapsed_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	print("PERF: 5,000 wires x 20 ticks = %.2f ms (%.3f ms/tick)" % [elapsed_ms, elapsed_ms / 20.0])
	_assert_true(elapsed_ms < 500.0, "5,000-item 20-tick sim completes well under 500ms")
	ws.free()


func _test_scenes_instantiate_cleanly() -> void:
	var menu_ps: PackedScene = load("res://main_menu.tscn")
	_assert_true(menu_ps != null, "main_menu.tscn loads")
	if menu_ps:
		var menu := menu_ps.instantiate()
		root.add_child(menu)
		_assert_true(menu.is_inside_tree(), "main_menu enters tree cleanly")
		menu.queue_free()

	var world_ps: PackedScene = load("res://world.tscn")
	_assert_true(world_ps != null, "world.tscn loads")
	if world_ps:
		var world := world_ps.instantiate()
		root.add_child(world)
		_assert_true(world.is_inside_tree(), "world.tscn enters tree cleanly")
		_assert_true(world.get("wire_system") != null, "world initialized wire_system")
		_assert_true(world.get("building_system") != null, "world initialized building_system")
		_assert_true(world.get("economy_manager") != null, "world initialized economy_manager")
		_assert_true(world.get("research_manager") != null, "world initialized research_manager")
		_assert_true(world.get("hud") != null, "world initialized hud")
		_assert_true(world.get("inspector") != null and world.get("inspector").get("_connected_events") == true, "BuildingInspector connected to GameEvents")
		_assert_true(world.get("tech_modal") != null and world.get("tech_modal").get("_connected_events") == true, "TechTreeModal connected to GameEvents")
		# Run 10 synthetic frames of _process
		for _f in range(10):
			world._process(0.05)
		var payload: Dictionary = world.build_save_payload()
		_assert_true(payload.has("buildings") and payload.has("wires") and payload.has("economy") and payload.has("research"), "world builds valid save payload")
		world.queue_free()
