extends BuildingBase
class_name RoutingMachine

const VALID_PREDICATES: Array[String] = [
	"<", "<=", "==", "!=", ">", ">=",
	"is_int", "is_prime", "is_even", "is_error",
]

var route_mode: String = "SPLITTER" # SPLITTER, MERGER, FILTER, BUFFER, DUPLICATOR
var ratio_a: int = 1
var ratio_b: int = 1
var _rr_counter: int = 0

var predicate: String = ">"
var compare_value_str: String = "0"
var _compare_mv: MathValue = null


func _on_setup() -> void:
	_compare_mv = MathValue.parse_literal(compare_value_str)


func apply_config(cfg: Dictionary) -> void:
	if cfg.has("route_mode"):
		route_mode = String(cfg["route_mode"]).to_upper()
	if cfg.has("ratio_a"):
		ratio_a = maxi(1, int(cfg["ratio_a"]))
	if cfg.has("ratio_b"):
		ratio_b = maxi(1, int(cfg["ratio_b"]))
	if cfg.has("predicate"):
		var p := String(cfg["predicate"])
		if p in VALID_PREDICATES:
			predicate = p
	if cfg.has("compare_value"):
		compare_value_str = String(cfg["compare_value"])
		_compare_mv = MathValue.parse_literal(compare_value_str)
	_redraw_dirty = true


func set_filter(p_pred: String, p_compare_str: String) -> void:
	if p_pred in VALID_PREDICATES:
		predicate = p_pred
	compare_value_str = p_compare_str
	_compare_mv = MathValue.parse_literal(compare_value_str)
	queue_redraw()


func set_split_ratio(a: int, b: int) -> void:
	ratio_a = maxi(1, a)
	ratio_b = maxi(1, b)
	_rr_counter = 0
	queue_redraw()


func _on_sim_tick(_tick: int, efficiency: float) -> void:
	var needed := float(maxi(1, definition.base_cycle_ticks if definition != null else 2))
	cycle_progress += maxf(0.1, efficiency)
	if cycle_progress < needed:
		return

	var acted := false
	match route_mode:
		"SPLITTER":
			acted = _tick_splitter()
		"MERGER":
			acted = _tick_merger()
		"FILTER":
			acted = _tick_filter()
		"BUFFER":
			acted = _tick_buffer()
		"DUPLICATOR":
			acted = _tick_duplicator()

	if acted:
		cycle_progress -= needed
	else:
		cycle_progress = minf(cycle_progress, needed)


func _tick_splitter() -> bool:
	var in_ports := get_input_port_indices()
	var out_ports := get_output_port_indices()
	if in_ports.is_empty() or out_ports.size() < 2:
		status = Status.IDLE
		return false
	var in_buf: Array = input_buffers[in_ports[0]]
	if in_buf.is_empty():
		status = Status.STARVED
		status_message = "Waiting for input"
		return false

	var period := ratio_a + ratio_b
	var prefer_first := (_rr_counter % period) < ratio_a
	var primary := out_ports[0] if prefer_first else out_ports[1]
	var secondary := out_ports[1] if prefer_first else out_ports[0]

	if can_push_output_at_port(primary):
		var val: Variant = in_buf.pop_front()
		push_output_at_port(primary, val)
		_rr_counter = (_rr_counter + 1) % period
		status = Status.RUNNING
		status_message = ""
		return true
	elif can_push_output_at_port(secondary):
		var val: Variant = in_buf.pop_front()
		push_output_at_port(secondary, val)
		_rr_counter = (_rr_counter + 1) % period
		status = Status.RUNNING
		status_message = ""
		return true

	status = Status.BLOCKED
	status_message = "Both outputs full"
	return false


func _tick_merger() -> bool:
	var in_ports := get_input_port_indices()
	var out_ports := get_output_port_indices()
	if in_ports.is_empty() or out_ports.is_empty():
		status = Status.IDLE
		return false
	var out_idx := out_ports[0]
	if not can_push_output_at_port(out_idx):
		status = Status.BLOCKED
		status_message = "Output full"
		return false

	for offset in range(in_ports.size()):
		var pick := (_rr_counter + offset) % in_ports.size()
		var p_idx := in_ports[pick]
		var in_buf: Array = input_buffers[p_idx]
		if not in_buf.is_empty():
			var val: Variant = in_buf.pop_front()
			push_output_at_port(out_idx, val)
			_rr_counter = (pick + 1) % in_ports.size()
			status = Status.RUNNING
			status_message = ""
			return true

	status = Status.STARVED
	status_message = "Waiting for input"
	return false


func _tick_filter() -> bool:
	var in_ports := get_input_port_indices()
	var out_ports := get_output_port_indices()
	if in_ports.is_empty() or out_ports.size() < 2:
		status = Status.IDLE
		return false
	var in_buf: Array = input_buffers[in_ports[0]]
	if in_buf.is_empty():
		status = Status.STARVED
		status_message = "Waiting for input"
		return false

	var mv: MathValue = in_buf[0] as MathValue
	if mv == null:
		in_buf.pop_front()
		return false

	var passed := _evaluate_predicate(mv)
	var target_out := out_ports[0] if passed else out_ports[1]
	if not can_push_output_at_port(target_out):
		status = Status.BLOCKED
		status_message = "Branch output full"
		return false

	in_buf.pop_front()
	push_output_at_port(target_out, mv)
	status = Status.RUNNING
	status_message = ""
	return true


func _tick_buffer() -> bool:
	var in_ports := get_input_port_indices()
	var out_ports := get_output_port_indices()
	if in_ports.is_empty() or out_ports.is_empty():
		status = Status.IDLE
		return false
	var in_buf: Array = input_buffers[in_ports[0]]
	var out_idx := out_ports[0]
	if in_buf.is_empty():
		status = Status.IDLE if output_buffers[out_idx].is_empty() else Status.RUNNING
		return false
	if not can_push_output_at_port(out_idx):
		status = Status.BLOCKED
		status_message = "Buffer full"
		return false

	var val: Variant = in_buf.pop_front()
	push_output_at_port(out_idx, val)
	status = Status.RUNNING
	status_message = ""
	return true


func _tick_duplicator() -> bool:
	var in_ports := get_input_port_indices()
	var out_ports := get_output_port_indices()
	if in_ports.is_empty() or out_ports.size() < 2:
		status = Status.IDLE
		return false
	var in_buf: Array = input_buffers[in_ports[0]]
	if in_buf.is_empty():
		status = Status.STARVED
		status_message = "Waiting for input"
		return false
	if not can_push_output_at_port(out_ports[0]) or not can_push_output_at_port(out_ports[1]):
		status = Status.BLOCKED
		status_message = "Outputs full"
		return false

	var mv: MathValue = in_buf.pop_front() as MathValue
	if mv == null:
		return false
	push_output_at_port(out_ports[0], mv.duplicate_val())
	push_output_at_port(out_ports[1], mv.duplicate_val())
	status = Status.RUNNING
	status_message = ""
	return true


func _evaluate_predicate(mv: MathValue) -> bool:
	match predicate:
		"is_error":
			return mv.is_error()
		"is_int":
			return mv.is_int()
		"is_prime":
			return mv.is_prime()
		"is_even":
			return mv.is_even()
		_:
			if mv.is_error():
				return false
			if _compare_mv == null:
				_compare_mv = MathValue.parse_literal(compare_value_str)
			if _compare_mv == null or _compare_mv.is_error():
				return false
			var cmp := mv.compare_to(_compare_mv)
			match predicate:
				"<": return cmp < 0
				"<=": return cmp <= 0
				"==": return mv.equals(_compare_mv)
				"!=": return not mv.equals(_compare_mv)
				">": return cmp > 0
				">=": return cmp >= 0
				_: return false


func _get_display_symbol() -> String:
	match route_mode:
		"SPLITTER": return "SPLIT"
		"MERGER": return "MERGE"
		"FILTER":
			if predicate.begins_with("is_"):
				return predicate.substr(3).to_upper() + "?"
			return predicate + compare_value_str
		"BUFFER": return "BUF"
		"DUPLICATOR": return "2×"
		_: return route_mode


func _get_display_subtitle() -> String:
	match route_mode:
		"SPLITTER":
			return "%d:%d" % [ratio_a, ratio_b]
		"BUFFER":
			var total := 0
			for b in input_buffers:
				total += b.size()
			for b in output_buffers:
				total += b.size()
			return "%d/32" % total
		_:
			return ""


func serialize_state() -> Dictionary:
	var d := super.serialize_state()
	d["route_mode"] = route_mode
	d["ratio_a"] = ratio_a
	d["ratio_b"] = ratio_b
	d["rr_counter"] = _rr_counter
	d["predicate"] = predicate
	d["compare_value"] = compare_value_str
	return d


func deserialize_state(data: Dictionary) -> void:
	super.deserialize_state(data)
	route_mode = String(data.get("route_mode", route_mode)).to_upper()
	ratio_a = maxi(1, int(data.get("ratio_a", ratio_a)))
	ratio_b = maxi(1, int(data.get("ratio_b", ratio_b)))
	_rr_counter = int(data.get("rr_counter", 0))
	predicate = String(data.get("predicate", predicate))
	compare_value_str = String(data.get("compare_value", compare_value_str))
	_compare_mv = MathValue.parse_literal(compare_value_str)
	queue_redraw()


func get_inspector_info() -> Dictionary:
	var info := super.get_inspector_info()
	info["route_mode"] = route_mode
	info["ratio_a"] = ratio_a
	info["ratio_b"] = ratio_b
	info["predicate"] = predicate
	info["compare_value"] = compare_value_str
	return info
