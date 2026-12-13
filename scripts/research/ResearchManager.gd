class_name ResearchManager
extends Node
## Manages the data-driven tech DAG, automatic parallel delivery progress,
## building/digit/operator unlocks, and global tycoon modifiers.

const _TechNode := preload("res://scripts/research/TechNode.gd")

signal research_progress_changed(tech_id: StringName)
signal tech_unlocked(tech_id: StringName)
signal active_tech_changed(tech_id: StringName)

var tech_nodes: Dictionary = {} # StringName -> TechNode
var tech_order: Array[StringName] = []
var unlocked_techs: Dictionary = {} # StringName -> bool
var active_tech_id: StringName = &""
var progress: Dictionary = {} # StringName -> Array[int]
var sandbox_unlocked: bool = false


func _init() -> void:
	load_tech_tree(build_default_tech_tree())


func _ready() -> void:
	var registry := _get_registry()
	if registry != null and registry.has_method("get_all_techs"):
		var reg_techs: Array = registry.get_all_techs()
		if not reg_techs.is_empty():
			var typed: Array[_TechNode] = []
			for t in reg_techs:
				if t is _TechNode:
					typed.append(t)
			if not typed.is_empty():
				load_tech_tree(typed)


func load_tech_tree(nodes: Array[_TechNode]) -> void:
	tech_nodes.clear()
	tech_order.clear()
	unlocked_techs.clear()
	progress.clear()
	active_tech_id = &""
	sandbox_unlocked = false

	for node in nodes:
		if node == null or node.id == &"":
			continue
		tech_nodes[node.id] = node
		tech_order.append(node.id)
		var counts: Array[int] = []
		counts.resize(node.number_requirements.size())
		counts.fill(0)
		progress[node.id] = counts

		# Tier 0 free starting nodes unlock automatically.
		if node.tier == 0 and node.prerequisites.is_empty() and node.credit_cost <= 0.0 and node.number_requirements.is_empty():
			unlocked_techs[node.id] = true


func get_tech(tech_id: StringName) -> _TechNode:
	return tech_nodes.get(tech_id, null)


func get_all_techs() -> Array[_TechNode]:
	var result: Array[_TechNode] = []
	for tid in tech_order:
		var node: _TechNode = tech_nodes.get(tid, null)
		if node != null:
			result.append(node)
	return result


func is_tech_unlocked(tech_id: StringName) -> bool:
	return bool(unlocked_techs.get(tech_id, false))


func can_start_tech(tech_id: StringName) -> bool:
	if is_tech_unlocked(tech_id):
		return false
	var node: _TechNode = tech_nodes.get(tech_id, null)
	if node == null:
		return false
	for prereq in node.prerequisites:
		if not is_tech_unlocked(prereq):
			return false
	return true


func set_active_tech(tech_id: StringName) -> bool:
	# Harmless compatibility helper: progress advances automatically in parallel
	# for all available upgrades without needing manual tracking.
	if tech_id == &"":
		active_tech_id = &""
		active_tech_changed.emit(&"")
		return true
	if not can_start_tech(tech_id):
		return false
	active_tech_id = tech_id
	active_tech_changed.emit(tech_id)
	return true


func get_tech_progress_ratio(tech_id: StringName) -> float:
	var node: _TechNode = tech_nodes.get(tech_id, null)
	if node == null:
		return 0.0
	if is_tech_unlocked(tech_id):
		return 1.0
	if node.number_requirements.is_empty():
		return 1.0
	var counts: Array = progress.get(tech_id, [])
	var total_needed: int = 0
	var total_have: int = 0
	for i in range(node.number_requirements.size()):
		var req: Dictionary = node.number_requirements[i]
		var needed: int = maxi(0, int(req.get("count", 0)))
		var have: int = clampi(int(counts[i]) if i < counts.size() else 0, 0, needed)
		total_needed += needed
		total_have += have
	if total_needed <= 0:
		return 1.0
	return clampf(float(total_have) / float(total_needed), 0.0, 1.0)


func get_ready_techs(economy_manager = null) -> Array[_TechNode]:
	var ready: Array[_TechNode] = []
	for tid in tech_order:
		if can_complete_tech(tid, economy_manager):
			var node: _TechNode = tech_nodes.get(tid, null)
			if node != null:
				ready.append(node)
	return ready


func get_best_summary_tech(economy_manager = null) -> _TechNode:
	var ready := get_ready_techs(economy_manager)
	if not ready.is_empty():
		return ready[0]
	var best_node: _TechNode = null
	var best_ratio: float = -1.0
	for tid in tech_order:
		if not can_start_tech(tid):
			continue
		var node: _TechNode = tech_nodes.get(tid, null)
		if node == null:
			continue
		var ratio := get_tech_progress_ratio(tid)
		if ratio > best_ratio:
			best_ratio = ratio
			best_node = node
	return best_node


func get_tech_progress(tech_id: StringName) -> Array[int]:
	var existing = progress.get(tech_id, null)
	if existing is Array:
		var typed: Array[int] = []
		for v in existing:
			typed.append(int(v))
		return typed
	return []


func are_number_requirements_met(tech_id: StringName) -> bool:
	var node: _TechNode = tech_nodes.get(tech_id, null)
	if node == null:
		return false
	if node.number_requirements.is_empty():
		return true
	var counts: Array = progress.get(tech_id, [])
	for i in range(node.number_requirements.size()):
		var req: Dictionary = node.number_requirements[i]
		var required_count: int = int(req.get("count", 0))
		var have_count: int = int(counts[i]) if i < counts.size() else 0
		if have_count < required_count:
			return false
	return true


func can_complete_tech(tech_id: StringName, economy_manager = null) -> bool:
	if not can_start_tech(tech_id):
		return false
	if not are_number_requirements_met(tech_id):
		return false
	var node: _TechNode = tech_nodes.get(tech_id, null)
	if node == null:
		return false
	if economy_manager != null and node.credit_cost > 0.0:
		return economy_manager.can_afford(node.credit_cost)
	return true


func on_number_delivered(val) -> bool:
	if val == null:
		return false

	var events := _get_events()
	var any_progressed := false

	for tid in tech_order:
		if is_tech_unlocked(tid) or not can_start_tech(tid):
			continue
		var node: _TechNode = tech_nodes.get(tid, null)
		if node == null or node.number_requirements.is_empty():
			continue

		var counts: Array = progress.get(tid, [])
		if counts.size() < node.number_requirements.size():
			var resized: Array[int] = []
			resized.resize(node.number_requirements.size())
			for i in range(node.number_requirements.size()):
				resized[i] = int(counts[i]) if i < counts.size() else 0
			counts = resized
			progress[tid] = counts

		var node_progressed := false
		for i in range(node.number_requirements.size()):
			var req: Dictionary = node.number_requirements[i]
			var needed: int = int(req.get("count", 0))
			if int(counts[i]) >= needed:
				continue
			if _TechNode.matches_requirement(req, val):
				counts[i] = int(counts[i]) + 1
				node_progressed = true

		if node_progressed:
			any_progressed = true
			research_progress_changed.emit(tid)
			if events != null:
				events.research_progress_changed.emit(tid)

	return any_progressed


func try_complete_tech(tech_id: StringName, economy_manager = null) -> bool:
	if not can_complete_tech(tech_id, economy_manager):
		return false
	var node: _TechNode = tech_nodes.get(tech_id, null)
	if node == null:
		return false
	if economy_manager != null and node.credit_cost > 0.0:
		if not economy_manager.spend_credits(node.credit_cost):
			return false

	unlocked_techs[tech_id] = true
	if active_tech_id == tech_id:
		active_tech_id = &""
		active_tech_changed.emit(&"")

	tech_unlocked.emit(tech_id)
	var events := _get_events()
	if events != null:
		events.tech_unlocked.emit(tech_id)
	return true


func unlock_all_for_sandbox() -> void:
	sandbox_unlocked = true
	var events := _get_events()
	for tid in tech_order:
		var node: _TechNode = tech_nodes.get(tid, null)
		if node == null:
			continue
		var counts: Array[int] = []
		for req in node.number_requirements:
			counts.append(int(req.get("count", 0)))
		progress[tid] = counts
		if not is_tech_unlocked(tid):
			unlocked_techs[tid] = true
			tech_unlocked.emit(tid)
			if events != null:
				events.tech_unlocked.emit(tid)
	if active_tech_id != &"":
		active_tech_id = &""
		active_tech_changed.emit(&"")


func is_building_unlocked(def_id: StringName) -> bool:
	if sandbox_unlocked:
		return true
	for tid in unlocked_techs.keys():
		if not bool(unlocked_techs[tid]):
			continue
		var node: _TechNode = tech_nodes.get(tid, null)
		if node != null and node.unlocks_buildings.has(def_id):
			return true
	return false


func is_digit_unlocked(digit: int) -> bool:
	if sandbox_unlocked:
		return true
	for tid in unlocked_techs.keys():
		if not bool(unlocked_techs[tid]):
			continue
		var node: _TechNode = tech_nodes.get(tid, null)
		if node != null and node.unlocks_digits.has(digit):
			return true
	return false


func get_unlocked_digits() -> Array[int]:
	var seen: Dictionary = {}
	var result: Array[int] = []
	for tid in tech_order:
		if not sandbox_unlocked and not is_tech_unlocked(tid):
			continue
		var node: _TechNode = tech_nodes.get(tid, null)
		if node == null:
			continue
		for d in node.unlocks_digits:
			if not seen.has(d):
				seen[d] = true
				result.append(d)
	result.sort()
	return result


func get_unlocked_formula_ops() -> Array[StringName]:
	var seen: Dictionary = {}
	var result: Array[StringName] = []
	for tid in tech_order:
		if not sandbox_unlocked and not is_tech_unlocked(tid):
			continue
		var node: _TechNode = tech_nodes.get(tid, null)
		if node == null:
			continue
		for op in node.unlocks_formula_ops:
			if not seen.has(op):
				seen[op] = true
				result.append(op)
	return result


func get_wire_speed_multiplier() -> float:
	var mult: float = 1.0
	for tid in tech_order:
		if not is_tech_unlocked(tid):
			continue
		var node: _TechNode = tech_nodes.get(tid, null)
		if node != null and node.global_modifiers.has("wire_speed_mult"):
			mult *= float(node.global_modifiers["wire_speed_mult"])
	return mult


func get_formula_complexity_cap() -> int:
	var cap: int = 0
	for tid in tech_order:
		if not is_tech_unlocked(tid):
			continue
		var node: _TechNode = tech_nodes.get(tid, null)
		if node != null and node.global_modifiers.has("formula_complexity_cap"):
			cap = maxi(cap, int(node.global_modifiers["formula_complexity_cap"]))
	return cap


func get_bonus_contract_slots() -> int:
	var bonus: int = 0
	for tid in tech_order:
		if not is_tech_unlocked(tid):
			continue
		var node: _TechNode = tech_nodes.get(tid, null)
		if node != null and node.global_modifiers.has("contract_slots"):
			bonus += int(node.global_modifiers["contract_slots"])
	return bonus


func get_market_price_multiplier() -> float:
	var mult: float = 1.0
	for tid in tech_order:
		if not is_tech_unlocked(tid):
			continue
		var node: _TechNode = tech_nodes.get(tid, null)
		if node != null and node.global_modifiers.has("market_price_mult"):
			mult *= float(node.global_modifiers["market_price_mult"])
	return mult


func has_standing_orders() -> bool:
	for tid in tech_order:
		if not is_tech_unlocked(tid):
			continue
		var node: _TechNode = tech_nodes.get(tid, null)
		if node != null and bool(node.global_modifiers.get("standing_orders", false)):
			return true
	return false


func get_bonus_compute() -> float:
	var bonus: float = 0.0
	for tid in tech_order:
		if not is_tech_unlocked(tid):
			continue
		var node: _TechNode = tech_nodes.get(tid, null)
		if node != null and node.global_modifiers.has("compute_bonus"):
			bonus += float(node.global_modifiers["compute_bonus"])
	return bonus


func serialize() -> Dictionary:
	var unlocked_list: Array[String] = []
	for tid in tech_order:
		if is_tech_unlocked(tid):
			unlocked_list.append(String(tid))

	var serialized_progress: Dictionary = {}
	for tid in tech_order:
		var counts: Array = progress.get(tid, [])
		var copy: Array[int] = []
		for c in counts:
			copy.append(int(c))
		serialized_progress[String(tid)] = copy

	return {
		"unlocked_techs": unlocked_list,
		"active_tech_id": String(active_tech_id),
		"progress": serialized_progress,
		"sandbox_unlocked": sandbox_unlocked,
	}


func deserialize(data: Dictionary) -> void:
	unlocked_techs.clear()
	sandbox_unlocked = bool(data.get("sandbox_unlocked", false))

	var unlocked_list = data.get("unlocked_techs", [])
	if unlocked_list is Array:
		for tid_str in unlocked_list:
			var tid := StringName(str(tid_str))
			if tech_nodes.has(tid):
				unlocked_techs[tid] = true

	# Ensure free T0 nodes stay unlocked even if save was partial.
	for tid in tech_order:
		var node: _TechNode = tech_nodes[tid]
		if node.tier == 0 and node.prerequisites.is_empty() and node.credit_cost <= 0.0 and node.number_requirements.is_empty():
			unlocked_techs[tid] = true

	var raw_progress = data.get("progress", {})
	for tid in tech_order:
		var node: _TechNode = tech_nodes[tid]
		var counts: Array[int] = []
		counts.resize(node.number_requirements.size())
		counts.fill(0)
		if raw_progress is Dictionary and raw_progress.has(String(tid)):
			var saved_arr = raw_progress[String(tid)]
			if saved_arr is Array:
				for i in range(mini(counts.size(), saved_arr.size())):
					counts[i] = maxi(0, int(saved_arr[i]))
		progress[tid] = counts

	var saved_active := StringName(str(data.get("active_tech_id", "")))
	if saved_active != &"" and can_start_tech(saved_active):
		active_tech_id = saved_active
	else:
		active_tech_id = &""


func _get_events() -> Node:
	if not is_inside_tree():
		return null
	var tree := get_tree()
	if tree != null and tree.root != null:
		return tree.root.get_node_or_null("GameEvents")
	return null


func _get_registry() -> Node:
	if not is_inside_tree():
		return null
	var tree := get_tree()
	if tree != null and tree.root != null:
		return tree.root.get_node_or_null("GameRegistry")
	return null


static func _make_tech(
	p_id: StringName,
	p_title: String,
	p_desc: String,
	p_tier: int,
	p_pos: Vector2,
	p_prereqs: Array[StringName],
	p_credits: float,
	p_reqs: Array[Dictionary],
	p_buildings: Array[StringName],
	p_ops: Array[StringName],
	p_digits: Array[int],
	p_mods: Dictionary = {}
) -> _TechNode:
	var t := _TechNode.new()
	t.id = p_id
	t.title = p_title
	t.description = p_desc
	t.tier = p_tier
	t.grid_pos = p_pos
	t.prerequisites = p_prereqs
	t.credit_cost = p_credits
	t.number_requirements = p_reqs
	t.unlocks_buildings = p_buildings
	t.unlocks_formula_ops = p_ops
	t.unlocks_digits = p_digits
	t.global_modifiers = p_mods
	return t


static func build_default_tech_tree() -> Array[_TechNode]:
	var nodes: Array[_TechNode] = []

	# Tier 0 (Stage 1)
	nodes.append(_make_tech(
		&"t0_basics",
		"First Workshop",
		"Start with the Delivery Hub, Miners, Adders, and Basic Belts.",
		0, Vector2(0, 1),
		[], 0.0, [],
		[&"mine_1", &"adder", &"core", &"wire_mk1"],
		[&"+"],
		[1],
		{}
	))

	# Tier 1 (Stage 1)
	nodes.append(_make_tech(
		&"t1_sub_neg",
		"Below Zero",
		"Unlock Subtractors, Sign Flippers, and 0 & 2 Miner settings to explore numbers below zero.",
		1, Vector2(1, 0),
		[&"t0_basics"], 150.0,
		[{"matcher": "exact", "target": "2", "count": 100, "label": "Value 2"}],
		[&"subtractor", &"negator"],
		[&"-"],
		[0, 2],
		{}
	))
	nodes.append(_make_tech(
		&"t1_multiply",
		"Fast Scaling",
		"Unlock Multipliers and the 3 Miner setting to bundle big numbers in a flash.",
		1, Vector2(1, 1),
		[&"t0_basics"], 220.0,
		[{"matcher": "exact", "target": "4", "count": 120, "label": "Value 4"}],
		[&"multiplier"],
		[&"*"],
		[3],
		{}
	))
	nodes.append(_make_tech(
		&"t1_logistics",
		"Belt Tricks",
		"Organize busy floors with Belt Splitters, Belt Mergers, and Belt Overpasses.",
		1, Vector2(1, 2),
		[&"t0_basics"], 200.0,
		[{"matcher": "exact", "target": "3", "count": 100, "label": "Value 3"}],
		[&"splitter", &"merger", &"crossing"],
		[],
		[],
		{}
	))

	# Tier 2 (Stage 2–3)
	nodes.append(_make_tech(
		&"t2_division",
		"Slices & Leftovers",
		"Unlock Dividers and Leftover Boxes to craft exact slices and clock wrap-arounds.",
		2, Vector2(2, 0),
		[&"t1_sub_neg", &"t1_multiply"], 450.0,
		[{"matcher": "exact", "target": "12", "count": 150, "label": "Value 12"}],
		[&"divider", &"modulo"],
		[&"/", &"%"],
		[],
		{}
	))
	nodes.append(_make_tech(
		&"t2_logic",
		"Smart Sorting",
		"Route numbers by rules with Smart Sorters and stash extras in Storage Bins.",
		2, Vector2(2, 1),
		[&"t1_sub_neg", &"t1_logistics"], 500.0,
		[{"matcher": "exact", "target": "7", "count": 120, "label": "Value 7"}],
		[&"filter", &"buffer"],
		[&"==", &"!=", &"<", &"<=", &">", &">="],
		[],
		{}
	))
	nodes.append(_make_tech(
		&"t2_formula_1",
		"Mini Recipe Box",
		"Pack multi-step chains into a neat Mini Recipe Box with easy fill-in cards.",
		2, Vector2(2, 2),
		[&"t1_multiply", &"t1_logistics"], 650.0,
		[{"matcher": "exact", "target": "15", "count": 180, "label": "Value 15"}],
		[&"formula_mk1"],
		[],
		[],
		{"formula_complexity_cap": 6}
	))
	nodes.append(_make_tech(
		&"t2_conduits",
		"Speedy Belts",
		"Unlock Fast Belts, digits 4-9, +25% belt speed, and +30 Power.",
		2, Vector2(2, 3),
		[&"t1_logistics"], 600.0,
		[{"matcher": "exact", "target": "6", "count": 200, "label": "Value 6"}],
		[&"wire_mk2"],
		[],
		[4, 5, 6, 7, 8, 9],
		{"wire_speed_mult": 1.25, "compute_bonus": 30.0}
	))

	# Tier 3 (Stage 3–4)
	nodes.append(_make_tech(
		&"t3_sequences",
		"Pattern Factory",
		"Unlock the Pattern Maker (counting, evens, unbreakables, spirals) and the -1 Miner setting.",
		3, Vector2(3, 0),
		[&"t2_logic"], 1100.0,
		[{"matcher": "prime_gt", "min": 10, "count": 120, "label": "Unbreakable > 10"}],
		[&"seq_generator"],
		[],
		[-1],
		{}
	))
	nodes.append(_make_tech(
		&"t3_powers",
		"Big Boosts",
		"Unlock Growth Boosters, Un-Squarers, Common Fit cutters, and extra recipe blocks.",
		3, Vector2(3, 1),
		[&"t2_division"], 1300.0,
		[{"matcher": "exact", "target": "64", "count": 200, "label": "Value 64"}],
		[&"power_op", &"root_op", &"gcd_op"],
		[&"^", &"sqrt", &"abs", &"floor", &"ceil", &"round", &"min", &"max", &"gcd", &"lcm"],
		[],
		{}
	))
	nodes.append(_make_tech(
		&"t3_formula_2",
		"Pro Recipe Lab",
		"Unlock the 3-input Pro Recipe Lab with Snap Blocks, 14 recipe slots, and +50 Power.",
		3, Vector2(3, 2),
		[&"t2_division", &"t2_formula_1"], 1600.0,
		[{"matcher": "rational", "count": 150, "label": "Any Fraction"}],
		[&"formula_mk2"],
		[],
		[],
		{"formula_complexity_cap": 14, "compute_bonus": 50.0}
	))
	nodes.append(_make_tech(
		&"t3_exchange",
		"Auto-Sell Market",
		"Unlock Auto-Sell orders (steady prices!), Power Generators (+40), +1 order slot, and +25% Coins.",
		3, Vector2(3, 3),
		[&"t2_conduits"], 1800.0,
		[{"matcher": "even", "min": 4, "count": 150, "label": "Even > 4"}],
		[&"compute_gen"],
		[],
		[],
		{"standing_orders": true, "contract_slots": 1, "market_price_mult": 1.25}
	))

	# Tier 4 (Stage 4)
	nodes.append(_make_tech(
		&"t4_formula_3",
		"Master Studio",
		"Unlock the 4-input Master Studio with waves, curves, If/Else blocks, 30 slots, and +100 Power.",
		4, Vector2(4, 0),
		[&"t3_powers", &"t3_formula_2"], 3200.0,
		[{"matcher": "prime_gt", "min": 50, "count": 250, "label": "Unbreakable > 50"}],
		[&"formula_mk3"],
		[&"log", &"ln", &"exp", &"sin", &"cos", &"pow", &"if", &"pi", &"e"],
		[],
		{"formula_complexity_cap": 30, "compute_bonus": 100.0}
	))
	nodes.append(_make_tech(
		&"t4_quantum_bus",
		"Turbo Express",
		"Unlock Turbo Belts, Cloners, and +50% global belt speed across your whole workshop.",
		4, Vector2(4, 1),
		[&"t3_formula_2", &"t3_exchange"], 3800.0,
		[{"matcher": "exact", "target": "100", "count": 300, "label": "Value 100"}],
		[&"wire_mk3", &"duplicator"],
		[],
		[],
		{"wire_speed_mult": 1.5}
	))
	nodes.append(_make_tech(
		&"t4_defense",
		"Workshop Defense",
		"Unlock Number Cannons for workshops running with Defense Mode turned on.",
		4, Vector2(4, 2),
		[&"t2_logic"], 900.0,
		[{"matcher": "exact", "target": "10", "count": 150, "label": "Value 10"}],
		[&"turret"],
		[],
		[],
		{}
	))

	# Tier 5 (Stage 5 & Stage 6)
	nodes.append(_make_tech(
		&"t5_pulse_flow",
		"Pulse & Flow Mill",
		"Track live stream speed, collect running totals, and build smart memory loops.",
		5, Vector2(5, 0),
		[&"t3_sequences", &"t3_formula_2"], 4500.0,
		[{"matcher": "prime_gt", "min": 10, "count": 200, "label": "Unbreakable > 10"}],
		[&"batch_sampler", &"speed_sensor", &"flow_tank", &"memory_step"],
		[],
		[],
		{"compute_bonus": 60.0}
	))
	nodes.append(_make_tech(
		&"t6_prism_vault",
		"Prism & Vault Works",
		"Blend two belts together with 4 mix knobs and scramble vault codes!",
		5, Vector2(5, 1),
		[&"t5_pulse_flow", &"t3_powers"], 6500.0,
		[{"matcher": "exact", "target": "100", "count": 250, "label": "Value 100"}],
		[&"belt_blender", &"vault_scrambler"],
		[],
		[],
		{"compute_bonus": 80.0}
	))

	return nodes
