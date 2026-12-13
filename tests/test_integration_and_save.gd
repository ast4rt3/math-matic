extends SceneTree
## Headless integration & save/load test suite for Math-matic Tycoon Factory.

const GameRegistryScript := preload("res://scripts/core/GameRegistry.gd")
const SaveManagerScript := preload("res://scripts/core/SaveManager.gd")

var _passed: int = 0
var _failed: int = 0


class _FallbackWireBus extends Node2D:
	var wires: Dictionary = {} # Vector2i -> Vector2i dir
	var ports: Dictionary = {} # Vector2i -> Array[Dictionary]
	var deliveries: Array = []

	func set_wire(tile: Vector2i, dir: Vector2i, _tier: int = 1) -> void:
		wires[tile] = dir

	func has_wire(tile: Vector2i) -> bool:
		return wires.has(tile)

	func get_wire_type(_tile: Vector2i) -> String:
		return "wire"

	func get_wire_dir(tile: Vector2i) -> Vector2i:
		return wires.get(tile, Vector2i.RIGHT)

	func remove_wire(tile: Vector2i) -> void:
		wires.erase(tile)

	func register_input_port(tile: Vector2i, bid: int, port_idx: int, facing: Vector2i) -> void:
		if not ports.has(tile):
			ports[tile] = []
		ports[tile].append({"bid": bid, "port_idx": port_idx, "facing": facing, "can_accept": true})

	func unregister_building_ports(bid: int) -> void:
		for tile in ports.keys():
			var kept: Array = []
			for p in ports[tile]:
				if int(p["bid"]) != bid:
					kept.append(p)
			ports[tile] = kept

	func set_port_can_accept(bid: int, port_idx: int, can_accept: bool) -> void:
		for tile in ports.keys():
			for p in ports[tile]:
				if int(p["bid"]) == bid and int(p["port_idx"]) == port_idx:
					p["can_accept"] = can_accept

	func accept_math_item(tile: Vector2i, _from_dir: Vector2i, kind: int, num: int, den: int, fval: float, err: int, complexity: int) -> bool:
		if not wires.has(tile):
			return false
		var cur := tile
		for _step in range(16):
			var d: Vector2i = wires.get(cur, Vector2i.ZERO)
			if d == Vector2i.ZERO:
				return false
			var nxt := cur + d
			if ports.has(nxt):
				for p in ports[nxt]:
					var pf: Vector2i = p["facing"]
					if bool(p["can_accept"]) and (pf == Vector2i.ZERO or pf == -d):
						deliveries.append([int(p["bid"]), int(p["port_idx"]), kind, num, den, fval, err, complexity])
						return true
				return false
			if wires.has(nxt):
				cur = nxt
			else:
				return false
		return false

	func step_sim(_dt: float, _speed_mult: float) -> void:
		pass

	func drain_deliveries() -> Array:
		var out := deliveries.duplicate()
		deliveries.clear()
		return out


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("[FAIL] ", msg)


func _initialize() -> void:
	_test_game_registry()
	_test_save_manager_roundtrip()
	_test_save_manager_blueprints()
	_test_factory_end_to_end()

	print("Integration & Save Tests: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_game_registry() -> void:
	var reg: Node = GameRegistryScript.new()
	reg.reload_all()

	var buildings: Array = reg.get_all_buildings()
	var techs: Array = reg.get_all_techs()
	var recipes: Array = reg.get_all_recipes()

	_check(buildings.size() == 28, "GameRegistry loads all 28 buildings (got %d)" % buildings.size())
	_check(techs.size() == 17, "GameRegistry loads all 17 tech nodes (got %d)" % techs.size())
	_check(recipes.size() == 10, "GameRegistry loads all 10 formula recipes (got %d)" % recipes.size())
	_check(reg.get_building(&"core") != null, "GameRegistry contains core")
	var mine_def = reg.get_building(&"mine_1")
	_check(mine_def != null and str(mine_def.display_name) == "Miner", "GameRegistry mine_1 is renamed to 'Miner'")
	_check(reg.get_building(&"formula_mk1") != null, "GameRegistry contains formula_mk1")
	_check(reg.get_building(&"speed_sensor") != null, "GameRegistry contains Stage 5 speed_sensor")
	_check(reg.get_building(&"belt_blender") != null, "GameRegistry contains Stage 6 belt_blender")
	_check(reg.get_tech(&"t2_logic") != null, "GameRegistry contains t2_logic")
	_check(reg.get_tech(&"t5_pulse_flow") != null, "GameRegistry contains Stage 5 t5_pulse_flow")
	_check(reg.get_tech(&"t6_prism_vault") != null, "GameRegistry contains Stage 6 t6_prism_vault")
	_check(reg.get_recipe(&"quadratic") != null, "GameRegistry contains quadratic recipe")
	reg.free()


func _test_save_manager_roundtrip() -> void:
	var sm: Node = SaveManagerScript.new()
	var test_slot := "test_integration_roundtrip"
	sm.delete_save(test_slot)
	_check(not sm.has_save(test_slot), "Slot initially absent")

	var payload := {
		"mode": "tycoon",
		"defense_mode_enabled": false,
		"sim_clock": {"current_tick": 420, "game_speed": 2.0},
		"economy": {"credits": 345.5, "total_earned": 500.0},
		"buildings": [{"id": 1, "def": "core", "tile": [-2, -2], "rot": 0, "state": {}}],
		"wires": [[0, 0, 0, 0, 1]],
	}
	var saved: bool = sm.save_game(test_slot, payload)
	_check(saved, "SaveManager.save_game returns true")
	_check(sm.has_save(test_slot), "SaveManager.has_save returns true after save")

	var meta: Dictionary = sm.get_save_meta(test_slot)
	_check(bool(meta.get("exists", false)), "get_save_meta reports exists=true")
	_check(int(meta.get("schema_version", 0)) == 1, "schema_version == 1")
	_check(is_equal_approx(float(meta.get("credits", 0.0)), 345.5), "meta credits matches 345.5")
	_check(int(meta.get("sim_tick", 0)) == 420, "meta sim_tick matches 420")
	_check(int(meta.get("building_count", 0)) == 1, "meta building_count == 1")
	_check(int(meta.get("wire_count", 0)) == 1, "meta wire_count == 1")

	var loaded: Dictionary = sm.load_game(test_slot)
	_check(not loaded.is_empty(), "load_game returns non-empty dict")
	_check(str(loaded.get("mode", "")) == "tycoon", "loaded mode == tycoon")
	_check(int((loaded.get("sim_clock", {}) as Dictionary).get("current_tick", 0)) == 420, "loaded sim tick == 420")
	_check(is_equal_approx(float((loaded.get("economy", {}) as Dictionary).get("credits", 0.0)), 345.5), "loaded credits == 345.5")

	# Overwrite same slot to verify atomic replace on Windows
	payload["economy"]["credits"] = 999.0
	_check(sm.save_game(test_slot, payload), "Atomic overwrite of existing save succeeds")
	var reloaded: Dictionary = sm.load_game(test_slot)
	_check(is_equal_approx(float((reloaded.get("economy", {}) as Dictionary).get("credits", 0.0)), 999.0), "Overwritten credits == 999.0")

	_check(sm.delete_save(test_slot), "delete_save removes test file")
	_check(not sm.has_save(test_slot), "has_save false after delete")
	sm.free()


func _test_save_manager_blueprints() -> void:
	var sm: Node = SaveManagerScript.new()
	var before_count: int = sm.load_blueprints().size()

	var bp_payload := {
		"size": [4, 3],
		"buildings": [
			{"def_id": "mine_1", "rel_tile": [0, 0], "rot": 0, "config": {"constant_value": 1}},
			{"def_id": "adder", "rel_tile": [2, 0], "rot": 0, "config": {}},
		],
		"wires": [
			{"rel_tile": [1, 0], "type": "wire", "tier": 1, "dirs": [[1, 0]]},
		],
	}

	var saved1: Dictionary = sm.save_blueprint("  Test Adder Row  ", bp_payload)
	var id1: String = str(saved1.get("id", ""))
	_check(not id1.is_empty(), "save_blueprint generates non-empty unique id")
	_check(str(saved1.get("name", "")) == "Test Adder Row", "save_blueprint trims and stores name")
	_check(int(saved1.get("building_count", -1)) == 2, "save_blueprint records building_count == 2")
	_check(int(saved1.get("wire_count", -1)) == 1, "save_blueprint records wire_count == 1")
	_check(not str(saved1.get("created_at", "")).is_empty(), "save_blueprint stores created_at timestamp")

	var saved2: Dictionary = sm.save_blueprint("Second Blueprint", bp_payload)
	var id2: String = str(saved2.get("id", ""))
	_check(not id2.is_empty() and id2 != id1, "Consecutive save_blueprint calls generate distinct ids")

	# Load via a fresh SaveManager instance to verify disk persistence
	var sm2: Node = SaveManagerScript.new()
	var loaded_all: Array[Dictionary] = sm2.load_blueprints()
	_check(loaded_all.size() == before_count + 2, "load_blueprints persists saved entries on disk")

	# Rename first blueprint
	_check(not sm2.rename_blueprint(id1, "   "), "rename_blueprint rejects blank name")
	_check(not sm2.rename_blueprint("nonexistent_bp_id", "New Name"), "rename_blueprint rejects unknown id")
	_check(sm2.rename_blueprint(id1, "Renamed Adder Row"), "rename_blueprint succeeds for valid id")

	var after_rename: Array[Dictionary] = sm.load_blueprints()
	var found_renamed := false
	for bp in after_rename:
		if str(bp.get("id", "")) == id1 and str(bp.get("name", "")) == "Renamed Adder Row":
			found_renamed = true
			break
	_check(found_renamed, "Renamed blueprint persists across load_blueprints")

	# Delete both test blueprints
	_check(sm.delete_blueprint(id1), "delete_blueprint removes first test blueprint")
	_check(not sm.delete_blueprint(id1), "delete_blueprint returns false for already deleted id")
	_check(sm.delete_blueprint(id2), "delete_blueprint removes second test blueprint")
	_check(sm2.load_blueprints().size() == before_count, "Blueprint count restored to initial state after cleanup")

	sm2.free()
	sm.free()


func _test_factory_end_to_end() -> void:
	# Pipeline: Mine(1) + Mine(1) -> Adder(2) -> FormulaMachine(a^2 + 3 -> 7) -> Core -> Economy + Research(t2_logic requires 7!)
	var host := Node2D.new()
	root.add_child(host)

	var grid := GridSystem.new()
	grid.setup_bounds(Rect2(-512, -512, 1024, 1024))
	host.add_child(grid)

	var wire_sys: Node2D
	var using_cpp := ClassDB.class_exists(&"FastWireSystem")
	if using_cpp:
		wire_sys = ClassDB.instantiate(&"FastWireSystem") as Node2D
		print("[INFO] Using native C++ FastWireSystem for end-to-end test")
	else:
		wire_sys = _FallbackWireBus.new()
		print("[INFO] Using fallback wire bus for end-to-end test (FastWireSystem DLL not yet loaded)")
	host.add_child(wire_sys)
	grid.wire_system = wire_sys

	var rm := ResearchManager.new()
	host.add_child(rm)
	# Unlock prerequisites so t2_logic (requires 120 x 7) auto-tracks in parallel and ^ op is unlocked for FormulaMachine
	rm.unlocked_techs[&"t1_sub_neg"] = true
	rm.unlocked_techs[&"t1_logistics"] = true
	rm.unlocked_techs[&"t1_multiply"] = true
	rm.unlocked_techs[&"t2_division"] = true
	rm.unlocked_techs[&"t2_formula_1"] = true
	rm.unlocked_techs[&"t3_powers"] = true
	_check(rm.active_tech_id == &"", "No manual active_tech_id required for t2_logic auto-tracking")

	var econ := EconomyManager.new()
	econ.research_manager = rm
	host.add_child(econ)
	var start_credits := econ.credits

	var bs := BuildingSystem.new()
	bs.grid_system = grid
	bs.wire_system = wire_sys
	bs.set_managers(econ, rm)
	host.add_child(bs)

	var catalog := {}
	for d in BuildingDefinition.build_default_catalog():
		catalog[d.id] = d

	# Place Core at (2, 0): 4x4, west input ports at (2, 1) and (2, 2) facing LEFT
	var core := bs.place_building(catalog[&"core"], Vector2i(2, 0), 0) as CoreBuilding
	_check(core != null, "Core placed at (2, 0)")

	# Place FormulaMachine Mk1 at (-1, 0): 3x3, in_a at (-1, 0) LEFT, out at (1, 1) RIGHT -> adjacent (2, 1) = Core in_w1!
	var formula := bs.place_building(catalog[&"formula_mk1"], Vector2i(-1, 0), 0) as FormulaMachine
	_check(formula != null, "FormulaMachine Mk1 placed at (-1, 0)")
	var prog := formula.compile_expression("a^2 + 3")
	_check(prog.is_valid, "Formula 'a^2 + 3' compiles cleanly (err: %s)" % prog.error_message)

	# Place Adder at (-3, 0): 2x2, in_a at (-3, 0) LEFT, in_b at (-3, 1) LEFT, out at (-2, 0) RIGHT -> adjacent (-1, 0) = Formula in_a!
	var adder := bs.place_building(catalog[&"adder"], Vector2i(-3, 0), 0) as OperatorMachine
	_check(adder != null, "Adder placed at (-3, 0)")

	# Place Mine A at (-7, -1): 2x2, out at (-6, -1) RIGHT -> wire (-5, -1) RIGHT -> (-4, -1) DOWN -> (-4, 0) RIGHT -> Adder in_a (-3, 0)
	var mine_a := bs.place_building(catalog[&"mine_1"], Vector2i(-7, -1), 0) as SourceMachine
	_check(mine_a != null, "Mine A placed at (-7, -1)")
	mine_a.set_constant_value(1)

	# Place Mine B at (-7, 1): 2x2, out at (-6, 1) RIGHT -> wire (-5, 1) RIGHT -> (-4, 1) RIGHT -> Adder in_b (-3, 1)
	var mine_b := bs.place_building(catalog[&"mine_1"], Vector2i(-7, 1), 0) as SourceMachine
	_check(mine_b != null, "Mine B placed at (-7, 1)")
	mine_b.set_constant_value(1)

	# Lay wires from Mines to Adder
	wire_sys.set_wire(Vector2i(-5, -1), Vector2i(1, 0), 1)
	wire_sys.set_wire(Vector2i(-4, -1), Vector2i(0, 1), 1)
	wire_sys.set_wire(Vector2i(-4, 0), Vector2i(1, 0), 1)

	wire_sys.set_wire(Vector2i(-5, 1), Vector2i(1, 0), 1)
	wire_sys.set_wire(Vector2i(-4, 1), Vector2i(1, 0), 1)

	# Simulate 240 ticks (12 seconds at 20 TPS)
	for t in range(1, 241):
		wire_sys.step_sim(SimClock.FIXED_DT, rm.get_wire_speed_multiplier())
		bs.tick_buildings(t, econ.get_compute_efficiency())
		econ.tick_economy(SimClock.FIXED_DT)

	var delivered_7: int = int(econ.core_inventory.get("7", 0))
	var tech_prog: Array[int] = rm.get_tech_progress(&"t2_logic")
	var prog_7: int = tech_prog[0] if not tech_prog.is_empty() else 0

	_check(core.total_delivered > 0, "Core received delivered items (count=%d)" % core.total_delivered)
	_check(delivered_7 >= 3, "Core inventory received '7' from Mine(1)+Mine(1)->Adder(2)->Formula(a^2+3) (count=%d)" % delivered_7)
	_check(prog_7 == delivered_7, "ResearchManager t2_logic progressed by delivered '7's (%d == %d)" % [prog_7, delivered_7])
	# Also verify spot market credits earned once t2_logic is unlocked and no longer consuming 7s:
	rm.unlocked_techs[&"t2_logic"] = true
	for t in range(241, 321):
		wire_sys.step_sim(SimClock.FIXED_DT, rm.get_wire_speed_multiplier())
		bs.tick_buildings(t, econ.get_compute_efficiency())
		econ.tick_economy(SimClock.FIXED_DT)
	_check(econ.credits > start_credits, "EconomyManager earned credits from Spot Market (%.1f > %.1f)" % [econ.credits, start_credits])

	# Verify BuildingSystem serialize -> clear -> deserialize preserves FormulaMachine expression
	var serialized_b: Array = bs.serialize_buildings()
	_check(serialized_b.size() == 5, "Serialized 5 buildings (got %d)" % serialized_b.size())
	bs.deserialize_buildings(serialized_b, catalog)
	var restored_formula := bs.get_building_at_tile(Vector2i(-1, 0)) as FormulaMachine
	_check(restored_formula != null and restored_formula.expression == "a^2 + 3", "Restored FormulaMachine preserves expression 'a^2 + 3'")

	host.free()
