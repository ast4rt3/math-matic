extends BuildingBase
class_name OperatorMachine

var op: String = "ADD" # ADD, SUB, NEG, MUL, DIV, MOD, POW, SQRT, GCD
var div_mode: String = "rational" # "rational" | "divmod"
var last_result_str: String = ""


func apply_config(cfg: Dictionary) -> void:
	if cfg.has("op"):
		op = String(cfg["op"]).to_upper()
	if cfg.has("div_mode"):
		var dm := String(cfg["div_mode"])
		if dm == "rational" or dm == "divmod":
			div_mode = dm
	_redraw_dirty = true


func set_div_mode(dm: String) -> void:
	if dm == "rational" or dm == "divmod":
		div_mode = dm
		queue_redraw()


func _is_unary() -> bool:
	return op == "NEG" or op == "SQRT"


func _on_sim_tick(_tick: int, efficiency: float) -> void:
	var in_ports := get_input_port_indices()
	var out_ports := get_output_port_indices()
	if in_ports.is_empty() or out_ports.is_empty():
		status = Status.IDLE
		return

	# Check required inputs
	if _is_unary():
		if input_buffers[in_ports[0]].is_empty():
			status = Status.STARVED
			status_message = "Waiting for input A"
			return
	else:
		if in_ports.size() < 2 or input_buffers[in_ports[0]].is_empty() or input_buffers[in_ports[1]].is_empty():
			status = Status.STARVED
			status_message = "Waiting for inputs A & B"
			return

	# Check required outputs
	if op == "DIV" and div_mode == "divmod" and out_ports.size() >= 2:
		if not can_push_output_at_port(out_ports[0]) or not can_push_output_at_port(out_ports[1]):
			status = Status.BLOCKED
			status_message = "Q/R output full"
			return
	else:
		if not can_push_output_at_port(out_ports[0]):
			status = Status.BLOCKED
			status_message = "Output buffer full"
			return

	var needed := float(maxi(1, definition.base_cycle_ticks if definition != null else 8))
	cycle_progress += maxf(0.05, efficiency)
	status = Status.RUNNING
	status_message = ""
	if cycle_progress < needed:
		return
	cycle_progress -= needed

	if _is_unary():
		var a: MathValue = input_buffers[in_ports[0]].pop_front()
		var res := _eval_unary(a)
		last_result_str = res.display_short(6)
		if res.is_error():
			status = Status.ERROR
			status_message = res.canonical_key()
		push_output_at_port(out_ports[0], res)
	else:
		var a: MathValue = input_buffers[in_ports[0]].pop_front()
		var b: MathValue = input_buffers[in_ports[1]].pop_front()
		if op == "DIV" and div_mode == "divmod" and out_ports.size() >= 2:
			var qr: Array[MathValue] = MathValue.divmod(a, b)
			var q: MathValue = qr[0]
			var r: MathValue = qr[1]
			last_result_str = "%s r%s" % [q.display_short(3), r.display_short(3)]
			if q.is_error() or r.is_error():
				status = Status.ERROR
				status_message = q.canonical_key()
			push_output_at_port(out_ports[0], q)
			push_output_at_port(out_ports[1], r)
		else:
			var res := _eval_binary(a, b)
			last_result_str = res.display_short(6)
			if res.is_error():
				status = Status.ERROR
				status_message = res.canonical_key()
			push_output_at_port(out_ports[0], res)


func _eval_unary(a: MathValue) -> MathValue:
	match op:
		"NEG":
			return MathValue.neg(a)
		"SQRT":
			return MathValue.sqrt_val(a)
		_:
			return a.duplicate_val()


func _eval_binary(a: MathValue, b: MathValue) -> MathValue:
	match op:
		"ADD":
			return MathValue.add(a, b)
		"SUB":
			return MathValue.sub(a, b)
		"MUL":
			return MathValue.mul(a, b)
		"DIV":
			return MathValue.div(a, b)
		"MOD":
			return MathValue.mod(a, b)
		"POW":
			return MathValue.power(a, b)
		"GCD":
			return MathValue.gcd_val(a, b)
		_:
			return MathValue.add(a, b)


func _get_display_symbol() -> String:
	match op:
		"ADD": return "+"
		"SUB": return "-"
		"NEG": return "-x"
		"MUL": return "×"
		"DIV": return "÷" if div_mode == "rational" else "Q/R"
		"MOD": return "%"
		"POW": return "a^b"
		"SQRT": return "√x"
		"GCD": return "GCD"
		_: return op


func _get_display_subtitle() -> String:
	return last_result_str


func serialize_state() -> Dictionary:
	var d := super.serialize_state()
	d["op"] = op
	d["div_mode"] = div_mode
	d["last_result_str"] = last_result_str
	return d


func deserialize_state(data: Dictionary) -> void:
	super.deserialize_state(data)
	op = String(data.get("op", op)).to_upper()
	div_mode = String(data.get("div_mode", div_mode))
	last_result_str = String(data.get("last_result_str", ""))
	queue_redraw()


func get_inspector_info() -> Dictionary:
	var info := super.get_inspector_info()
	info["op"] = op
	info["div_mode"] = div_mode
	info["last_result"] = last_result_str
	return info
