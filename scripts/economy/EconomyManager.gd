class_name EconomyManager
extends Node
## Manages Cozy Workshop economy: Coins, Delivery Hub inventory, Power budget/efficiency,
## Spot Market pricing with 60s oversupply saturation decay, Flow Streak bonus,
## guided starter & dynamic Orders, Forgiving Scrap Bin, and Auto-Sell Standing Orders.

const _ContractData := preload("res://scripts/economy/ContractData.gd")
const _ResearchManager := preload("res://scripts/research/ResearchManager.gd")

signal credits_changed(credits: float, delta: float)
signal compute_changed(used: float, capacity: float)
signal contract_updated(contract_id: String)
signal contract_completed(contract_id: String, reward: float)

const SATURATION_WINDOW_SEC: float = 60.0
const SATURATION_DECAY_PER_ITEM: float = 0.08
const SATURATION_FLOOR: float = 0.10
const ERROR_SCRAP_PAYOUT: float = 1.0
const FLOW_WINDOW_SEC: float = 6.0
const FLOW_MIN_DELIVERIES: int = 2
const FLOW_MAX_DELIVERIES: int = 12
const FLOW_MAX_BONUS: float = 0.35
const RATE_WINDOW_SEC: float = 2.0
const BASE_CONTRACT_SLOTS: int = 3

var credits: float = 100.0
var total_earned: float = 0.0
var core_inventory: Dictionary = {} # canonical_key: String -> int count
var compute_base: float = 50.0
var compute_used: float = 0.0
var compute_bonus: float = 0.0 # Building compute bonus (e.g. ComputeGenerator); research bonus is queried if research_manager is set.
var sandbox_free_mode: bool = false
var flow_streak_mult: float = 1.0

var active_contracts: Array[_ContractData] = []
var standing_orders: Array[_ContractData] = []
var completed_contracts_count: int = 0
var sim_time: float = 0.0
var research_manager: _ResearchManager = null

var _recent_deliveries: Dictionary = {} # canonical_key: String -> Array[float] timestamps
var _flow_delivery_times: Array[float] = []
var _starter_orders_seeded: bool = false
var _next_contract_seq: int = 1
var _last_emitted_used: float = -1.0
var _last_emitted_cap: float = -1.0


func _ready() -> void:
	ensure_contracts_filled()


func get_compute_capacity() -> float:
	var research_bonus: float = research_manager.get_bonus_compute() if research_manager != null else 0.0
	return maxf(1.0, compute_base + compute_bonus + research_bonus)


func get_compute_efficiency() -> float:
	var cap: float = get_compute_capacity()
	if compute_used <= cap:
		return 1.0
	return clampf(cap / compute_used, 0.2, 1.0)


func update_compute(used: float, building_bonus: float = -1.0) -> void:
	compute_used = maxf(0.0, used)
	if building_bonus >= 0.0:
		compute_bonus = building_bonus
	var cap: float = get_compute_capacity()
	if not is_equal_approx(compute_used, _last_emitted_used) or not is_equal_approx(cap, _last_emitted_cap):
		_last_emitted_used = compute_used
		_last_emitted_cap = cap
		compute_changed.emit(compute_used, cap)
		var events := _get_events()
		if events != null:
			events.compute_changed.emit(compute_used, cap)


func can_afford(cost: float) -> bool:
	if sandbox_free_mode or cost <= 0.0:
		return true
	return credits + 1e-6 >= cost


func spend_credits(cost: float) -> bool:
	if cost <= 0.0:
		return true
	if sandbox_free_mode:
		return true
	if not can_afford(cost):
		return false
	credits = maxf(0.0, credits - cost)
	_emit_credits_changed(-cost)
	return true


func add_credits(amount: float) -> void:
	if is_zero_approx(amount):
		return
	var prev: float = credits
	credits = maxf(0.0, credits + amount)
	if amount > 0.0:
		total_earned += amount
	var actual_delta: float = credits - prev
	if not is_zero_approx(actual_delta) or amount < 0.0:
		_emit_credits_changed(amount if amount < 0.0 else actual_delta)


func get_max_contract_slots() -> int:
	var bonus: int = research_manager.get_bonus_contract_slots() if research_manager != null else 0
	return BASE_CONTRACT_SLOTS + bonus


func get_saturation_multiplier(canonical_key: String) -> float:
	var stamps = _recent_deliveries.get(canonical_key, null)
	if stamps == null or not (stamps is Array):
		return 1.0
	var cutoff: float = sim_time - SATURATION_WINDOW_SEC
	var recent_count: int = 0
	for t in stamps:
		if float(t) >= cutoff:
			recent_count += 1
	return maxf(SATURATION_FLOOR, 1.0 / (1.0 + float(recent_count) * SATURATION_DECAY_PER_ITEM))


func get_flow_streak_multiplier() -> float:
	return flow_streak_mult


func get_recent_flow_count() -> int:
	return _flow_delivery_times.size()


func get_onboarding_step() -> int:
	if not _starter_orders_seeded:
		return 3 if completed_contracts_count >= 3 else 0
	var remaining_starters: int = 0
	for c in active_contracts:
		if c != null and not c.completed and c.id.begins_with("starter_"):
			remaining_starters += 1
	return clampi(3 - remaining_starters, 0, 3)


func estimate_spot_price(val, rm: _ResearchManager = null) -> float:
	if val == null:
		return 0.0
	if val.is_error():
		return ERROR_SCRAP_PAYOUT

	var effective_rm: _ResearchManager = rm if rm != null else research_manager
	var abs_v: float = absf(val.to_float())
	if is_nan(abs_v) or is_inf(abs_v):
		return ERROR_SCRAP_PAYOUT

	var log2_v: float = log(1.0 + minf(abs_v, 1e15)) / log(2.0)
	var base: float = 1.0 + 0.5 * log2_v + 1.5 * float(maxi(0, int(val.complexity)))

	var prop_mult: float = 1.0
	if val.is_prime():
		prop_mult *= 1.5
	if val.is_rational():
		prop_mult *= 1.35
	if val.is_perfect_square():
		prop_mult *= 1.25

	var market_mult: float = effective_rm.get_market_price_multiplier() if effective_rm != null else 1.0
	var sat_mult: float = get_saturation_multiplier(val.canonical_key())
	return base * prop_mult * market_mult * sat_mult * flow_streak_mult


func on_number_delivered(val, rm: _ResearchManager = null) -> Dictionary:
	var result := {
		"sold_for": 0.0,
		"contracts_progressed": [] as Array[String],
		"research_progressed": false,
	}
	if val == null:
		return result

	var effective_rm: _ResearchManager = rm if rm != null else research_manager
	var key: String = val.canonical_key()
	core_inventory[key] = int(core_inventory.get(key, 0)) + 1

	var events := _get_events()
	if events != null:
		events.number_delivered_to_core.emit(val)

	# Cozy Scrap Bin: Fizzle/Error cubes still pay +1 Coin and never punish the player.
	if val.is_error():
		add_credits(ERROR_SCRAP_PAYOUT)
		result["sold_for"] = ERROR_SCRAP_PAYOUT
		return result

	_flow_delivery_times.append(sim_time)

	var market_mult: float = effective_rm.get_market_price_multiplier() if effective_rm != null else 1.0
	var progressed_ids: Array[String] = []
	var standing_paid: float = 0.0

	# 1. Advance active contracts
	for contract in active_contracts:
		if contract == null or contract.completed:
			continue
		if not contract.matches(val):
			continue
		progressed_ids.append(contract.id)
		match contract.kind:
			"quota", "predicate":
				contract.current_count += 1
				_emit_contract_updated(contract.id)
				if contract.current_count >= contract.target_count:
					_complete_contract(contract)
			"rate":
				contract.current_count += 1
				contract.recent_delivery_times.append(sim_time)
				_emit_contract_updated(contract.id)
			"standing":
				contract.current_count += 1
				var payout: float = contract.per_item_credits * market_mult * flow_streak_mult
				add_credits(payout)
				standing_paid += payout
				_emit_contract_updated(contract.id)

	# 2. Advance standing orders (immune to oversupply saturation decay)
	for order in standing_orders:
		if order == null or order.completed:
			continue
		if not order.matches(val):
			continue
		progressed_ids.append(order.id)
		order.current_count += 1
		var payout: float = order.per_item_credits * market_mult * flow_streak_mult
		add_credits(payout)
		standing_paid += payout
		_emit_contract_updated(order.id)

	# 3. Advance active research
	var research_progressed := false
	if effective_rm != null:
		research_progressed = effective_rm.on_number_delivered(val)

	# 4. Spot Market for unmatched/overflow items
	var sold_for: float = standing_paid
	if progressed_ids.is_empty() and not research_progressed:
		var spot_price: float = estimate_spot_price(val, effective_rm)
		_record_spot_delivery(key)
		add_credits(spot_price)
		sold_for = spot_price

	result["sold_for"] = sold_for
	result["contracts_progressed"] = progressed_ids
	result["research_progressed"] = research_progressed
	return result


func tick_economy(dt: float) -> void:
	if dt <= 0.0:
		return
	sim_time += dt

	# Prune 60s saturation window
	var sat_cutoff: float = sim_time - SATURATION_WINDOW_SEC
	var empty_keys: Array[String] = []
	for k in _recent_deliveries.keys():
		var stamps: Array = _recent_deliveries[k]
		var kept: Array[float] = []
		for ts in stamps:
			if float(ts) >= sat_cutoff:
				kept.append(float(ts))
		if kept.is_empty():
			empty_keys.append(str(k))
		else:
			_recent_deliveries[k] = kept
	for ek in empty_keys:
		_recent_deliveries.erase(ek)

	# Update 6s Cozy Flow Streak multiplier (up to 1.35x bonus for steady factories)
	var flow_cutoff: float = sim_time - FLOW_WINDOW_SEC
	var kept_flow: Array[float] = []
	for ts in _flow_delivery_times:
		if float(ts) >= flow_cutoff:
			kept_flow.append(float(ts))
	_flow_delivery_times = kept_flow
	if _flow_delivery_times.size() <= FLOW_MIN_DELIVERIES:
		flow_streak_mult = 1.0
	else:
		var flow_ratio: float = clampf(
			float(_flow_delivery_times.size() - FLOW_MIN_DELIVERIES) / float(FLOW_MAX_DELIVERIES - FLOW_MIN_DELIVERIES),
			0.0,
			1.0
		)
		flow_streak_mult = 1.0 + FLOW_MAX_BONUS * flow_ratio

	# Update sustained-rate contracts
	var rate_cutoff: float = sim_time - RATE_WINDOW_SEC
	for contract in active_contracts:
		if contract == null or contract.completed or contract.kind != "rate":
			continue
		var kept_times: Array[float] = []
		for ts in contract.recent_delivery_times:
			if float(ts) >= rate_cutoff:
				kept_times.append(float(ts))
		contract.recent_delivery_times = kept_times

		var effective_window: float = clampf(sim_time - contract.window_start_time, 1.0, RATE_WINDOW_SEC)
		contract.current_rate = float(kept_times.size()) / effective_window

		if contract.current_rate + 1e-6 >= contract.target_rate:
			contract.sustain_elapsed += dt
			_emit_contract_updated(contract.id)
			if contract.sustain_elapsed + 1e-6 >= contract.sustain_seconds:
				_complete_contract(contract)
		elif contract.sustain_elapsed > 0.0:
			contract.sustain_elapsed = maxf(0.0, contract.sustain_elapsed - dt * 0.5)
			_emit_contract_updated(contract.id)

	# Remove completed contracts and auto-refill slots
	var remaining: Array[_ContractData] = []
	for contract in active_contracts:
		if contract != null and not contract.completed:
			remaining.append(contract)
	active_contracts = remaining

	ensure_contracts_filled()


func get_max_unlocked_contract_tier() -> int:
	if research_manager == null:
		return 5
	if bool(research_manager.get("sandbox_unlocked")):
		return 5
	var max_tier: int = 1
	if research_manager.is_building_unlocked(&"multiplier"):
		max_tier = 2
	if research_manager.is_building_unlocked(&"divider") or (max_tier >= 2 and research_manager.is_tech_unlocked(&"t2_conduits")):
		max_tier = 3
	if research_manager.is_building_unlocked(&"seq_generator") or research_manager.is_building_unlocked(&"power_op"):
		max_tier = 4
	if research_manager.is_tech_unlocked(&"t4_formula_3") or research_manager.is_tech_unlocked(&"t4_quantum_bus"):
		max_tier = 5
	return max_tier


func is_contract_achievable(c: _ContractData) -> bool:
	if c == null or research_manager == null:
		return true
	if bool(research_manager.get("sandbox_unlocked")):
		return true

	var has_mul: bool = research_manager.is_building_unlocked(&"multiplier")
	var has_div: bool = research_manager.is_building_unlocked(&"divider")
	var has_seq: bool = research_manager.is_building_unlocked(&"seq_generator")
	var has_pow: bool = research_manager.is_building_unlocked(&"power_op")
	var has_split: bool = research_manager.is_building_unlocked(&"splitter")
	var has_conduits2: bool = research_manager.is_tech_unlocked(&"t2_conduits")

	var m_type: String = str(c.matcher.get("matcher", "exact"))
	var min_v: int = int(c.matcher.get("min", 0))
	var tgt: String = str(c.matcher.get("target", ""))

	if m_type == "rational":
		return has_div
	if m_type == "exact" and tgt.contains("/"):
		return has_div
	if m_type == "exact" and tgt.is_valid_int():
		var iv: int = int(tgt)
		if iv >= 100:
			return has_mul and (has_pow or has_conduits2)
		if iv >= 10:
			return has_mul
	if m_type == "prime_gt":
		if min_v >= 100:
			return has_seq or (has_mul and has_pow)
		if min_v >= 50:
			return has_seq or (has_mul and has_conduits2)
		if min_v >= 10:
			return has_mul or has_seq
	if m_type == "square":
		if min_v >= 64:
			return has_pow or (has_mul and has_conduits2)
	if m_type == "int_gt" and min_v >= 50:
		return has_mul
	if c.kind == "rate":
		if c.target_rate >= 2.0:
			return has_mul and (has_split or has_conduits2)
		if c.target_rate >= 1.5:
			return has_mul or has_split
	return true


func sanitize_unachievable_contracts() -> void:
	if research_manager == null or active_contracts.is_empty():
		return
	var unlocked_cap: int = get_max_unlocked_contract_tier()
	var prog_tier: int = clampi(1 + int(completed_contracts_count / 3), 1, 5)
	var tier: int = mini(prog_tier, unlocked_cap)
	for i in range(active_contracts.size()):
		var c: _ContractData = active_contracts[i]
		if c != null and c.current_count == 0 and c.sustain_elapsed <= 0.0 and not is_contract_achievable(c):
			active_contracts[i] = _generate_achievable_contract(tier)
			_emit_contract_updated(active_contracts[i].id)


func ensure_contracts_filled() -> void:
	var target_slots: int = get_max_contract_slots()
	if not _starter_orders_seeded and not sandbox_free_mode and completed_contracts_count == 0 and active_contracts.is_empty() and _next_contract_seq == 1:
		_seed_starter_orders()

	sanitize_unachievable_contracts()

	var unlocked_cap: int = get_max_unlocked_contract_tier()
	while active_contracts.size() < target_slots:
		var prog_tier: int = clampi(1 + int(completed_contracts_count / 3), 1, 5)
		var tier: int = mini(prog_tier, unlocked_cap)
		var next_contract: _ContractData = _generate_achievable_contract(tier)
		active_contracts.append(next_contract)
		_emit_contract_updated(next_contract.id)

	if research_manager != null and research_manager.has_standing_orders() and standing_orders.is_empty():
		_populate_default_standing_orders()


func _generate_achievable_contract(max_tier: int) -> _ContractData:
	var existing_titles: Dictionary = {}
	for existing in active_contracts:
		if existing != null:
			existing_titles[existing.title] = true

	# Try requested tier first, then step down to tier 1 if needed, avoiding impossible or duplicate orders
	for try_tier in range(max_tier, 0, -1):
		for _attempt in range(4):
			var cand: _ContractData = _generate_contract(try_tier)
			if is_contract_achievable(cand) and not existing_titles.has(cand.title):
				return cand
	# Fallback: allow duplicate title if every achievable variant is already active
	for try_tier in range(max_tier, 0, -1):
		for _attempt in range(4):
			var cand2: _ContractData = _generate_contract(try_tier)
			if is_contract_achievable(cand2):
				return cand2
	return _generate_contract(1)


func add_contract(contract: _ContractData) -> void:
	if contract == null:
		return
	if contract.window_start_time <= 0.0:
		contract.window_start_time = sim_time
	active_contracts.append(contract)
	_emit_contract_updated(contract.id)


func serialize() -> Dictionary:
	var serialized_contracts: Array[Dictionary] = []
	for c in active_contracts:
		if c != null:
			serialized_contracts.append(c.to_dict())

	var serialized_standing: Array[Dictionary] = []
	for s in standing_orders:
		if s != null:
			serialized_standing.append(s.to_dict())

	return {
		"credits": credits,
		"total_earned": total_earned,
		"core_inventory": core_inventory.duplicate(true),
		"compute_base": compute_base,
		"compute_used": compute_used,
		"compute_bonus": compute_bonus,
		"sandbox_free_mode": sandbox_free_mode,
		"completed_contracts_count": completed_contracts_count,
		"sim_time": sim_time,
		"next_contract_seq": _next_contract_seq,
		"starter_orders_seeded": _starter_orders_seeded,
		"active_contracts": serialized_contracts,
		"standing_orders": serialized_standing,
	}


func deserialize(data: Dictionary) -> void:
	credits = float(data.get("credits", 100.0))
	total_earned = float(data.get("total_earned", 0.0))
	var inv = data.get("core_inventory", {})
	core_inventory = inv.duplicate(true) if inv is Dictionary else {}
	compute_base = float(data.get("compute_base", 50.0))
	compute_used = float(data.get("compute_used", 0.0))
	compute_bonus = float(data.get("compute_bonus", 0.0))
	sandbox_free_mode = bool(data.get("sandbox_free_mode", false))
	completed_contracts_count = int(data.get("completed_contracts_count", 0))
	sim_time = float(data.get("sim_time", 0.0))
	_next_contract_seq = maxi(1, int(data.get("next_contract_seq", 1)))
	_recent_deliveries.clear()
	_flow_delivery_times.clear()
	flow_streak_mult = 1.0

	active_contracts.clear()
	var saved_contracts = data.get("active_contracts", [])
	if saved_contracts is Array:
		for entry in saved_contracts:
			if entry is Dictionary:
				active_contracts.append(_ContractData.from_dict(entry))

	standing_orders.clear()
	var saved_standing = data.get("standing_orders", [])
	if saved_standing is Array:
		for entry in saved_standing:
			if entry is Dictionary:
				standing_orders.append(_ContractData.from_dict(entry))

	_starter_orders_seeded = bool(data.get("starter_orders_seeded", not active_contracts.is_empty() or completed_contracts_count > 0 or _next_contract_seq > 1))
	_last_emitted_used = -1.0
	_last_emitted_cap = -1.0
	if research_manager != null:
		sanitize_unachievable_contracts()


func _record_spot_delivery(canonical_key: String) -> void:
	if not _recent_deliveries.has(canonical_key):
		_recent_deliveries[canonical_key] = [] as Array[float]
	var stamps: Array = _recent_deliveries[canonical_key]
	stamps.append(sim_time)


func _complete_contract(contract: _ContractData) -> void:
	if contract.completed:
		return
	contract.completed = true
	completed_contracts_count += 1
	add_credits(contract.reward_credits)
	contract_completed.emit(contract.id, contract.reward_credits)
	var events := _get_events()
	if events != null:
		events.contract_completed.emit(contract.id, contract.reward_credits)
		if contract.id.begins_with("starter_"):
			events.onboarding_step_changed.emit(get_onboarding_step())
		if events.has_method("post_notification"):
			var label: String = contract.title if not contract.title.is_empty() else contract.id
			events.post_notification("Order Complete: %s (+◉ %.0f)" % [label, contract.reward_credits], "success")


func _seed_starter_orders() -> void:
	_starter_orders_seeded = true

	var o1 := _ContractData.new()
	o1.id = "starter_1"
	o1.title = "Warm-Up: Ship 2s"
	o1.description = "Connect Number Taps into an Adder to deliver 8× 2 to the Delivery Hub."
	o1.kind = "quota"
	o1.tier = 1
	o1.matcher = {"matcher": "exact", "target": "2"}
	o1.target_count = 8
	o1.reward_credits = 35.0
	o1.window_start_time = sim_time
	active_contracts.append(o1)
	_emit_contract_updated(o1.id)

	var o2 := _ContractData.new()
	o2.id = "starter_2"
	o2.title = "Double Trouble: Ship 4s"
	o2.description = "Combine 2s or unlock Multiplier in ★ Upgrades to ship 12× 4."
	o2.kind = "quota"
	o2.tier = 1
	o2.matcher = {"matcher": "exact", "target": "4"}
	o2.target_count = 12
	o2.reward_credits = 55.0
	o2.window_start_time = sim_time
	active_contracts.append(o2)
	_emit_contract_updated(o2.id)

	var o3 := _ContractData.new()
	o3.id = "starter_3"
	o3.title = "Tidy Mix: Ship 6s"
	o3.description = "Deliver 15× 6 — wrong numbers still pay 1 Coin in the Scrap Bin!"
	o3.kind = "quota"
	o3.tier = 1
	o3.matcher = {"matcher": "exact", "target": "6"}
	o3.target_count = 15
	o3.reward_credits = 75.0
	o3.window_start_time = sim_time
	active_contracts.append(o3)
	_emit_contract_updated(o3.id)

	var events := _get_events()
	if events != null:
		events.onboarding_step_changed.emit(0)


func _populate_default_standing_orders() -> void:
	var s1 := _ContractData.new()
	s1.id = "standing_primes"
	s1.title = "Auto-Sell: Unbreakable Gems (> 10)"
	s1.description = "Always-open market buying unbreakable numbers bigger than 10 at steady Coin prices."
	s1.kind = "standing"
	s1.tier = 3
	s1.matcher = {"matcher": "prime_gt", "min": 10}
	s1.per_item_credits = 12.0
	standing_orders.append(s1)

	var s2 := _ContractData.new()
	s2.id = "standing_fractions"
	s2.title = "Auto-Sell: Any Fraction"
	s2.description = "Always-open market buying exact sliced fractions at steady Coin prices."
	s2.kind = "standing"
	s2.tier = 3
	s2.matcher = {"matcher": "rational"}
	s2.per_item_credits = 9.0
	standing_orders.append(s2)


func _generate_contract(tier: int) -> _ContractData:
	var seq: int = _next_contract_seq
	_next_contract_seq += 1

	var c := _ContractData.new()
	c.id = "contract_t%d_%d" % [tier, seq]
	c.tier = tier
	c.window_start_time = sim_time

	var variant: int = (seq - 1) % 4
	match tier:
		1:
			var targets: Array[String] = ["2", "3", "4", "6"]
			var titles: Array[String] = [
				"Workshop Order: 2s",
				"Triple Treat: 3s",
				"Square Batch: 4s",
				"Six-Pack Order: 6s",
			]
			var descs: Array[String] = [
				"Combine Number Taps to deliver 15 × 2 to the Delivery Hub.",
				"Mix and ship 20 × 3 to keep your belts humming.",
				"Bundle up 25 × 4 for a cozy Coin bonus.",
				"Deliver 30 × 6 — a tidy workshop favorite.",
			]
			var tgt: String = targets[variant]
			c.kind = "quota"
			c.matcher = {"matcher": "exact", "target": tgt}
			c.target_count = 15 + variant * 5
			c.reward_credits = 45.0 + float(variant) * 15.0
			c.title = titles[variant]
			c.description = descs[variant]
		2:
			if variant == 0:
				c.kind = "quota"
				c.matcher = {"matcher": "exact", "target": "12"}
				c.target_count = 30
				c.reward_credits = 150.0
				c.title = "Dozen Box: 12s"
				c.description = "Craft and deliver 30 × 12 for the town bakery."
			elif variant == 1:
				c.kind = "predicate"
				c.matcher = {"matcher": "even", "min": 4}
				c.target_count = 35
				c.reward_credits = 160.0
				c.title = "Even Flow (> 4)"
				c.description = "Deliver 35 even numbers bigger than 4 (6, 8, 10…)."
			elif variant == 2:
				c.kind = "rate"
				c.matcher = {"matcher": "exact", "target": "8"}
				c.target_rate = 1.5
				c.sustain_seconds = 10.0
				c.reward_credits = 190.0
				c.title = "Steady Flow: 8"
				c.description = "Keep at least 1.5/s of 8 flowing into the Delivery Hub for 10s."
			else:
				c.kind = "predicate"
				c.matcher = {"matcher": "square", "min": 1}
				c.target_count = 25
				c.reward_credits = 180.0
				c.title = "Tidy Squares (> 1)"
				c.description = "Deliver 25 square numbers bigger than 1 (4, 9, 16, 25…)."
		3:
			if variant == 0:
				c.kind = "predicate"
				c.matcher = {"matcher": "prime_gt", "min": 10}
				c.target_count = 30
				c.reward_credits = 360.0
				c.title = "Unbreakable Gems (> 10)"
				c.description = "Deliver 30 unbreakable numbers bigger than 10 (11, 13, 17…)."
			elif variant == 1:
				c.kind = "predicate"
				c.matcher = {"matcher": "rational"}
				c.target_count = 40
				c.reward_credits = 340.0
				c.title = "Sweet Slices: Exact Fractions"
				c.description = "Slice and deliver 40 exact fractions (like 1/2 or 3/4)."
			elif variant == 2:
				c.kind = "rate"
				c.matcher = {"matcher": "exact", "target": "24"}
				c.target_rate = 2.0
				c.sustain_seconds = 12.0
				c.reward_credits = 420.0
				c.title = "Steady Flow: 24"
				c.description = "Keep at least 2.0/s of 24 flowing steadily for 12s."
			else:
				c.kind = "quota"
				c.matcher = {"matcher": "exact", "target": "3/4"}
				c.target_count = 35
				c.reward_credits = 380.0
				c.title = "Quarter-Pie Order: 3/4"
				c.description = "Deliver 35 × 3/4 as exact sliced fractions."
		4:
			if variant == 0:
				c.kind = "predicate"
				c.matcher = {"matcher": "prime_gt", "min": 50}
				c.target_count = 40
				c.reward_credits = 780.0
				c.title = "Rare Gems (> 50)"
				c.description = "Deliver 40 unbreakable numbers bigger than 50."
			elif variant == 1:
				c.kind = "quota"
				c.matcher = {"matcher": "exact", "target": "144"}
				c.target_count = 50
				c.reward_credits = 720.0
				c.title = "Grand Dozen: 144"
				c.description = "Craft and deliver 50 × 144 (12 × 12) for the big market."
			elif variant == 2:
				c.kind = "rate"
				c.matcher = {"matcher": "prime_gt", "min": 10}
				c.target_rate = 2.5
				c.sustain_seconds = 15.0
				c.reward_credits = 900.0
				c.title = "Gem Rush (> 10)"
				c.description = "Keep at least 2.5/s of unbreakable numbers bigger than 10 flowing for 15s."
			else:
				c.kind = "predicate"
				c.matcher = {"matcher": "int_gt", "min": 100}
				c.target_count = 60
				c.reward_credits = 680.0
				c.title = "Big Haul (> 100)"
				c.description = "Deliver 60 whole numbers bigger than 100."
		_:
			if variant == 0:
				c.kind = "predicate"
				c.matcher = {"matcher": "prime_gt", "min": 100}
				c.target_count = 60
				c.reward_credits = 1500.0
				c.title = "Vault Gems (> 100)"
				c.description = "Deliver 60 unbreakable numbers bigger than 100 for vault keys."
			elif variant == 1:
				c.kind = "rate"
				c.matcher = {"matcher": "rational"}
				c.target_rate = 4.0
				c.sustain_seconds = 15.0
				c.reward_credits = 1600.0
				c.title = "Slice Express"
				c.description = "Keep at least 4.0/s of exact fractions flowing for 15s."
			elif variant == 2:
				c.kind = "predicate"
				c.matcher = {"matcher": "square", "min": 64}
				c.target_count = 50
				c.reward_credits = 1400.0
				c.title = "Giant Squares (> 64)"
				c.description = "Deliver 50 square numbers bigger than 64 (81, 100, 121…)."
			else:
				c.kind = "quota"
				c.matcher = {"matcher": "exact", "target": "256"}
				c.target_count = 80
				c.reward_credits = 1350.0
				c.title = "Power Pack: 256"
				c.description = "Deliver 80 × 256 at full workshop speed."

	return c


func _emit_credits_changed(delta: float) -> void:
	credits_changed.emit(credits, delta)
	var events := _get_events()
	if events != null:
		events.credits_changed.emit(credits, delta)


func _emit_contract_updated(contract_id: String) -> void:
	contract_updated.emit(contract_id)
	var events := _get_events()
	if events != null:
		events.contract_updated.emit(contract_id)


func _get_events() -> Node:
	if not is_inside_tree():
		return null
	var tree := get_tree()
	if tree != null and tree.root != null:
		return tree.root.get_node_or_null("GameEvents")
	return null
