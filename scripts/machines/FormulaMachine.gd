extends BuildingBase
class_name FormulaMachine

const POLICY_HALT: String = "HALT"
const POLICY_EMIT_ERROR: String = "EMIT_ERROR"

var tier: int = 1
var max_vars: int = 2
var max_complexity: int = 6
var expression: String = "a + b"
var error_policy: String = POLICY_EMIT_ERROR

var program: FormulaProgram = null
var research_manager: ResearchManager = null
var last_result_str: String = ""
var _halted_on_error: bool = false


func _on_setup() -> void:
	compile_expression(expression)


func apply_config(cfg: Dictionary) -> void:
	if cfg.has("tier"):
		tier = int(cfg["tier"])
	if cfg.has("max_vars"):
		max_vars = clampi(int(cfg["max_vars"]), 1, 4)
	if cfg.has("max_complexity"):
		max_complexity = maxi(1, int(cfg["max_complexity"]))
	if cfg.has("error_policy"):
		var pol := String(cfg["error_policy"]).to_upper()
		if pol == POLICY_HALT or pol == POLICY_EMIT_ERROR:
			error_policy = pol
			_halted_on_error = false
	if cfg.has("expression"):
		expression = String(cfg["expression"])
	compile_expression(expression)


func set_error_policy(pol: String) -> void:
	var up := pol.to_upper()
	if up == POLICY_HALT or up == POLICY_EMIT_ERROR:
		error_policy = up
		_halted_on_error = false
		queue_redraw()


func clear_halt() -> void:
	_halted_on_error = false
	status = Status.IDLE
	status_message = ""
	queue_redraw()


func compile_expression(expr: String, allowed_ops: Array[StringName] = []) -> FormulaProgram:
	expression = expr
	_halted_on_error = false

	var eff_cap := max_complexity
	var eff_ops: Array[StringName] = allowed_ops
	if research_manager != null and not research_manager.sandbox_unlocked:
		var rm_cap := research_manager.get_formula_complexity_cap()
		if rm_cap > 0:
			eff_cap = mini(max_complexity, rm_cap)
		if eff_ops.is_empty():
			eff_ops = research_manager.get_unlocked_formula_ops()

	program = FormulaCompiler.compile(expression, max_vars, eff_cap, eff_ops)
	if not program.is_valid:
		status = Status.ERROR
		status_message = program.error_message
	else:
		status = Status.IDLE
		status_message = ""
	queue_redraw()
	return program


func get_effective_cycle_ticks() -> int:
	var base := definition.base_cycle_ticks if definition != null else 10
	var comp := program.complexity if (program != null and program.is_valid) else 0
	return maxi(4, base + comp * 2)


func get_compute_draw() -> float:
	var base := definition.compute_draw if definition != null else 4.0
	var comp := program.complexity if (program != null and program.is_valid) else 0
	return base + float(comp) * 0.5


func get_live_preview() -> Dictionary:
	if program == null or not program.is_valid:
		return {
			"valid": false,
			"error": program.error_message if program != null else "No formula compiled",
			"inputs_text": "",
			"result_text": "",
			"is_error": true,
			"using_buffered": false,
		}

	var in_ports := get_input_port_indices()
	var sample_vals: Array[MathValue] = []
	var using_buffered := true
	var labels: Array[String] = ["a", "b", "c", "d"]
	var parts: Array[String] = []

	for i in range(4):
		var mv: MathValue = null
		if (program.used_vars_mask & (1 << i)) != 0:
			if i < in_ports.size() and not input_buffers[in_ports[i]].is_empty():
				mv = input_buffers[in_ports[i]][0] as MathValue
			else:
				using_buffered = false
				mv = MathValue.from_int(i + 1)
			parts.append("%s=%s" % [labels[i], mv.display_short(6)])
		sample_vals.append(mv)

	var res := FormulaVM.evaluate(program, sample_vals)
	return {
		"valid": true,
		"error": "",
		"inputs_text": ", ".join(parts),
		"result_text": res.display_short(10),
		"is_error": res.is_error(),
		"using_buffered": using_buffered,
	}


func _on_sim_tick(_tick: int, efficiency: float) -> void:
	if program == null or not program.is_valid:
		status = Status.ERROR
		status_message = program.error_message if program != null else "Invalid formula"
		return
	if _halted_on_error:
		status = Status.ERROR
		return

	var in_ports := get_input_port_indices()
	var out_ports := get_output_port_indices()
	if out_ports.is_empty():
		status = Status.IDLE
		return
	var out_idx := out_ports[0]

	# Only check ports actually used by program.used_vars_mask!
	for var_idx in range(4):
		if (program.used_vars_mask & (1 << var_idx)) != 0:
			if var_idx >= in_ports.size() or input_buffers[in_ports[var_idx]].is_empty():
				status = Status.STARVED
				status_message = "Waiting for %s" % ["A", "B", "C", "D"][var_idx]
				return

	if not can_push_output_at_port(out_idx):
		status = Status.BLOCKED
		status_message = "Output full"
		return

	var needed := float(get_effective_cycle_ticks())
	cycle_progress += maxf(0.05, efficiency)
	status = Status.RUNNING
	status_message = ""
	if cycle_progress < needed:
		return
	cycle_progress -= needed

	var inputs: Array[MathValue] = []
	inputs.resize(4)
	for var_idx in range(4):
		if (program.used_vars_mask & (1 << var_idx)) != 0:
			inputs[var_idx] = input_buffers[in_ports[var_idx]].pop_front() as MathValue

	var result := FormulaVM.evaluate(program, inputs)
	last_result_str = result.display_short(6)

	if result.is_error():
		status = Status.ERROR
		status_message = result.canonical_key()
		if error_policy == POLICY_HALT:
			_halted_on_error = true
			_redraw_dirty = true
			return

	push_output_at_port(out_idx, result)


func _get_display_symbol() -> String:
	return "f(x)"


func _get_display_subtitle() -> String:
	if program == null or not program.is_valid:
		return "ERR"
	if last_result_str != "":
		return last_result_str
	return expression.left(8)


func serialize_state() -> Dictionary:
	var d := super.serialize_state()
	d["tier"] = tier
	d["max_vars"] = max_vars
	d["max_complexity"] = max_complexity
	d["expression"] = expression
	d["error_policy"] = error_policy
	d["halted_on_error"] = _halted_on_error
	return d


func deserialize_state(data: Dictionary) -> void:
	super.deserialize_state(data)
	tier = int(data.get("tier", tier))
	max_vars = clampi(int(data.get("max_vars", max_vars)), 1, 4)
	max_complexity = maxi(1, int(data.get("max_complexity", max_complexity)))
	error_policy = String(data.get("error_policy", error_policy)).to_upper()
	expression = String(data.get("expression", expression))
	compile_expression(expression)
	_halted_on_error = bool(data.get("halted_on_error", false))
	queue_redraw()


func get_inspector_info() -> Dictionary:
	var info := super.get_inspector_info()
	info["tier"] = tier
	info["max_vars"] = max_vars
	info["max_complexity"] = max_complexity
	info["expression"] = expression
	info["error_policy"] = error_policy
	info["halted_on_error"] = _halted_on_error
	info["complexity"] = program.complexity if program != null else 0
	info["used_vars_mask"] = program.used_vars_mask if program != null else 0
	info["is_valid"] = program.is_valid if program != null else false
	info["error_message"] = program.error_message if program != null else ""
	info["error_column"] = program.error_column if program != null else -1
	info["cycle_ticks"] = get_effective_cycle_ticks()
	info["preview"] = get_live_preview()
	return info
