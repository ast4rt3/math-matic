extends SceneTree
## Headless unit tests for GameEvents, GameRegistry, TechNode, ResearchManager,
## ContractData, and EconomyManager.
## Run with:
##   L:\Applications\Godot\Godot_v4.7.2-stable_win64_console.exe --headless --path L:\math-matic -s res://tests/test_economy_and_research.gd

const _MathValue := preload("res://scripts/math/MathValue.gd")
const _TechNode := preload("res://scripts/research/TechNode.gd")
const _ResearchManager := preload("res://scripts/research/ResearchManager.gd")
const _ContractData := preload("res://scripts/economy/ContractData.gd")
const _EconomyManager := preload("res://scripts/economy/EconomyManager.gd")

var _failures: Array[String] = []
var _passed: int = 0


func _init() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	_test_game_events()
	_test_game_registry()
	_test_spot_market_pricing_and_bonuses()
	_test_saturation_decay_and_recovery()
	_test_error_disposal_penalty()
	_test_compute_budget_and_efficiency()
	_test_quota_and_predicate_contracts()
	_test_sustained_rate_contract()
	_test_standing_orders_and_slot_expansion()
	_test_research_dag_and_modifiers()
	_test_research_sandbox_unlock()
	_test_serialize_deserialize_roundtrips()

	if _failures.is_empty():
		print("[PASS] test_economy_and_research: %d assertions passed, 0 failed." % _passed)
		quit(0)
	else:
		printerr("[FAIL] test_economy_and_research: %d passed, %d failed:" % [_passed, _failures.size()])
		for f in _failures:
			printerr("  - " + f)
		quit(1)


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failures.append(msg)


func _assert_approx(actual: float, expected: float, eps: float, msg: String) -> void:
	if absf(actual - expected) <= eps:
		_passed += 1
	else:
		_failures.append("%s (expected %.6f, got %.6f)" % [msg, expected, actual])


func _test_game_events() -> void:
	var events_script = load("res://scripts/core/GameEvents.gd")
	_assert(events_script != null, "GameEvents.gd should load cleanly")
	var events: Node = events_script.new()
	var received: Array = []
	events.credits_changed.connect(func(c: float, d: float): received.append([c, d]))
	events.credits_changed.emit(125.0, 25.0)
	_assert(received.size() == 1 and is_equal_approx(received[0][0], 125.0), "GameEvents credits_changed signal emits")

	var notif: Array = []
	events.notification_posted.connect(func(t: String, l: String): notif.append([t, l]))
	events.post_notification("Unlocked!", "success")
	_assert(notif.size() == 1 and notif[0][0] == "Unlocked!" and notif[0][1] == "success", "GameEvents post_notification emits")
	events.free()


func _test_game_registry() -> void:
	var reg_script = load("res://scripts/core/GameRegistry.gd")
	_assert(reg_script != null, "GameRegistry.gd should load cleanly")
	var reg: Node = reg_script.new()
	reg.reload_all()

	var techs: Array[_TechNode] = reg.get_all_techs()
	_assert(techs.size() == 15, "GameRegistry fallback provides 15 default tech nodes (got %d)" % techs.size())
	_assert(reg.get_tech(&"t0_basics") != null, "GameRegistry indexes t0_basics")
	_assert(reg.get_tech(&"t4_formula_3") != null, "GameRegistry indexes t4_formula_3")

	var recipes: Array = reg.get_all_recipes()
	_assert(recipes.size() == 10, "GameRegistry fallback provides 10 preset recipes (got %d)" % recipes.size())
	var pyth = reg.get_recipe(&"pythagorean")
	_assert(pyth != null and str(pyth.get("expression")) == "sqrt(a^2 + b^2)", "GameRegistry indexes Pythagorean preset recipe")
	reg.free()


func _test_spot_market_pricing_and_bonuses() -> void:
	var econ := _EconomyManager.new()
	var rm := _ResearchManager.new()

	# Basic integer 1 (complexity 0): base = 1 + 0.5 * log2(2) + 0 = 1.5; square(1) -> *1.25 = 1.875
	# Wait: check 2 (prime, not square): base = 1 + 0.5 * log2(3), prime * 1.5
	var v_ten := _MathValue.from_int(10, 0) # neither prime nor square nor rational
	var expected_ten: float = 1.0 + 0.5 * (log(11.0) / log(2.0))
	_assert_approx(econ.estimate_spot_price(v_ten, rm), expected_ten, 1e-4, "Spot price for 10 (no bonus)")

	# Complexity bonus: +1.5 * complexity
	var v_ten_comp := _MathValue.from_int(10, 4)
	var expected_ten_comp: float = expected_ten + 6.0
	_assert_approx(econ.estimate_spot_price(v_ten_comp, rm), expected_ten_comp, 1e-4, "Spot price adds 1.5 * complexity")

	# Prime bonus (*1.5)
	var v_prime := _MathValue.from_int(13, 0)
	var expected_prime: float = (1.0 + 0.5 * (log(14.0) / log(2.0))) * 1.5
	_assert_approx(econ.estimate_spot_price(v_prime, rm), expected_prime, 1e-4, "Spot price applies 1.5x prime multiplier")

	# Rational bonus (*1.35)
	var v_frac := _MathValue.from_rational(3, 4, 2)
	var expected_frac: float = (1.0 + 0.5 * (log(1.75) / log(2.0)) + 3.0) * 1.35
	_assert_approx(econ.estimate_spot_price(v_frac, rm), expected_frac, 1e-4, "Spot price applies 1.35x rational multiplier")

	# Perfect square bonus (*1.25)
	var v_sq := _MathValue.from_int(16, 1)
	var expected_sq: float = (1.0 + 0.5 * (log(17.0) / log(2.0)) + 1.5) * 1.25
	_assert_approx(econ.estimate_spot_price(v_sq, rm), expected_sq, 1e-4, "Spot price applies 1.25x perfect square multiplier")

	# Delivering updates credits & inventory
	var start_credits: float = econ.credits
	var res: Dictionary = econ.on_number_delivered(v_prime, rm)
	_assert_approx(float(res["sold_for"]), expected_prime, 1e-4, "on_number_delivered returns sold_for")
	_assert_approx(econ.credits, start_credits + expected_prime, 1e-4, "Credits increase by spot sale")
	_assert(int(econ.core_inventory.get("13", 0)) == 1, "Core inventory tracks canonical key count")

	econ.free()
	rm.free()


func _test_saturation_decay_and_recovery() -> void:
	var econ := _EconomyManager.new()
	var one := _MathValue.from_int(1, 0)

	var first_sale: float = float(econ.on_number_delivered(one)["sold_for"])
	var second_sale: float = float(econ.on_number_delivered(one)["sold_for"])
	_assert(second_sale < first_sale, "Repeated delivery of 1 decays spot price")
	_assert_approx(second_sale / first_sale, 1.0 / 1.08, 1e-4, "2nd delivery decays by 1 / (1 + 0.08)")

	# Flood 150 more deliveries of 1 to hit the 0.10 saturation floor
	var last_sale: float = second_sale
	for _i in range(150):
		last_sale = float(econ.on_number_delivered(one)["sold_for"])
	_assert_approx(econ.get_saturation_multiplier("1"), 0.10, 1e-5, "Saturation multiplier clamps at 0.10 floor")
	_assert_approx(last_sale / first_sale, 0.10, 1e-4, "Flooded spot price clamps at 10% floor")

	# Advance past 60s window; saturation should fully recover to 1.0
	econ.tick_economy(61.0)
	_assert_approx(econ.get_saturation_multiplier("1"), 1.0, 1e-5, "Saturation recovers to 1.0 after 60s window expires")
	econ.free()


func _test_error_disposal_penalty() -> void:
	var econ := _EconomyManager.new()
	econ.credits = 50.0
	var err_val := _MathValue.from_error(_MathValue.ErrorCode.DIV_ZERO, 3)
	var res: Dictionary = econ.on_number_delivered(err_val)
	_assert_approx(float(res["sold_for"]), -2.0, 1e-5, "Error item incurs -$2.0 disposal penalty")
	_assert_approx(econ.credits, 48.0, 1e-5, "Credits reduced by $2.0 on error delivery")
	_assert(int(econ.core_inventory.get("ERR:DIV0", 0)) == 1, "Error recorded in core inventory")
	econ.free()


func _test_compute_budget_and_efficiency() -> void:
	var econ := _EconomyManager.new()
	var rm := _ResearchManager.new()
	econ.research_manager = rm
	econ.compute_base = 50.0
	econ.compute_bonus = 0.0
	econ.compute_used = 40.0
	_assert_approx(econ.get_compute_capacity(), 50.0, 1e-5, "Base compute capacity is 50")
	_assert_approx(econ.get_compute_efficiency(), 1.0, 1e-5, "Efficiency is 1.0 when used <= capacity")

	econ.compute_used = 100.0
	_assert_approx(econ.get_compute_efficiency(), 0.5, 1e-5, "Efficiency scales to cap/used when overloaded")

	econ.compute_used = 1000.0
	_assert_approx(econ.get_compute_efficiency(), 0.2, 1e-5, "Efficiency clamps at 0.2 minimum floor")

	# Adding building bonus + research bonus increases capacity
	econ.compute_bonus = 40.0
	rm.unlock_all_for_sandbox() # +30 + 50 + 100 = +180 research compute bonus
	_assert_approx(econ.get_compute_capacity(), 270.0, 1e-5, "Compute capacity sums base + building + research bonuses")

	econ.free()
	rm.free()


func _test_quota_and_predicate_contracts() -> void:
	var econ := _EconomyManager.new()
	econ.credits = 0.0

	var quota := _ContractData.new()
	quota.id = "test_quota_12"
	quota.kind = "quota"
	quota.matcher = {"matcher": "exact", "target": "12"}
	quota.target_count = 3
	quota.reward_credits = 75.0
	econ.add_contract(quota)

	var pred := _ContractData.new()
	pred.id = "test_pred_prime"
	pred.kind = "predicate"
	pred.matcher = {"matcher": "prime_gt", "min": 10}
	pred.target_count = 2
	pred.reward_credits = 120.0
	econ.add_contract(pred)

	var completed_ids: Array[String] = []
	econ.contract_completed.connect(func(cid: String, _rew: float): completed_ids.append(cid))

	# Deliver 12 three times
	for _i in range(3):
		econ.on_number_delivered(_MathValue.from_int(12))
	_assert(quota.completed, "Quota contract completes at target_count")
	_assert_approx(econ.credits, 75.0, 1e-5, "Quota completion awards reward_credits")

	# Non-matching prime (7 is not > 10) should not progress predicate contract
	var res7: Dictionary = econ.on_number_delivered(_MathValue.from_int(7))
	_assert(res7["contracts_progressed"].is_empty(), "Prime 7 does not match prime_gt 10")
	_assert(pred.current_count == 0, "Predicate count unchanged on non-match")

	# Matching primes 11 and 13
	econ.on_number_delivered(_MathValue.from_int(11))
	econ.on_number_delivered(_MathValue.from_int(13))
	_assert(pred.completed, "Predicate contract completes after 2 primes > 10")
	_assert(completed_ids.size() == 2, "contract_completed emitted for both contracts")
	_assert(econ.completed_contracts_count == 2, "completed_contracts_count tracks total completions")

	# Tick refills active contracts to base 3 slots
	econ.tick_economy(0.1)
	_assert(econ.active_contracts.size() == 3, "tick_economy removes completed contracts and refills to 3 slots")
	econ.free()


func _test_sustained_rate_contract() -> void:
	var econ := _EconomyManager.new()
	econ.credits = 0.0

	var rate_c := _ContractData.new()
	rate_c.id = "test_rate_5"
	rate_c.kind = "rate"
	rate_c.matcher = {"matcher": "exact", "target": "5"}
	rate_c.target_rate = 2.0
	rate_c.sustain_seconds = 3.0
	rate_c.reward_credits = 200.0
	econ.add_contract(rate_c)

	# Deliver 2 items/sec for 3.5s (1 item every 0.5s)
	var five := _MathValue.from_int(5)
	for step in range(8):
		econ.on_number_delivered(five)
		econ.tick_economy(0.5)
		if rate_c.completed:
			break

	_assert(rate_c.completed, "Sustained-rate contract completes after sustaining target_rate")
	_assert_approx(econ.credits, 200.0, 1e-5, "Sustained-rate contract awards credits")
	econ.free()


func _test_standing_orders_and_slot_expansion() -> void:
	var rm := _ResearchManager.new()
	var econ := _EconomyManager.new()
	econ.research_manager = rm

	# Unlock up to t3_exchange
	rm.unlock_all_for_sandbox()
	_assert(rm.has_standing_orders(), "Standing orders flag enabled when t3_exchange unlocked")
	_assert(econ.get_max_contract_slots() == 4, "t3_exchange expands contract slots from 3 to 4")

	econ.tick_economy(0.1)
	_assert(econ.active_contracts.size() == 4, "4 active contracts populated after slot expansion")
	_assert(econ.standing_orders.size() >= 1, "Standing orders auto-populated when unlocked")

	# Standing orders pay constant rate immune to saturation decay
	var prime17 := _MathValue.from_int(17)
	var p1: float = float(econ.on_number_delivered(prime17, rm)["sold_for"])
	var p2: float = float(econ.on_number_delivered(prime17, rm)["sold_for"])
	_assert(p1 > 0.0, "Standing order pays per item")
	_assert_approx(p1, p2, 1e-5, "Standing order payout is immune to saturation decay")
	econ.free()
	rm.free()


func _test_research_dag_and_modifiers() -> void:
	var rm := _ResearchManager.new()
	var econ := _EconomyManager.new()
	econ.credits = 10000.0

	# Initial T0 state
	_assert(rm.is_tech_unlocked(&"t0_basics"), "t0_basics unlocked at start")
	_assert(rm.is_building_unlocked(&"mine_1") and rm.is_building_unlocked(&"adder"), "T0 buildings unlocked")
	_assert(not rm.is_building_unlocked(&"divider"), "T2 divider locked at start")
	_assert(rm.is_digit_unlocked(1) and not rm.is_digit_unlocked(2), "Only digit 1 unlocked at start")
	_assert(rm.get_unlocked_formula_ops().has(&"+"), "Op '+' unlocked at start")

	# Prerequisites enforced
	_assert(not rm.can_start_tech(&"t2_division"), "Cannot start t2_division before T1 prereqs")
	_assert(not rm.set_active_tech(&"t2_division"), "set_active_tech rejects locked prereq tech")
	_assert(rm.can_start_tech(&"t1_sub_neg"), "Can start t1_sub_neg with t0_basics unlocked")

	# Complete t1_sub_neg (requires 30x '2' and $25)
	_assert(rm.set_active_tech(&"t1_sub_neg"), "Set active tech to t1_sub_neg")
	var two := _MathValue.from_int(2)
	for _i in range(29):
		_assert(rm.on_number_delivered(two), "Delivery advances active research")
	_assert(not rm.try_complete_tech(&"t1_sub_neg", econ), "Cannot complete before meeting full count")

	rm.on_number_delivered(two)
	# Test insufficient credits check
	econ.credits = 10.0
	_assert(not rm.try_complete_tech(&"t1_sub_neg", econ), "Cannot complete without enough credits")
	econ.credits = 100.0
	_assert(rm.try_complete_tech(&"t1_sub_neg", econ), "Completes t1_sub_neg when requirements & credits met")
	_assert_approx(econ.credits, 75.0, 1e-5, "Deducts credit_cost ($25) on completion")
	_assert(rm.is_building_unlocked(&"subtractor") and rm.is_building_unlocked(&"negator"), "Unlocks subtractor & negator")
	_assert(rm.is_digit_unlocked(0) and rm.is_digit_unlocked(2), "Unlocks digits 0 and 2")
	_assert(rm.get_unlocked_formula_ops().has(&"-"), "Unlocks '-' formula op")

	# Complete t1_multiply (40x '4', $40) so t2_division prereqs are satisfied
	_assert(rm.set_active_tech(&"t1_multiply"), "Set active tech to t1_multiply")
	var four := _MathValue.from_int(4)
	for _i in range(40):
		rm.on_number_delivered(four)
	_assert(rm.try_complete_tech(&"t1_multiply", econ), "Completes t1_multiply")
	_assert(rm.can_start_tech(&"t2_division"), "t2_division now available after both T1 prereqs")

	# Complete t1_logistics (50x '3', $35) -> t2_conduits (100x '6', $180)
	econ.credits = 2000.0
	rm.set_active_tech(&"t1_logistics")
	for _i in range(50):
		rm.on_number_delivered(_MathValue.from_int(3))
	_assert(rm.try_complete_tech(&"t1_logistics", econ), "Completes t1_logistics")

	rm.set_active_tech(&"t2_conduits")
	for _i in range(100):
		rm.on_number_delivered(_MathValue.from_int(6))
	_assert(rm.try_complete_tech(&"t2_conduits", econ), "Completes t2_conduits")
	_assert_approx(rm.get_wire_speed_multiplier(), 1.25, 1e-5, "t2_conduits boosts wire speed to 1.25x")
	_assert_approx(rm.get_bonus_compute(), 30.0, 1e-5, "t2_conduits grants +30 compute bonus")
	_assert(rm.is_digit_unlocked(9), "t2_conduits unlocks digits 4..9")

	# Complete t3_exchange ($600, no number reqs)
	_assert(rm.try_complete_tech(&"t3_exchange", econ), "Completes t3_exchange with credits only")
	_assert(rm.has_standing_orders(), "t3_exchange unlocks standing_orders")
	_assert(rm.get_bonus_contract_slots() == 1, "t3_exchange grants +1 contract slot")
	_assert_approx(rm.get_market_price_multiplier(), 1.25, 1e-5, "t3_exchange grants 1.25x market price mult")

	# Check rational matcher on t3_formula_2
	rm.set_active_tech(&"t2_division")
	for _i in range(60):
		rm.on_number_delivered(_MathValue.from_int(12))
	_assert(rm.try_complete_tech(&"t2_division", econ), "Completes t2_division")

	rm.set_active_tech(&"t2_formula_1")
	for _i in range(80):
		rm.on_number_delivered(_MathValue.from_int(15))
	_assert(rm.try_complete_tech(&"t2_formula_1", econ), "Completes t2_formula_1")
	_assert(rm.get_formula_complexity_cap() == 6, "t2_formula_1 sets formula_complexity_cap to 6")

	rm.set_active_tech(&"t3_formula_2")
	# Integer 2 should NOT satisfy rational matcher
	_assert(not rm.on_number_delivered(_MathValue.from_int(2)), "Integer does not advance 'rational' requirement")
	for _i in range(50):
		_assert(rm.on_number_delivered(_MathValue.from_rational(2, 3)), "Fraction advances 'rational' requirement")
	_assert(rm.try_complete_tech(&"t3_formula_2", econ), "Completes t3_formula_2")
	_assert(rm.get_formula_complexity_cap() == 14, "t3_formula_2 raises formula_complexity_cap to 14")
	_assert_approx(rm.get_bonus_compute(), 80.0, 1e-5, "Compute bonus accumulates to 30 + 50 = 80")

	econ.free()
	rm.free()


func _test_research_sandbox_unlock() -> void:
	var rm := _ResearchManager.new()
	rm.unlock_all_for_sandbox()
	_assert(rm.is_tech_unlocked(&"t4_formula_3"), "Sandbox unlocks T4 formula lab")
	_assert(rm.is_tech_unlocked(&"t4_quantum_bus"), "Sandbox unlocks T4 quantum bus")
	_assert(rm.is_tech_unlocked(&"t4_defense"), "Sandbox unlocks T4 defense")
	_assert(rm.get_formula_complexity_cap() == 30, "Sandbox cap reaches 30")
	_assert(rm.is_digit_unlocked(-1), "Sandbox unlocks -1 digit")
	_assert(rm.is_building_unlocked(&"turret"), "Sandbox unlocks turret")
	_assert(rm.get_unlocked_formula_ops().has(&"sin"), "Sandbox unlocks transcendental ops")
	rm.free()


func _test_serialize_deserialize_roundtrips() -> void:
	var rm := _ResearchManager.new()
	var econ := _EconomyManager.new()
	econ.research_manager = rm
	econ.credits = 432.5
	econ.total_earned = 987.25
	econ.compute_bonus = 40.0
	econ.compute_used = 22.5
	econ.completed_contracts_count = 4
	econ.sim_time = 123.5

	rm.set_active_tech(&"t1_sub_neg")
	for _i in range(12):
		econ.on_number_delivered(_MathValue.from_int(2), rm)

	var c := _ContractData.new()
	c.id = "custom_c1"
	c.title = "Custom Test"
	c.kind = "quota"
	c.matcher = {"matcher": "exact", "target": "9"}
	c.target_count = 10
	c.current_count = 4
	c.reward_credits = 88.0
	econ.add_contract(c)

	var rm_saved: Dictionary = rm.serialize()
	var econ_saved: Dictionary = econ.serialize()

	var rm2 := _ResearchManager.new()
	rm2.deserialize(rm_saved)
	_assert(rm2.active_tech_id == &"t1_sub_neg", "Research deserialize restores active_tech_id")
	var prog2: Array[int] = rm2.get_tech_progress(&"t1_sub_neg")
	_assert(prog2.size() == 1 and prog2[0] == 12, "Research deserialize restores partial requirement count")
	_assert(rm2.is_tech_unlocked(&"t0_basics"), "Research deserialize preserves t0_basics unlock")

	var econ2 := _EconomyManager.new()
	econ2.research_manager = rm2
	econ2.deserialize(econ_saved)
	_assert_approx(econ2.credits, econ.credits, 1e-4, "Economy deserialize restores credits")
	_assert_approx(econ2.total_earned, econ.total_earned, 1e-4, "Economy deserialize restores total_earned")
	_assert_approx(econ2.compute_bonus, 40.0, 1e-4, "Economy deserialize restores compute_bonus")
	_assert_approx(econ2.compute_used, 22.5, 1e-4, "Economy deserialize restores compute_used")
	_assert(econ2.completed_contracts_count == 4, "Economy deserialize restores completed_contracts_count")
	_assert(int(econ2.core_inventory.get("2", 0)) == 12, "Economy deserialize restores core_inventory")
	_assert(econ2.active_contracts.size() == 1 and econ2.active_contracts[0].id == "custom_c1" and econ2.active_contracts[0].current_count == 4, "Economy deserialize restores active contracts and progress")

	rm.free()
	rm2.free()
	econ.free()
	econ2.free()
