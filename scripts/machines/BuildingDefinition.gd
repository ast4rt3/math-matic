extends Resource
class_name BuildingDefinition

@export var id: StringName = &""
@export var display_name: String = ""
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
	p_icon: String = ""
) -> BuildingDefinition:
	var d := BuildingDefinition.new()
	d.id = p_id
	d.display_name = p_name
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

	# 1. Core Hub (4x4, 8 input ports around perimeter, not rotatable)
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
		&"core", "Core Hub", "Utility",
		"Central delivery hub. Converts delivered numbers into contracts, research, and credits.",
		Vector2i(4, 4), false, core_ports, 0.0, 0.0, 1, &"", &"core",
		{}, "res://asset/core.png"
	))

	# 2. Digit Source / Constant Mine
	catalog.append(_make_def(
		&"mine_1", "Digit Extractor", "Sources",
		"Extracts a steady stream of a configurable constant digit.",
		Vector2i(2, 2), true, [
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 4),
		], 10.0, 1.0, 10, &"", &"source",
		{"mode": "constant", "constant_value": 1}, "res://asset/miner32.png"
	))

	# 3. Sequence Generator
	catalog.append(_make_def(
		&"seq_generator", "Sequence Generator", "Sources",
		"Generates mathematical sequences: Naturals, Evens, Primes, or Fibonacci.",
		Vector2i(2, 2), true, [
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 4),
		], 60.0, 3.0, 12, &"t3_sequences", &"source",
		{"mode": "sequence", "sequence_type": "naturals"}
	))

	# 4. Adder
	catalog.append(_make_def(
		&"adder", "Adder", "Operators",
		"Adds two incoming numbers: A + B.",
		Vector2i(2, 2), true, [
			PortDef.make(&"in_a", INP, Vector2i(0, 0), Vector2i.LEFT, "A", 4),
			PortDef.make(&"in_b", INP, Vector2i(0, 1), Vector2i.LEFT, "B", 4),
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 4),
		], 20.0, 1.5, 8, &"", &"operator",
		{"op": "ADD"}, "res://asset/adder.png"
	))

	# 5. Subtractor
	catalog.append(_make_def(
		&"subtractor", "Subtractor", "Operators",
		"Subtracts B from A: A - B.",
		Vector2i(2, 2), true, [
			PortDef.make(&"in_a", INP, Vector2i(0, 0), Vector2i.LEFT, "A", 4),
			PortDef.make(&"in_b", INP, Vector2i(0, 1), Vector2i.LEFT, "B", 4),
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 4),
		], 25.0, 1.5, 8, &"t1_sub_neg", &"operator",
		{"op": "SUB"}
	))

	# 6. Negator
	catalog.append(_make_def(
		&"negator", "Negator", "Operators",
		"Negates the incoming number: -A.",
		Vector2i(2, 2), true, [
			PortDef.make(&"in_a", INP, Vector2i(0, 0), Vector2i.LEFT, "A", 4),
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 4),
		], 20.0, 1.0, 6, &"t1_sub_neg", &"operator",
		{"op": "NEG"}
	))

	# 7. Multiplier
	catalog.append(_make_def(
		&"multiplier", "Multiplier", "Operators",
		"Multiplies two incoming numbers: A * B.",
		Vector2i(2, 2), true, [
			PortDef.make(&"in_a", INP, Vector2i(0, 0), Vector2i.LEFT, "A", 4),
			PortDef.make(&"in_b", INP, Vector2i(0, 1), Vector2i.LEFT, "B", 4),
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 4),
		], 35.0, 2.0, 10, &"t1_multiply", &"operator",
		{"op": "MUL"}
	))

	# 8. Divider (Exact Rational or Euclidean DivMod Q + R)
	catalog.append(_make_def(
		&"divider", "Divider", "Operators",
		"Divides A by B. Supports exact rational A/B on Q or Euclidean quotient Q and remainder R.",
		Vector2i(2, 2), true, [
			PortDef.make(&"in_a", INP, Vector2i(0, 0), Vector2i.LEFT, "A", 4),
			PortDef.make(&"in_b", INP, Vector2i(0, 1), Vector2i.LEFT, "B", 4),
			PortDef.make(&"out_q", OUT, Vector2i(1, 0), Vector2i.RIGHT, "Q", 4),
			PortDef.make(&"out_r", OUT, Vector2i(1, 1), Vector2i.RIGHT, "R", 4),
		], 50.0, 3.0, 12, &"t2_division", &"operator",
		{"op": "DIV", "div_mode": "rational"}
	))

	# 9. Modulo
	catalog.append(_make_def(
		&"modulo", "Modulo", "Operators",
		"Computes remainder A mod B.",
		Vector2i(2, 2), true, [
			PortDef.make(&"in_a", INP, Vector2i(0, 0), Vector2i.LEFT, "A", 4),
			PortDef.make(&"in_b", INP, Vector2i(0, 1), Vector2i.LEFT, "B", 4),
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 4),
		], 45.0, 2.5, 10, &"t2_division", &"operator",
		{"op": "MOD"}
	))

	# 10. Power Operator
	catalog.append(_make_def(
		&"power_op", "Exponentiator", "Operators",
		"Raises A to the power of B: A ^ B.",
		Vector2i(2, 2), true, [
			PortDef.make(&"in_a", INP, Vector2i(0, 0), Vector2i.LEFT, "A", 4),
			PortDef.make(&"in_b", INP, Vector2i(0, 1), Vector2i.LEFT, "B", 4),
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 4),
		], 80.0, 4.0, 14, &"t3_powers", &"operator",
		{"op": "POW"}
	))

	# 11. Square Root Operator
	catalog.append(_make_def(
		&"root_op", "Root Extractor", "Operators",
		"Computes square root: sqrt(A). Exact for perfect squares.",
		Vector2i(2, 2), true, [
			PortDef.make(&"in_a", INP, Vector2i(0, 0), Vector2i.LEFT, "A", 4),
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 4),
		], 80.0, 4.0, 14, &"t3_powers", &"operator",
		{"op": "SQRT"}
	))

	# 12. GCD Operator
	catalog.append(_make_def(
		&"gcd_op", "GCD Unit", "Operators",
		"Computes greatest common divisor: gcd(A, B).",
		Vector2i(2, 2), true, [
			PortDef.make(&"in_a", INP, Vector2i(0, 0), Vector2i.LEFT, "A", 4),
			PortDef.make(&"in_b", INP, Vector2i(0, 1), Vector2i.LEFT, "B", 4),
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 4),
		], 75.0, 3.5, 12, &"t3_powers", &"operator",
		{"op": "GCD"}
	))

	# 13. Splitter
	catalog.append(_make_def(
		&"splitter", "Splitter", "Routing",
		"Splits an incoming stream across two outputs by round-robin or ratio.",
		Vector2i(2, 2), true, [
			PortDef.make(&"in", INP, Vector2i(0, 0), Vector2i.LEFT, "", 4),
			PortDef.make(&"out_1", OUT, Vector2i(1, 0), Vector2i.RIGHT, "1", 4),
			PortDef.make(&"out_2", OUT, Vector2i(1, 1), Vector2i.RIGHT, "2", 4),
		], 25.0, 0.5, 2, &"t1_logistics", &"routing",
		{"route_mode": "SPLITTER", "ratio_a": 1, "ratio_b": 1}
	))

	# 14. Merger
	catalog.append(_make_def(
		&"merger", "Merger", "Routing",
		"Merges two input streams evenly into one output stream.",
		Vector2i(2, 2), true, [
			PortDef.make(&"in_1", INP, Vector2i(0, 0), Vector2i.LEFT, "1", 4),
			PortDef.make(&"in_2", INP, Vector2i(0, 1), Vector2i.LEFT, "2", 4),
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 4),
		], 25.0, 0.5, 2, &"t1_logistics", &"routing",
		{"route_mode": "MERGER"}
	))

	# 15. Filter / Comparator
	catalog.append(_make_def(
		&"filter", "Filter", "Routing",
		"Routes numbers matching predicate to T (True) and others to F (False).",
		Vector2i(2, 2), true, [
			PortDef.make(&"in", INP, Vector2i(0, 0), Vector2i.LEFT, "", 4),
			PortDef.make(&"out_true", OUT, Vector2i(1, 0), Vector2i.RIGHT, "T", 4),
			PortDef.make(&"out_false", OUT, Vector2i(1, 1), Vector2i.RIGHT, "F", 4),
		], 40.0, 1.5, 4, &"t2_logic", &"routing",
		{"route_mode": "FILTER", "predicate": ">", "compare_value": "0"}
	))

	# 16. Buffer
	catalog.append(_make_def(
		&"buffer", "Buffer Tank", "Routing",
		"High-capacity 32-item FIFO buffer to smooth bursts and backpressure.",
		Vector2i(2, 2), true, [
			PortDef.make(&"in", INP, Vector2i(0, 0), Vector2i.LEFT, "", 32),
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 32),
		], 30.0, 0.5, 2, &"t2_logic", &"routing",
		{"route_mode": "BUFFER"}
	))

	# 17. Duplicator
	catalog.append(_make_def(
		&"duplicator", "Quantum Duplicator", "Routing",
		"Clones every incoming number to both outputs at high compute cost.",
		Vector2i(2, 2), true, [
			PortDef.make(&"in", INP, Vector2i(0, 0), Vector2i.LEFT, "", 4),
			PortDef.make(&"out_1", OUT, Vector2i(1, 0), Vector2i.RIGHT, "1", 4),
			PortDef.make(&"out_2", OUT, Vector2i(1, 1), Vector2i.RIGHT, "2", 4),
		], 200.0, 12.0, 8, &"t4_quantum_bus", &"routing",
		{"route_mode": "DUPLICATOR"}
	))

	# 18. Formula Foundry Mk1 (3x3, inputs a/b, max complexity 6)
	catalog.append(_make_def(
		&"formula_mk1", "Formula Foundry Mk1", "Formulas",
		"Programmable math processor (a, b; max complexity 6).",
		Vector2i(3, 3), true, [
			PortDef.make(&"in_a", INP, Vector2i(0, 0), Vector2i.LEFT, "A", 4),
			PortDef.make(&"in_b", INP, Vector2i(0, 2), Vector2i.LEFT, "B", 4),
			PortDef.make(&"out", OUT, Vector2i(2, 1), Vector2i.RIGHT, "", 4),
		], 100.0, 4.0, 10, &"t2_formula_1", &"formula",
		{"tier": 1, "max_vars": 2, "max_complexity": 6, "expression": "2 * a + b", "error_policy": "EMIT_ERROR"}
	))

	# 19. Formula Foundry Mk2 (4x4, inputs a/b/c, max complexity 14)
	catalog.append(_make_def(
		&"formula_mk2", "Formula Foundry Mk2", "Formulas",
		"Advanced programmable processor (a, b, c; max complexity 14).",
		Vector2i(4, 4), true, [
			PortDef.make(&"in_a", INP, Vector2i(0, 0), Vector2i.LEFT, "A", 4),
			PortDef.make(&"in_b", INP, Vector2i(0, 1), Vector2i.LEFT, "B", 4),
			PortDef.make(&"in_c", INP, Vector2i(0, 2), Vector2i.LEFT, "C", 4),
			PortDef.make(&"out", OUT, Vector2i(3, 1), Vector2i.RIGHT, "", 4),
		], 250.0, 8.0, 12, &"t3_formula_2", &"formula",
		{"tier": 2, "max_vars": 3, "max_complexity": 14, "expression": "a * b + c", "error_policy": "EMIT_ERROR"}
	))

	# 20. Formula Lab Mk3 (4x4, inputs a/b/c/d, max complexity 30)
	catalog.append(_make_def(
		&"formula_mk3", "Formula Lab Mk3", "Formulas",
		"Ultimate math synthesizer (a, b, c, d; max complexity 30).",
		Vector2i(4, 4), true, [
			PortDef.make(&"in_a", INP, Vector2i(0, 0), Vector2i.LEFT, "A", 4),
			PortDef.make(&"in_b", INP, Vector2i(0, 1), Vector2i.LEFT, "B", 4),
			PortDef.make(&"in_c", INP, Vector2i(0, 2), Vector2i.LEFT, "C", 4),
			PortDef.make(&"in_d", INP, Vector2i(0, 3), Vector2i.LEFT, "D", 4),
			PortDef.make(&"out", OUT, Vector2i(3, 1), Vector2i.RIGHT, "", 4),
		], 600.0, 14.0, 14, &"t4_formula_3", &"formula",
		{"tier": 3, "max_vars": 4, "max_complexity": 30, "expression": "(a + b) * (c + d)", "error_policy": "EMIT_ERROR"}
	))

	# 21. Compute Generator (3x3, +40 compute capacity)
	catalog.append(_make_def(
		&"compute_gen", "Compute Cluster", "Utility",
		"Expands factory compute capacity by +40 CU.",
		Vector2i(3, 3), false, [], 150.0, -40.0, 20, &"t3_exchange", &"compute_gen",
		{"compute_capacity": 40.0}
	))

	# 22. Defense Turret (4x4, optional Defense Mode)
	catalog.append(_make_def(
		&"turret", "Math Turret", "Defense",
		"Optional defense unit. Consumes numbers on A (Ammo) and B (Buffs) when Defense Mode is active.",
		Vector2i(4, 4), true, [
			PortDef.make(&"in_ammo", INP, Vector2i(0, 1), Vector2i.LEFT, "A", 8),
			PortDef.make(&"in_buff", INP, Vector2i(0, 2), Vector2i.LEFT, "B", 8),
		], 80.0, 3.0, 1, &"t4_defense", &"turret",
		{"attack_range": 640.0}, "res://buildings/turret/turretBody.png"
	))

	return catalog
