extends Resource
class_name BuildingDefinition

@export var id: StringName = &""
@export var display_name: String = ""
@export var nerdy_name: String = ""
@export var category: String = "Operators"
@export var description: String = ""
@export var icon_path: String = ""
@export var scene_path: String = ""
@export var footprint: Vector2i = Vector2i(2, 2)
@export var rotatable: bool = true
@export var ports: Array[PortDef] = []
@export var build_cost_credits: float = 10.0
@export var refund_ratio: float = 0.75
@export var compute_draw: float = 1.0
@export var base_cycle_ticks: int = 10
@export var required_tech: StringName = &""
@export var machine_kind: StringName = &""
@export var default_config: Dictionary = {}


static func _make_def(
	p_id: StringName,
	p_name: String,
	p_cat: String,
	p_desc: String,
	p_fp: Vector2i,
	p_rot: bool,
	p_ports: Array,
	p_cost: float,
	p_compute: float,
	p_cycle: int,
	p_tech: StringName,
	p_kind: StringName,
	p_config: Dictionary = {},
	p_icon: String = "",
	p_nerdy_name: String = ""
) -> BuildingDefinition:
	var d := BuildingDefinition.new()
	d.id = p_id
	d.display_name = p_name
	d.nerdy_name = p_nerdy_name if p_nerdy_name != "" else p_name
	d.category = p_cat
	d.description = p_desc
	d.icon_path = p_icon
	d.footprint = p_fp
	d.rotatable = p_rot
	var typed_ports: Array[PortDef] = []
	for p in p_ports:
		if p is PortDef:
			typed_ports.append(p)
	d.ports = typed_ports
	d.build_cost_credits = p_cost
	d.refund_ratio = 0.75
	d.compute_draw = p_compute
	d.base_cycle_ticks = p_cycle
	d.required_tech = p_tech
	d.machine_kind = p_kind
	d.default_config = p_config.duplicate(true)
	return d


static func build_default_catalog() -> Array[BuildingDefinition]:
	var catalog: Array[BuildingDefinition] = []
	var INP := PortDef.Role.INPUT
	var OUT := PortDef.Role.OUTPUT

	# 1. Delivery Hub (4x4, 8 input ports around perimeter, not rotatable)
	var core_ports: Array[PortDef] = [
		PortDef.make(&"in_n1", INP, Vector2i(1, 0), Vector2i.UP, "", 16),
		PortDef.make(&"in_n2", INP, Vector2i(2, 0), Vector2i.UP, "", 16),
		PortDef.make(&"in_s1", INP, Vector2i(1, 3), Vector2i.DOWN, "", 16),
		PortDef.make(&"in_s2", INP, Vector2i(2, 3), Vector2i.DOWN, "", 16),
		PortDef.make(&"in_w1", INP, Vector2i(0, 1), Vector2i.LEFT, "", 16),
		PortDef.make(&"in_w2", INP, Vector2i(0, 2), Vector2i.LEFT, "", 16),
		PortDef.make(&"in_e1", INP, Vector2i(3, 1), Vector2i.RIGHT, "", 16),
		PortDef.make(&"in_e2", INP, Vector2i(3, 2), Vector2i.RIGHT, "", 16),
	]
	catalog.append(_make_def(
		&"core", "Delivery Hub", "Utility",
		"The cozy heart of your workshop. Ships orders, unlocks upgrades, and turns every number into Coins.",
		Vector2i(4, 4), false, core_ports, 0.0, 0.0, 1, &"", &"core",
		{}, "", "Origin Nexus"
	))

	# 2. Number Tap
	catalog.append(_make_def(
		&"mine_1", "Number Tap", "Sources",
		"Pours out an endless stream of any starter number you dial in.",
		Vector2i(2, 2), true, [
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 4),
		], 10.0, 1.0, 10, &"", &"source",
		{"mode": "constant", "constant_value": 1}, "", "Axiom Well"
	))

	# 3. Pattern Maker
	catalog.append(_make_def(
		&"seq_generator", "Pattern Maker", "Sources",
		"Spins out growing streams: Counters (1,2,3…), Evens (2,4,6…), Unbreakables (2,3,5…), or Spiral Steps.",
		Vector2i(2, 2), true, [
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 4),
		], 60.0, 3.0, 12, &"t3_sequences", &"source",
		{"mode": "sequence", "sequence_type": "naturals"}, "", "Series Loom"
	))

	# 4. Adder
	catalog.append(_make_def(
		&"adder", "Adder", "Operators",
		"Combines two incoming belts into one neat total: A + B.",
		Vector2i(2, 2), true, [
			PortDef.make(&"in_a", INP, Vector2i(0, 0), Vector2i.LEFT, "A", 4),
			PortDef.make(&"in_b", INP, Vector2i(0, 1), Vector2i.LEFT, "B", 4),
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 4),
		], 20.0, 1.5, 8, &"", &"operator",
		{"op": "ADD"}, "", "Sum Foundry (+)"
	))

	# 5. Subtractor
	catalog.append(_make_def(
		&"subtractor", "Subtractor", "Operators",
		"Finds the gap between two belts — can even dip below zero: A − B.",
		Vector2i(2, 2), true, [
			PortDef.make(&"in_a", INP, Vector2i(0, 0), Vector2i.LEFT, "A", 4),
			PortDef.make(&"in_b", INP, Vector2i(0, 1), Vector2i.LEFT, "B", 4),
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 4),
		], 25.0, 1.5, 8, &"t1_sub_neg", &"operator",
		{"op": "SUB"}, "", "Difference Mill (−)"
	))

	# 6. Sign Flipper
	catalog.append(_make_def(
		&"negator", "Sign Flipper", "Operators",
		"Flips every passing number to its opposite side of zero: −A.",
		Vector2i(2, 2), true, [
			PortDef.make(&"in_a", INP, Vector2i(0, 0), Vector2i.LEFT, "A", 4),
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 4),
		], 20.0, 1.0, 6, &"t1_sub_neg", &"operator",
		{"op": "NEG"}, "", "Sign Inverter (−a)"
	))

	# 7. Multiplier
	catalog.append(_make_def(
		&"multiplier", "Multiplier", "Operators",
		"Bundles A into B equal groups in one snappy step: A × B.",
		Vector2i(2, 2), true, [
			PortDef.make(&"in_a", INP, Vector2i(0, 0), Vector2i.LEFT, "A", 4),
			PortDef.make(&"in_b", INP, Vector2i(0, 1), Vector2i.LEFT, "B", 4),
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 4),
		], 35.0, 2.0, 10, &"t1_multiply", &"operator",
		{"op": "MUL"}, "", "Product Forge (×)"
	))

	# 8. Divider (Exact Slice or Packs & Leftovers Q + R)
	catalog.append(_make_def(
		&"divider", "Divider", "Operators",
		"Splits A by B into crisp Exact Slices (A/B) or whole Packs (Q) & Leftovers (R).",
		Vector2i(2, 2), true, [
			PortDef.make(&"in_a", INP, Vector2i(0, 0), Vector2i.LEFT, "A", 4),
			PortDef.make(&"in_b", INP, Vector2i(0, 1), Vector2i.LEFT, "B", 4),
			PortDef.make(&"out_q", OUT, Vector2i(1, 0), Vector2i.RIGHT, "Q", 4),
			PortDef.make(&"out_r", OUT, Vector2i(1, 1), Vector2i.RIGHT, "R", 4),
		], 50.0, 3.0, 12, &"t2_division", &"operator",
		{"op": "DIV", "div_mode": "rational"}, "", "Quotient Press (÷ / ℚ)"
	))

	# 9. Leftover Box
	catalog.append(_make_def(
		&"modulo", "Leftover Box", "Operators",
		"Wraps A around a dial of size B and outputs whatever is left over.",
		Vector2i(2, 2), true, [
			PortDef.make(&"in_a", INP, Vector2i(0, 0), Vector2i.LEFT, "A", 4),
			PortDef.make(&"in_b", INP, Vector2i(0, 1), Vector2i.LEFT, "B", 4),
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 4),
		], 45.0, 2.5, 10, &"t2_division", &"operator",
		{"op": "MOD"}, "", "Congruence Gate (mod)"
	))

	# 10. Growth Booster
	catalog.append(_make_def(
		&"power_op", "Growth Booster", "Operators",
		"Multiplies A by itself B times for supercharged growth: Aᵇ.",
		Vector2i(2, 2), true, [
			PortDef.make(&"in_a", INP, Vector2i(0, 0), Vector2i.LEFT, "A", 4),
			PortDef.make(&"in_b", INP, Vector2i(0, 1), Vector2i.LEFT, "B", 4),
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 4),
		], 80.0, 4.0, 14, &"t3_powers", &"operator",
		{"op": "POW"}, "", "Exponentiator (aᵇ)"
	))

	# 11. Un-Squarer
	catalog.append(_make_def(
		&"root_op", "Un-Squarer", "Operators",
		"Finds the side length of a square with area A — crisp and exact for perfect squares!",
		Vector2i(2, 2), true, [
			PortDef.make(&"in_a", INP, Vector2i(0, 0), Vector2i.LEFT, "A", 4),
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 4),
		], 80.0, 4.0, 14, &"t3_powers", &"operator",
		{"op": "SQRT"}, "", "Radical Extractor (√)"
	))

	# 12. Common Fit
	catalog.append(_make_def(
		&"gcd_op", "Common Fit", "Operators",
		"Finds the largest equal-sized block that fits cleanly into both A and B (e.g. 12 & 18 → 6).",
		Vector2i(2, 2), true, [
			PortDef.make(&"in_a", INP, Vector2i(0, 0), Vector2i.LEFT, "A", 4),
			PortDef.make(&"in_b", INP, Vector2i(0, 1), Vector2i.LEFT, "B", 4),
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 4),
		], 75.0, 3.5, 12, &"t3_powers", &"operator",
		{"op": "GCD"}, "", "Euclidean Sifter (gcd)"
	))

	# 13. Belt Splitter
	catalog.append(_make_def(
		&"splitter", "Belt Splitter", "Routing",
		"Splits one belt evenly or by a custom ratio across two outgoing lanes.",
		Vector2i(2, 2), true, [
			PortDef.make(&"in", INP, Vector2i(0, 0), Vector2i.LEFT, "", 4),
			PortDef.make(&"out_1", OUT, Vector2i(1, 0), Vector2i.RIGHT, "1", 4),
			PortDef.make(&"out_2", OUT, Vector2i(1, 1), Vector2i.RIGHT, "2", 4),
		], 25.0, 0.5, 2, &"t1_logistics", &"routing",
		{"route_mode": "SPLITTER", "ratio_a": 1, "ratio_b": 1}, "", "Bifurcator"
	))

	# 14. Belt Merger
	catalog.append(_make_def(
		&"merger", "Belt Merger", "Routing",
		"Zips two incoming belts smoothly into a single outgoing lane.",
		Vector2i(2, 2), true, [
			PortDef.make(&"in_1", INP, Vector2i(0, 0), Vector2i.LEFT, "1", 4),
			PortDef.make(&"in_2", INP, Vector2i(0, 1), Vector2i.LEFT, "2", 4),
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 4),
		], 25.0, 0.5, 2, &"t1_logistics", &"routing",
		{"route_mode": "MERGER"}, "", "Confluence Node"
	))

	# 15. Smart Sorter
	catalog.append(_make_def(
		&"filter", "Smart Sorter", "Routing",
		"Checks each passing number and sends matches out ✓ (Yes) and others out ✕ (No).",
		Vector2i(2, 2), true, [
			PortDef.make(&"in", INP, Vector2i(0, 0), Vector2i.LEFT, "", 4),
			PortDef.make(&"out_true", OUT, Vector2i(1, 0), Vector2i.RIGHT, "T", 4),
			PortDef.make(&"out_false", OUT, Vector2i(1, 1), Vector2i.RIGHT, "F", 4),
		], 40.0, 1.5, 4, &"t2_logic", &"routing",
		{"route_mode": "FILTER", "predicate": ">", "compare_value": "0"}, "", "Predicate Sieve"
	))

	# 16. Storage Bin
	catalog.append(_make_def(
		&"buffer", "Storage Bin", "Routing",
		"Holds up to 32 numbers to smooth out rushes and keep busy belts in sync.",
		Vector2i(2, 2), true, [
			PortDef.make(&"in", INP, Vector2i(0, 0), Vector2i.LEFT, "", 32),
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 32),
		], 30.0, 0.5, 2, &"t2_logic", &"routing",
		{"route_mode": "BUFFER"}, "", "Accumulator Vault"
	))

	# 17. Cloner
	catalog.append(_make_def(
		&"duplicator", "Cloner", "Routing",
		"Copies every arriving number onto two identical belts (uses extra workshop Power).",
		Vector2i(2, 2), true, [
			PortDef.make(&"in", INP, Vector2i(0, 0), Vector2i.LEFT, "", 4),
			PortDef.make(&"out_1", OUT, Vector2i(1, 0), Vector2i.RIGHT, "1", 4),
			PortDef.make(&"out_2", OUT, Vector2i(1, 1), Vector2i.RIGHT, "2", 4),
		], 200.0, 12.0, 8, &"t4_quantum_bus", &"routing",
		{"route_mode": "DUPLICATOR"}, "", "Identity Mirror"
	))

	# 18. Mini Recipe Box (3x3, inputs a/b, max complexity 6)
	catalog.append(_make_def(
		&"formula_mk1", "Mini Recipe Box", "Formulas",
		"Packs a quick 2-belt recipe into one tidy machine using Easy Cards, Snap Blocks, or custom typing.",
		Vector2i(3, 3), true, [
			PortDef.make(&"in_a", INP, Vector2i(0, 0), Vector2i.LEFT, "A", 4),
			PortDef.make(&"in_b", INP, Vector2i(0, 2), Vector2i.LEFT, "B", 4),
			PortDef.make(&"out", OUT, Vector2i(2, 1), Vector2i.RIGHT, "", 4),
		], 100.0, 4.0, 10, &"t2_formula_1", &"formula",
		{"tier": 1, "max_vars": 2, "max_complexity": 6, "expression": "2 * a + b", "error_policy": "EMIT_ERROR"}, "", "Algebraic Bench f(a,b)"
	))

	# 19. Pro Recipe Lab (4x4, inputs a/b/c, max complexity 14)
	catalog.append(_make_def(
		&"formula_mk2", "Pro Recipe Lab", "Formulas",
		"Upgraded 3-belt recipe lab adding powers, un-squaring, rounding, and Common Fit.",
		Vector2i(4, 4), true, [
			PortDef.make(&"in_a", INP, Vector2i(0, 0), Vector2i.LEFT, "A", 4),
			PortDef.make(&"in_b", INP, Vector2i(0, 1), Vector2i.LEFT, "B", 4),
			PortDef.make(&"in_c", INP, Vector2i(0, 2), Vector2i.LEFT, "C", 4),
			PortDef.make(&"out", OUT, Vector2i(3, 1), Vector2i.RIGHT, "", 4),
		], 250.0, 8.0, 12, &"t3_formula_2", &"formula",
		{"tier": 2, "max_vars": 3, "max_complexity": 14, "expression": "a * b + c", "error_policy": "EMIT_ERROR"}, "", "Calculus Foundry f(a,b,c)"
	))

	# 20. Master Studio (4x4, inputs a/b/c/d, max complexity 30)
	catalog.append(_make_def(
		&"formula_mk3", "Master Studio", "Formulas",
		"Grand 4-belt workshop bench with waves, shrinking logs, circle constants, and smart If/Else rules.",
		Vector2i(4, 4), true, [
			PortDef.make(&"in_a", INP, Vector2i(0, 0), Vector2i.LEFT, "A", 4),
			PortDef.make(&"in_b", INP, Vector2i(0, 1), Vector2i.LEFT, "B", 4),
			PortDef.make(&"in_c", INP, Vector2i(0, 2), Vector2i.LEFT, "C", 4),
			PortDef.make(&"in_d", INP, Vector2i(0, 3), Vector2i.LEFT, "D", 4),
			PortDef.make(&"out", OUT, Vector2i(3, 1), Vector2i.RIGHT, "", 4),
		], 600.0, 14.0, 14, &"t4_formula_3", &"formula",
		{"tier": 3, "max_vars": 4, "max_complexity": 30, "expression": "(a + b) * (c + d)", "error_policy": "EMIT_ERROR"}, "", "Analytical Engine f(a..d)"
	))

	# 21. Power Generator (3x3, +40 Power capacity)
	catalog.append(_make_def(
		&"compute_gen", "Power Generator", "Utility",
		"Humming workshop dynamo that adds +40 ⚡ Power so bigger factories stay at 100% speed.",
		Vector2i(3, 3), false, [], 150.0, -40.0, 20, &"t3_exchange", &"compute_gen",
		{"compute_capacity": 40.0}, "", "Flux Resonator (+40 Φ)"
	))

	# 22. Number Cannon (4x4, optional Defense Mode)
	catalog.append(_make_def(
		&"turret", "Number Cannon", "Defense",
		"Launches high-speed numeric bursts to protect your workshop in Defense Mode.",
		Vector2i(4, 4), true, [
			PortDef.make(&"in_ammo", INP, Vector2i(0, 1), Vector2i.LEFT, "A", 8),
			PortDef.make(&"in_buff", INP, Vector2i(0, 2), Vector2i.LEFT, "B", 8),
		], 80.0, 3.0, 1, &"t4_defense", &"turret",
		{"attack_range": 640.0}, "", "Vector Sentinel"
	))

	# 23. Batch Sampler (Stage 5 — Rolling Statistics)
	catalog.append(_make_def(
		&"batch_sampler", "Batch Sampler", "Operators",
		"Tracks the average, peak, or low of the last few passing numbers.",
		Vector2i(2, 2), true, [
			PortDef.make(&"in", INP, Vector2i(0, 0), Vector2i.LEFT, "", 4),
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 4),
		], 95.0, 3.0, 8, &"t5_pulse_flow", &"stream",
		{"stream_mode": "mean", "window": 4}, "", "Rolling Statistics"
	))

	# 24. Speed Sensor (Stage 5 — Discrete Derivative Δx)
	catalog.append(_make_def(
		&"speed_sensor", "Speed Sensor", "Operators",
		"Measures how much each number jumped from the one before it!",
		Vector2i(2, 2), true, [
			PortDef.make(&"in", INP, Vector2i(0, 0), Vector2i.LEFT, "", 4),
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 4),
		], 120.0, 3.5, 8, &"t5_pulse_flow", &"stream",
		{"stream_mode": "delta"}, "", "Discrete Derivative (Δx)"
	))

	# 25. Flow Tank (Stage 5 — Discrete Integral Σx)
	catalog.append(_make_def(
		&"flow_tank", "Flow Tank", "Operators",
		"Adds every arriving number into a running total — pair with Speed Sensor to see magic!",
		Vector2i(2, 2), true, [
			PortDef.make(&"in", INP, Vector2i(0, 0), Vector2i.LEFT, "", 4),
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 4),
		], 120.0, 3.5, 8, &"t5_pulse_flow", &"stream",
		{"stream_mode": "integral"}, "", "Discrete Integral (Σx)"
	))

	# 26. Memory Step (Stage 5 — Recurrence Delay z⁻¹)
	catalog.append(_make_def(
		&"memory_step", "Memory Step", "Routing",
		"Remembers the last number for one beat and starts with a seed — build self-feeding loops!",
		Vector2i(2, 2), true, [
			PortDef.make(&"in", INP, Vector2i(0, 0), Vector2i.LEFT, "", 4),
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 4),
		], 110.0, 2.5, 6, &"t5_pulse_flow", &"stream",
		{"stream_mode": "memory", "seed": 1}, "", "Recurrence Delay (z⁻¹)"
	))

	# 27. 2-Belt Blender (Stage 6 — 2x2 Matrix Transformer)
	catalog.append(_make_def(
		&"belt_blender", "2-Belt Blender", "Operators",
		"Blends two belts using 4 mix knobs: U = a·X + b·Y, V = c·X + d·Y!",
		Vector2i(3, 3), true, [
			PortDef.make(&"in_x", INP, Vector2i(0, 0), Vector2i.LEFT, "X", 4),
			PortDef.make(&"in_y", INP, Vector2i(0, 2), Vector2i.LEFT, "Y", 4),
			PortDef.make(&"out_u", OUT, Vector2i(2, 0), Vector2i.RIGHT, "U", 4),
			PortDef.make(&"out_v", OUT, Vector2i(2, 2), Vector2i.RIGHT, "V", 4),
		], 220.0, 6.0, 10, &"t6_prism_vault", &"blender",
		{"blender_mode": "matrix", "m00": 1, "m01": 1, "m10": 0, "m11": 1}, "", "2×2 Matrix Transformer"
	))

	# 28. Vault Scrambler (Stage 6 — Modular Exponent a^b mod m)
	catalog.append(_make_def(
		&"vault_scrambler", "Vault Scrambler", "Operators",
		"Scrambles A boosted by B around a secret lock size — just like vault encryption!",
		Vector2i(3, 3), true, [
			PortDef.make(&"in_a", INP, Vector2i(0, 0), Vector2i.LEFT, "A", 4),
			PortDef.make(&"in_b", INP, Vector2i(0, 2), Vector2i.LEFT, "B", 4),
			PortDef.make(&"out", OUT, Vector2i(2, 1), Vector2i.RIGHT, "", 4),
		], 240.0, 6.5, 12, &"t6_prism_vault", &"blender",
		{"blender_mode": "modpow", "modulus": 17}, "", "Modular Exponent (aᵇ mod m)"
	))

	return catalog
