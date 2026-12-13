extends BuildingBase
class_name OperatorMachine

var op: String = "ADD" # ADD, SUB, NEG, MUL, DIV, MOD, POW, SQRT, GCD
var div_mode: String = "rational" # "rational" | "divmod"
var last_result_str: String = ""
var _cached_dial_ticks: PackedVector2Array = PackedVector2Array()


func _on_setup() -> void:
	_rebuild_dial_ticks(_cached_well_rect)


func _rebuild_dial_ticks(well_rect: Rect2) -> void:
	var c := well_rect.get_center()
	var dial_r := minf(well_rect.size.x, well_rect.size.y) * 0.34
	var inner_r := dial_r - 1.5
	_cached_dial_ticks = PackedVector2Array([
		c + Vector2(inner_r, 0.0), c + Vector2(dial_r, 0.0),
		c + Vector2(0.0, inner_r), c + Vector2(0.0, dial_r),
		c + Vector2(-inner_r, 0.0), c + Vector2(-dial_r, 0.0),
		c + Vector2(0.0, -inner_r), c + Vector2(0.0, -dial_r),
	])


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
			status_message = ThemePal.format_error_hiccup(res, BuildingBase.cached_nerdy_mode)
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
				var err_mv: MathValue = q if q.is_error() else r
				status_message = ThemePal.format_error_hiccup(err_mv, BuildingBase.cached_nerdy_mode)
			push_output_at_port(out_ports[0], q)
			push_output_at_port(out_ports[1], r)
		else:
			var res := _eval_binary(a, b)
			last_result_str = res.display_short(6)
			if res.is_error():
				status = Status.ERROR
				status_message = ThemePal.format_error_hiccup(res, BuildingBase.cached_nerdy_mode)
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
		"SUB": return "−"
		"NEG": return "−x"
		"MUL": return "×"
		"DIV": return "÷" if div_mode == "rational" else "Q/R"
		"MOD": return "%"
		"POW": return "aᵇ"
		"SQRT": return "√"
		"GCD": return "gcd" if BuildingBase.cached_nerdy_mode else "⊞"
		_: return op


func _get_display_subtitle() -> String:
	return last_result_str


func _draw_machine_interior(well_rect: Rect2, accent: Color, font: Font) -> void:
	var c := well_rect.get_center()
	var dial_r := minf(well_rect.size.x, well_rect.size.y) * 0.34
	var flash := clampf(_emit_flash, 0.0, 1.0)
	var is_err := (status == Status.ERROR)
	var ring_tint := ThemePal.STATUS_ERROR if is_err else accent

	# Subtle radial algebraic dial plate
	draw_circle(c, dial_r, Color(0.035, 0.065, 0.125, 0.96))
	if flash > 0.01:
		draw_circle(c, dial_r, Color(ring_tint.r, ring_tint.g, ring_tint.b, 0.28 * flash))
	draw_arc(c, dial_r, 0.0, TAU, 32, Color(ring_tint.r, ring_tint.g, ring_tint.b, 0.35 + 0.35 * flash), 0.9, true)

	# 4 delicate cardinal dial ticks (batched draw_multiline)
	if _cached_dial_ticks.is_empty():
		_rebuild_dial_ticks(well_rect)
	draw_multiline(_cached_dial_ticks, Color(ring_tint.r, ring_tint.g, ring_tint.b, 0.55), 0.85)

	# Sweeping radial cycle_progress arc around the dial
	var prog_r := dial_r + 1.35
	draw_arc(c, prog_r, 0.0, TAU, 32, Color(ring_tint.r, ring_tint.g, ring_tint.b, 0.14), 1.3, true)
	if _visual_progress > 0.01:
		var a0 := -PI * 0.5
		var a1 := a0 + TAU * clampf(_visual_progress, 0.0, 1.0)
		var arc_col := ring_tint.lightened(0.22 * flash)
		draw_arc(c, prog_r, a0, a1, maxi(8, int(_visual_progress * 32.0)), arc_col, 1.55, true)
		var tip := c + Vector2(cos(a1), sin(a1)) * prog_r
		draw_circle(tip, 1.25, ThemePal.TEXT_PRIMARY)

	# Crisp Unicode math operator glyph
	if font != null:
		var sym := _get_display_symbol()
		var fsize := 12
		if sym.length() >= 3:
			fsize = 8
		elif sym.length() == 2:
			fsize = 10
		var y_off := -1.2 if op == "DIV" else 0.0
		var sym_col := ThemePal.TEXT_PRIMARY.lerp(ring_tint.lightened(0.45), flash * 0.45)
		_draw_centered_text(font, c + Vector2(0.0, y_off), sym, fsize, sym_col, true)

		# Dual Q/R mode indicator badge on Quotient Press (Divider)
		if op == "DIV":
			var badge_txt := "Q·R" if div_mode == "divmod" else "a/b"
			var badge_col := ThemePal.PORT_OUTPUT if div_mode == "divmod" else accent.lightened(0.28)
			_draw_centered_text(font, Vector2(c.x, well_rect.end.y - 2.6), badge_txt, 6, badge_col, true)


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
