class_name EconomyManager
extends Node
## Manages Tycoon economy: Credits, Core inventory, Compute budget/efficiency,
## Spot Market pricing with 60s oversupply saturation decay, dynamic Contracts,
## and Standing Orders.

const _ContractData := preload("res://scripts/economy/ContractData.gd")
const _ResearchManager := preload("res://scripts/research/ResearchManager.gd")

signal credits_changed(credits: float, delta: float)
signal compute_changed(used: float, capacity: float)
signal contract_updated(contract_id: String)
signal contract_completed(contract_id: String, reward: float)

const SATURATION_WINDOW_SEC: float = 60.0
const SATURATION_DECAY_PER_ITEM: float = 0.08
const SATURATION_FLOOR: float = 0.10
const ERROR_DISPOSAL_PENALTY: float = 2.0
const RATE_WINDOW_SEC: float = 2.0
const BASE_CONTRACT_SLOTS: int = 3

var credits: float = 100.0
var total_earned: float = 0.0
var core_inventory: Dictionary = {} # canonical_key: String -> int count
var compute_base: float = 50.0
var compute_used: float = 0.0
var compute_bonus: float = 0.0 # Building compute bonus (e.g. ComputeGenerator); research bonus is queried if research_manager is set.
var sandbox_free_mode: bool = false

var active_contracts: Array[_ContractData] = []
var standing_orders: Array[_ContractData] = []
var completed_contracts_count: int = 0
var sim_time: float = 0.0
var research_manager: _ResearchManager = null

var _recent_deliveries: Dictionary = {} # canonical_key: String -> Array[float] timestamps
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


func estimate_spot_price(val, rm: _ResearchManager = null) -> float:
	if val == null:
		return 0.0
	if val.is_error():
		return -ERROR_DISPOSAL_PENALTY

	var effective_rm: _ResearchManager = rm if rm != null else research_manager
	var abs_v: float = absf(val.to_float())
	if is_nan(abs_v) or is_inf(abs_v):
		return -ERROR_DISPOSAL_PENALTY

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
	return base * prop_mult * market_mult * sat_mult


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

	# Error items incur immediate disposal penalty and never progress contracts/research.
	if val.is_error():
		add_credits(-ERROR_DISPOSAL_PENALTY)
		result["sold_for"] = -ERROR_DISPOSAL_PENALTY
		return result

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
				var payout: float = contract.per_item_credits * market_mult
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
		var payout: float = order.per_item_credits * market_mult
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


func ensure_contracts_filled() -> void:
	var target_slots: int = get_max_contract_slots()
	while active_contracts.size() < target_slots:
		var tier: int = clampi(1 + int(completed_contracts_count / 3), 1, 5)
		var next_contract: _ContractData = _generate_contract(tier)
		active_contracts.append(next_contract)
		_emit_contract_updated(next_contract.id)

	if research_manager != null and research_manager.has_standing_orders() and standing_orders.is_empty():
		_populate_default_standing_orders()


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

	_last_emitted_used = -1.0
	_last_emitted_cap = -1.0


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
		if events.has_method("post_notification"):
			var label: String = contract.title if not contract.title.is_empty() else contract.id
			events.post_notification("Commission Proved: %s (+◈ %.0f)" % [label, contract.reward_credits], "success")


func _populate_default_standing_orders() -> void:
	var s1 := _ContractData.new()
	s1.id = "standing_primes"
	s1.title = "Standing Proof: Primes (ℙ > 10)"
	s1.description = "Perpetual Proof Exchange demand for primes > 10 (immune to saturation)."
	s1.kind = "standing"
	s1.tier = 3
	s1.matcher = {"matcher": "prime_gt", "min": 10}
	s1.per_item_credits = 12.0
	standing_orders.append(s1)

	var s2 := _ContractData.new()
	s2.id = "standing_fractions"
	s2.title = "Standing Proof: Exact Fractions (ℚ)"
	s2.description = "Perpetual Proof Exchange demand for exact rational fractions (immune to saturation)."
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
				"Axiom Study: 2",
				"Triad Synthesis: 3",
				"Square Seed: 4",
				"Perfect Composite: 6",
			]
			var descs: Array[String] = [
				"Synthesize 15 × 2 from starter unity axioms.",
				"Deliver 20 × 3 to calibrate early arithmetic streams.",
				"Combine axioms to prove 25 × 4 at the Origin Nexus.",
				"Deliver 30 × 6 — the smallest perfect number.",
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
				c.title = "Composite Study: 12"
				c.description = "Synthesize 30 × 12 for the Academy's composite ledger."
			elif variant == 1:
				c.kind = "predicate"
				c.matcher = {"matcher": "even", "min": 4}
				c.target_count = 35
				c.reward_credits = 160.0
				c.title = "Parity Verification"
				c.description = "Deliver 35 even integers > 4 (6, 8, 10…) to verify parity."
			elif variant == 2:
				c.kind = "rate"
				c.matcher = {"matcher": "exact", "target": "8"}
				c.target_rate = 1.5
				c.sustain_seconds = 10.0
				c.reward_credits = 190.0
				c.title = "Sustained Flux Proof: 8"
				c.description = "Maintain ≥ 1.5/s of 8 into the Origin Nexus for 10s."
			else:
				c.kind = "predicate"
				c.matcher = {"matcher": "square", "min": 1}
				c.target_count = 25
				c.reward_credits = 180.0
				c.title = "Quadratic Lattice"
				c.description = "Deliver 25 perfect squares > 1 (4, 9, 16, 25…)."
		3:
			if variant == 0:
				c.kind = "predicate"
				c.matcher = {"matcher": "prime_gt", "min": 10}
				c.target_count = 30
				c.reward_credits = 360.0
				c.title = "Prime Census (ℙ > 10)"
				c.description = "Deliver 30 prime numbers > 10 for the prime registry."
			elif variant == 1:
				c.kind = "predicate"
				c.matcher = {"matcher": "rational"}
				c.target_count = 40
				c.reward_credits = 340.0
				c.title = "Rational Precision (ℚ)"
				c.description = "Synthesize 40 exact non-integer fractions ∈ ℚ."
			elif variant == 2:
				c.kind = "rate"
				c.matcher = {"matcher": "exact", "target": "24"}
				c.target_rate = 2.0
				c.sustain_seconds = 12.0
				c.reward_credits = 420.0
				c.title = "Sustained Flux Proof: 24"
				c.description = "Sustain ≥ 2.0/s of 4! (24) continuously for 12s."
			else:
				c.kind = "quota"
				c.matcher = {"matcher": "exact", "target": "3/4"}
				c.target_count = 35
				c.reward_credits = 380.0
				c.title = "Harmonic Ratio: 3/4"
				c.description = "Deliver 35 × 3/4 in exact rational form."
		4:
			if variant == 0:
				c.kind = "predicate"
				c.matcher = {"matcher": "prime_gt", "min": 50}
				c.target_count = 40
				c.reward_credits = 780.0
				c.title = "Deep Prime Survey (ℙ > 50)"
				c.description = "Prove 40 high-order primes > 50 for the Exchange."
			elif variant == 1:
				c.kind = "quota"
				c.matcher = {"matcher": "exact", "target": "144"}
				c.target_count = 50
				c.reward_credits = 720.0
				c.title = "Gross Square: 12²"
				c.description = "Deliver 50 × 144 (12²) to fulfill a guild commission."
			elif variant == 2:
				c.kind = "rate"
				c.matcher = {"matcher": "prime_gt", "min": 10}
				c.target_rate = 2.5
				c.sustain_seconds = 15.0
				c.reward_credits = 900.0
				c.title = "Prime Flux Proof (ℙ > 10)"
				c.description = "Sustain ≥ 2.5/s of primes > 10 for 15s."
			else:
				c.kind = "predicate"
				c.matcher = {"matcher": "int_gt", "min": 100}
				c.target_count = 60
				c.reward_credits = 680.0
				c.title = "Centurion Bound (> 100)"
				c.description = "Deliver 60 integers strictly greater than 100."
		_:
			if variant == 0:
				c.kind = "predicate"
				c.matcher = {"matcher": "prime_gt", "min": 100}
				c.target_count = 60
				c.reward_credits = 1500.0
				c.title = "Cryptographic Primes (ℙ > 100)"
				c.description = "Prove 60 primes > 100 for sovereign cipher keys."
			elif variant == 1:
				c.kind = "rate"
				c.matcher = {"matcher": "rational"}
				c.target_rate = 4.0
				c.sustain_seconds = 15.0
				c.reward_credits = 1600.0
				c.title = "Continuum Flux (ℚ)"
				c.description = "Sustain ≥ 4.0/s of exact rational fractions for 15s."
			elif variant == 2:
				c.kind = "predicate"
				c.matcher = {"matcher": "square", "min": 64}
				c.target_count = 50
				c.reward_credits = 1400.0
				c.title = "High-Order Squares (> 8²)"
				c.description = "Deliver 50 perfect squares strictly greater than 64."
			else:
				c.kind = "quota"
				c.matcher = {"matcher": "exact", "target": "256"}
				c.target_count = 80
				c.reward_credits = 1350.0
				c.title = "Binary Octave: 2⁸"
				c.description = "Fulfill 80 × 256 (2⁸) at full workshop throughput."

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
