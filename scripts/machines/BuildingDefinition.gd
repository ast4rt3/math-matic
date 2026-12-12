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

	# 1. Origin Nexus (4x4, 8 input ports around perimeter, not rotatable)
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
		&"core", "Origin Nexus", "Utility",
		"The Cartesian heart of your atelier. Proves Theorems, fulfills Commissions, and values arriving numbers.",
		Vector2i(4, 4), false, core_ports, 0.0, 0.0, 1, &"", &"core",
		{}, ""
	))

	# 2. Axiom Well
	catalog.append(_make_def(
		&"mine_1", "Axiom Well", "Sources",
		"Draws an endless stream of a fundamental constant directly from the number line.",
		Vector2i(2, 2), true, [
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 4),
		], 10.0, 1.0, 10, &"", &"source",
		{"mode": "constant", "constant_value": 1}, ""
	))

	# 3. Series Loom
	catalog.append(_make_def(
		&"seq_generator", "Series Loom", "Sources",
		"Weaves infinite sequences: Naturals (ℕ), Evens (2n), Primes (ℙ), or Fibonacci (Fₙ).",
		Vector2i(2, 2), true, [
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 4),
		], 60.0, 3.0, 12, &"t3_sequences", &"source",
		{"mode": "sequence", "sequence_type": "naturals"}
	))

	# 4. Sum Foundry
	catalog.append(_make_def(
		&"adder", "Sum Foundry", "Operators",
		"Fuses two operands into their exact sum: a + b.",
		Vector2i(2, 2), true, [
			PortDef.make(&"in_a", INP, Vector2i(0, 0), Vector2i.LEFT, "A", 4),
			PortDef.make(&"in_b", INP, Vector2i(0, 1), Vector2i.LEFT, "B", 4),
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 4),
		], 20.0, 1.5, 8, &"", &"operator",
		{"op": "ADD"}, ""
	))

	# 5. Difference Mill
	catalog.append(_make_def(
		&"subtractor", "Difference Mill", "Operators",
		"Measures the signed displacement between inputs: a − b.",
		Vector2i(2, 2), true, [
			PortDef.make(&"in_a", INP, Vector2i(0, 0), Vector2i.LEFT, "A", 4),
			PortDef.make(&"in_b", INP, Vector2i(0, 1), Vector2i.LEFT, "B", 4),
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 4),
		], 25.0, 1.5, 8, &"t1_sub_neg", &"operator",
		{"op": "SUB"}
	))

	# 6. Sign Inverter
	catalog.append(_make_def(
		&"negator", "Sign Inverter", "Operators",
		"Reflects each incoming value across zero: −a.",
		Vector2i(2, 2), true, [
			PortDef.make(&"in_a", INP, Vector2i(0, 0), Vector2i.LEFT, "A", 4),
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 4),
		], 20.0, 1.0, 6, &"t1_sub_neg", &"operator",
		{"op": "NEG"}
	))

	# 7. Product Forge
	catalog.append(_make_def(
		&"multiplier", "Product Forge", "Operators",
		"Scales quantity A by factor B with exact precision: a × b.",
		Vector2i(2, 2), true, [
			PortDef.make(&"in_a", INP, Vector2i(0, 0), Vector2i.LEFT, "A", 4),
			PortDef.make(&"in_b", INP, Vector2i(0, 1), Vector2i.LEFT, "B", 4),
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 4),
		], 35.0, 2.0, 10, &"t1_multiply", &"operator",
		{"op": "MUL"}
	))

	# 8. Quotient Press (Exact Rational or Euclidean DivMod Q + R)
	catalog.append(_make_def(
		&"divider", "Quotient Press", "Operators",
		"Divides A by B into exact rationals (a/b) or Euclidean Quotient Q & Remainder R.",
		Vector2i(2, 2), true, [
			PortDef.make(&"in_a", INP, Vector2i(0, 0), Vector2i.LEFT, "A", 4),
			PortDef.make(&"in_b", INP, Vector2i(0, 1), Vector2i.LEFT, "B", 4),
			PortDef.make(&"out_q", OUT, Vector2i(1, 0), Vector2i.RIGHT, "Q", 4),
			PortDef.make(&"out_r", OUT, Vector2i(1, 1), Vector2i.RIGHT, "R", 4),
		], 50.0, 3.0, 12, &"t2_division", &"operator",
		{"op": "DIV", "div_mode": "rational"}
	))

	# 9. Congruence Gate
	catalog.append(_make_def(
		&"modulo", "Congruence Gate", "Operators",
		"Extracts the cyclic residue of A modulo B.",
		Vector2i(2, 2), true, [
			PortDef.make(&"in_a", INP, Vector2i(0, 0), Vector2i.LEFT, "A", 4),
			PortDef.make(&"in_b", INP, Vector2i(0, 1), Vector2i.LEFT, "B", 4),
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 4),
		], 45.0, 2.5, 10, &"t2_division", &"operator",
		{"op": "MOD"}
	))

	# 10. Power Spire
	catalog.append(_make_def(
		&"power_op", "Power Spire", "Operators",
		"Elevates base A along an exponential curve: aᵇ.",
		Vector2i(2, 2), true, [
			PortDef.make(&"in_a", INP, Vector2i(0, 0), Vector2i.LEFT, "A", 4),
			PortDef.make(&"in_b", INP, Vector2i(0, 1), Vector2i.LEFT, "B", 4),
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 4),
		], 80.0, 4.0, 14, &"t3_powers", &"operator",
		{"op": "POW"}
	))

	# 11. Radical Extractor
	catalog.append(_make_def(
		&"root_op", "Radical Extractor", "Operators",
		"Extracts the principal square root √a — exact for perfect squares.",
		Vector2i(2, 2), true, [
			PortDef.make(&"in_a", INP, Vector2i(0, 0), Vector2i.LEFT, "A", 4),
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 4),
		], 80.0, 4.0, 14, &"t3_powers", &"operator",
		{"op": "SQRT"}
	))

	# 12. Euclidean Sifter
	catalog.append(_make_def(
		&"gcd_op", "Euclidean Sifter", "Operators",
		"Distills the greatest common divisor shared by A and B.",
		Vector2i(2, 2), true, [
			PortDef.make(&"in_a", INP, Vector2i(0, 0), Vector2i.LEFT, "A", 4),
			PortDef.make(&"in_b", INP, Vector2i(0, 1), Vector2i.LEFT, "B", 4),
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 4),
		], 75.0, 3.5, 12, &"t3_powers", &"operator",
		{"op": "GCD"}
	))

	# 13. Bifurcator
	catalog.append(_make_def(
		&"splitter", "Bifurcator", "Routing",
		"Divides a numeric stream evenly or by custom ratio across two branches.",
		Vector2i(2, 2), true, [
			PortDef.make(&"in", INP, Vector2i(0, 0), Vector2i.LEFT, "", 4),
			PortDef.make(&"out_1", OUT, Vector2i(1, 0), Vector2i.RIGHT, "1", 4),
			PortDef.make(&"out_2", OUT, Vector2i(1, 1), Vector2i.RIGHT, "2", 4),
		], 25.0, 0.5, 2, &"t1_logistics", &"routing",
		{"route_mode": "SPLITTER", "ratio_a": 1, "ratio_b": 1}
	))

	# 14. Confluence Node
	catalog.append(_make_def(
		&"merger", "Confluence Node", "Routing",
		"Interleaves two independent numeric streams into one conduit.",
		Vector2i(2, 2), true, [
			PortDef.make(&"in_1", INP, Vector2i(0, 0), Vector2i.LEFT, "1", 4),
			PortDef.make(&"in_2", INP, Vector2i(0, 1), Vector2i.LEFT, "2", 4),
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 4),
		], 25.0, 0.5, 2, &"t1_logistics", &"routing",
		{"route_mode": "MERGER"}
	))

	# 15. Predicate Sieve
	catalog.append(_make_def(
		&"filter", "Predicate Sieve", "Routing",
		"Routes values matching a mathematical predicate to ⊤ (True) and others to ⊥ (False).",
		Vector2i(2, 2), true, [
			PortDef.make(&"in", INP, Vector2i(0, 0), Vector2i.LEFT, "", 4),
			PortDef.make(&"out_true", OUT, Vector2i(1, 0), Vector2i.RIGHT, "T", 4),
			PortDef.make(&"out_false", OUT, Vector2i(1, 1), Vector2i.RIGHT, "F", 4),
		], 40.0, 1.5, 4, &"t2_logic", &"routing",
		{"route_mode": "FILTER", "predicate": ">", "compare_value": "0"}
	))

	# 16. Accumulator Vault
	catalog.append(_make_def(
		&"buffer", "Accumulator Vault", "Routing",
		"Holds up to 32 numbers to smooth bursts and synchronize formula lanes.",
		Vector2i(2, 2), true, [
			PortDef.make(&"in", INP, Vector2i(0, 0), Vector2i.LEFT, "", 32),
			PortDef.make(&"out", OUT, Vector2i(1, 0), Vector2i.RIGHT, "", 32),
		], 30.0, 0.5, 2, &"t2_logic", &"routing",
		{"route_mode": "BUFFER"}
	))

	# 17. Identity Mirror
	catalog.append(_make_def(
		&"duplicator", "Identity Mirror", "Routing",
		"Clones each incoming value into two identical streams (high Logic Flux draw).",
		Vector2i(2, 2), true, [
			PortDef.make(&"in", INP, Vector2i(0, 0), Vector2i.LEFT, "", 4),
			PortDef.make(&"out_1", OUT, Vector2i(1, 0), Vector2i.RIGHT, "1", 4),
			PortDef.make(&"out_2", OUT, Vector2i(1, 1), Vector2i.RIGHT, "2", 4),
		], 200.0, 12.0, 8, &"t4_quantum_bus", &"routing",
		{"route_mode": "DUPLICATOR"}
	))

	# 18. Algebraic Bench (3x3, inputs a/b, max complexity 6)
	catalog.append(_make_def(
		&"formula_mk1", "Algebraic Bench", "Formulas",
		"Tier I symbolic synthesizer for custom two-variable formulas f(a, b).",
		Vector2i(3, 3), true, [
			PortDef.make(&"in_a", INP, Vector2i(0, 0), Vector2i.LEFT, "A", 4),
			PortDef.make(&"in_b", INP, Vector2i(0, 2), Vector2i.LEFT, "B", 4),
			PortDef.make(&"out", OUT, Vector2i(2, 1), Vector2i.RIGHT, "", 4),
		], 100.0, 4.0, 10, &"t2_formula_1", &"formula",
		{"tier": 1, "max_vars": 2, "max_complexity": 6, "expression": "2 * a + b", "error_policy": "EMIT_ERROR"}
	))

	# 19. Calculus Foundry (4x4, inputs a/b/c, max complexity 14)
	catalog.append(_make_def(
		&"formula_mk2", "Calculus Foundry", "Formulas",
		"Tier II symbolic synthesizer adding roots, powers, rounding, and GCD over f(a, b, c).",
		Vector2i(4, 4), true, [
			PortDef.make(&"in_a", INP, Vector2i(0, 0), Vector2i.LEFT, "A", 4),
			PortDef.make(&"in_b", INP, Vector2i(0, 1), Vector2i.LEFT, "B", 4),
			PortDef.make(&"in_c", INP, Vector2i(0, 2), Vector2i.LEFT, "C", 4),
			PortDef.make(&"out", OUT, Vector2i(3, 1), Vector2i.RIGHT, "", 4),
		], 250.0, 8.0, 12, &"t3_formula_2", &"formula",
		{"tier": 2, "max_vars": 3, "max_complexity": 14, "expression": "a * b + c", "error_policy": "EMIT_ERROR"}
	))

	# 20. Analytical Engine (4x4, inputs a/b/c/d, max complexity 30)
	catalog.append(_make_def(
		&"formula_mk3", "Analytical Engine", "Formulas",
		"Master Tier III engine with trigonometry, logarithms, π, e, and conditionals over f(a..d).",
		Vector2i(4, 4), true, [
			PortDef.make(&"in_a", INP, Vector2i(0, 0), Vector2i.LEFT, "A", 4),
			PortDef.make(&"in_b", INP, Vector2i(0, 1), Vector2i.LEFT, "B", 4),
			PortDef.make(&"in_c", INP, Vector2i(0, 2), Vector2i.LEFT, "C", 4),
			PortDef.make(&"in_d", INP, Vector2i(0, 3), Vector2i.LEFT, "D", 4),
			PortDef.make(&"out", OUT, Vector2i(3, 1), Vector2i.RIGHT, "", 4),
		], 600.0, 14.0, 14, &"t4_formula_3", &"formula",
		{"tier": 3, "max_vars": 4, "max_complexity": 30, "expression": "(a + b) * (c + d)", "error_policy": "EMIT_ERROR"}
	))

	# 21. Flux Resonator (3x3, +40 Logic Flux capacity)
	catalog.append(_make_def(
		&"compute_gen", "Flux Resonator", "Utility",
		"Harmonic lattice expanding workshop Logic Flux capacity by +40 Φ.",
		Vector2i(3, 3), false, [], 150.0, -40.0, 20, &"t3_exchange", &"compute_gen",
		{"compute_capacity": 40.0}
	))

	# 22. Vector Sentinel (4x4, optional Defense Mode)
	catalog.append(_make_def(
		&"turret", "Vector Sentinel", "Defense",
		"Projects high-velocity numeric impulses along target vectors.",
		Vector2i(4, 4), true, [
			PortDef.make(&"in_ammo", INP, Vector2i(0, 1), Vector2i.LEFT, "A", 8),
			PortDef.make(&"in_buff", INP, Vector2i(0, 2), Vector2i.LEFT, "B", 8),
		], 80.0, 3.0, 1, &"t4_defense", &"turret",
		{"attack_range": 640.0}, ""
	))

	return catalog
