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

# Cached static interior geometry (rebuilt on setup/tier change)
var _formula_cache_ready: bool = false
var _cached_screen_rect: Rect2 = Rect2()
var _cached_screen_poly: PackedVector2Array = PackedVector2Array()
var _cached_screen_outline: PackedVector2Array = PackedVector2Array()
var _cached_bar_rect: Rect2 = Rect2()
var _cached_bus_traces: Array[Dictionary] = []
var _cached_tier_pips: Array[Dictionary] = []
var _cached_expr_clean: String = "f(a,b)"


func _on_setup() -> void:
	_rebuild_formula_draw_cache(_cached_well_rect)
	compile_expression(expression)


func _rebuild_formula_draw_cache(well_rect: Rect2) -> void:
	var fp := get_effective_footprint()
	var half := Vector2(fp) * (float(TILE_SIZE) * 0.5)
	var pad_x := 6.0 if fp.x <= 3 else 7.5
	var top_pad := 7.2 if fp.x <= 3 else 8.5
	var bot_pad := 3.5 if fp.x <= 3 else 5.0
	_cached_screen_rect = Rect2(
		well_rect.position.x + pad_x,
		well_rect.position.y + top_pad,
		well_rect.size.x - pad_x * 2.0,
		well_rect.size.y - top_pad - bot_pad
	)
	_cached_screen_poly = ThemePal.rounded_rect_points(_cached_screen_rect, 2.2, 4)
	_cached_screen_outline = _make_closed_polyline(_cached_screen_poly)

	var bar_margin := 2.2
	_cached_bar_rect = Rect2(
		_cached_screen_rect.position.x + bar_margin,
		_cached_screen_rect.end.y - 3.2,
		_cached_screen_rect.size.x - bar_margin * 2.0,
		1.8
	)

	_cached_bus_traces.clear()
	if definition != null:
		var in_idx := 0
		for i in range(definition.ports.size()):
			var p := definition.ports[i]
			var lt := get_port_local_tile(i)
			var facing := get_port_world_facing(i)
			var fvec := Vector2(facing)
			var tile_center := -half + (Vector2(lt) + Vector2(0.5, 0.5)) * float(TILE_SIZE)
			var port_inner := tile_center + fvec * (float(TILE_SIZE) * 0.5 - 4.2)
			var clamped_target := Vector2(
				clampf(port_inner.x, _cached_screen_rect.position.x, _cached_screen_rect.end.x),
				clampf(port_inner.y, _cached_screen_rect.position.y, _cached_screen_rect.end.y)
			)
			var is_in := (p.role == PortDef.Role.INPUT)
			_cached_bus_traces.append({
				"port_idx": i,
				"is_input": is_in,
				"in_idx": in_idx,
				"port_inner": port_inner,
				"clamped_target": clamped_target,
			})
			if is_in:
				in_idx += 1

	_rebuild_tier_pips(well_rect)
	_refresh_expr_clean()
	_formula_cache_ready = true


func _rebuild_tier_pips(well_rect: Rect2) -> void:
	_cached_tier_pips.clear()
	var sc := _cached_screen_rect.get_center()
	var pip_count := clampi(tier, 1, 3)
	var pip_spacing := 6.5
	var pip_y := well_rect.position.y + 3.6
	var pip_start_x := sc.x - float(pip_count - 1) * pip_spacing * 0.5
	for k in range(pip_count):
		var px := pip_start_x + float(k) * pip_spacing
		var pp := Vector2(px, pip_y)
		var pip_d := PackedVector2Array([
			pp + Vector2(0.0, -1.7),
			pp + Vector2(2.1, 0.0),
			pp + Vector2(0.0, 1.7),
			pp + Vector2(-2.1, 0.0),
		])
		_cached_tier_pips.append({"pos": pp, "poly": pip_d})


func _refresh_expr_clean() -> void:
	var fp := get_effective_footprint()
	var max_chars := 7 if fp.x <= 3 else 11
	var expr_clean := expression.strip_edges().replace(" ", "")
	if expr_clean == "":
		expr_clean = "f(a,b)"
	elif expr_clean.length() > max_chars:
		expr_clean = expr_clean.left(max_chars - 1) + "…"
	_cached_expr_clean = expr_clean


func _notify_compute_changed() -> void:
	var p := get_parent()
	if p != null and p.has_method("invalidate_compute_cache"):
		p.invalidate_compute_cache()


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
	_refresh_expr_clean()
	if not program.is_valid:
		status = Status.ERROR
		status_message = program.error_message
	else:
		status = Status.IDLE
		status_message = ""
	_notify_compute_changed()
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
		status_message = ThemePal.format_error_hiccup(result, BuildingBase.cached_nerdy_mode)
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


func _get_normalized_cycle_progress() -> float:
	var needed := float(maxi(1, get_effective_cycle_ticks()))
	return clampf(cycle_progress / needed, 0.0, 1.0)


func _draw_machine_interior(well_rect: Rect2, accent: Color, font: Font) -> void:
	if not _formula_cache_ready:
		_rebuild_formula_draw_cache(well_rect)
	var fp := get_effective_footprint()
	var flash := clampf(_emit_flash, 0.0, 1.0)
	var is_valid_prog := (program != null and program.is_valid and not _halted_on_error)
	var screen_accent := accent if is_valid_prog else ThemePal.STATUS_ERROR
	var screen_rect := _cached_screen_rect
	var sc := screen_rect.get_center()

	# Subtle bus traces from each port edge into the display screen (precomputed endpoints)
	var mask := program.used_vars_mask if (program != null and program.is_valid) else 0
	for tr in _cached_bus_traces:
		var trace_col := Color(0.24, 0.34, 0.48, 0.35)
		if tr["is_input"]:
			if (mask & (1 << int(tr["in_idx"]))) != 0:
				var in_buf: Array = input_buffers[int(tr["port_idx"])]
				var boost := 0.35 if not in_buf.is_empty() else 0.0
				trace_col = Color(ThemePal.PORT_INPUT.r, ThemePal.PORT_INPUT.g, ThemePal.PORT_INPUT.b, 0.55 + boost)
		else:
			trace_col = Color(ThemePal.PORT_OUTPUT.r, ThemePal.PORT_OUTPUT.g, ThemePal.PORT_OUTPUT.b, 0.55 + 0.40 * flash)
		draw_line(tr["port_inner"], tr["clamped_target"], trace_col, 1.2)
		draw_circle(tr["clamped_target"], 1.2, trace_col)

	# Glowing Tier Pips (I / II / III) along top of well (cached polygons)
	if _cached_tier_pips.size() != clampi(tier, 1, 3):
		_rebuild_tier_pips(well_rect)
	var pip_glow := Color(accent.r, accent.g, accent.b, 0.24)
	var pip_fill := accent.lightened(0.25 + 0.25 * flash)
	for pip in _cached_tier_pips:
		draw_circle(pip["pos"], 2.5, pip_glow)
		draw_colored_polygon(pip["poly"], pip_fill)

	# Display Screen housing (cached polygon + outline)
	var screen_fill := Color(0.03, 0.045, 0.10, 0.98).lerp(screen_accent, 0.12 * flash)
	var screen_border := screen_accent.lightened(0.25 * flash)
	draw_colored_polygon(_cached_screen_poly, screen_fill)
	draw_polyline(_cached_screen_outline, Color(screen_border.r, screen_border.g, screen_border.b, 0.82), 1.0, true)

	# Subtle inner top glass glint
	draw_line(
		Vector2(screen_rect.position.x + 2.0, screen_rect.position.y + 1.2),
		Vector2(screen_rect.end.x - 2.0, screen_rect.position.y + 1.2),
		Color(screen_accent.r, screen_accent.g, screen_accent.b, 0.22),
		1.0
	)

	# Active formula expression & live output readout
	if font != null:
		var expr_size := 7 if fp.x <= 3 else 8
		var expr_y := screen_rect.position.y + screen_rect.size.y * 0.34
		_draw_centered_text(font, Vector2(sc.x, expr_y), _cached_expr_clean, expr_size, ThemePal.TEXT_PRIMARY, false)

		var sub_txt := ""
		var sub_col := accent.lightened(0.32)
		if not is_valid_prog:
			sub_txt = "ERR" if BuildingBase.cached_nerdy_mode else "FIX?"
			sub_col = ThemePal.STATUS_ERROR
		elif last_result_str != "":
			sub_txt = "⇒ " + last_result_str.left(6)
		else:
			match max_vars:
				2: sub_txt = "f(a,b)"
				3: sub_txt = "f(a,b,c)"
				_: sub_txt = "f(a..d)"
			sub_col = ThemePal.TEXT_MUTED
		var sub_y := screen_rect.position.y + screen_rect.size.y * 0.68
		_draw_centered_text(font, Vector2(sc.x, sub_y), sub_txt, 6 if fp.x <= 3 else 7, sub_col, false)

	# Sweeping synthesis progress bar along bottom inner edge of screen
	var bar_rect := _cached_bar_rect
	draw_rect(bar_rect, Color(screen_accent.r, screen_accent.g, screen_accent.b, 0.16), true)
	if _visual_progress > 0.01:
		var fill_w := bar_rect.size.x * clampf(_visual_progress, 0.0, 1.0)
		draw_rect(Rect2(bar_rect.position, Vector2(fill_w, bar_rect.size.y)), screen_accent.lightened(0.20), true)
		draw_circle(Vector2(bar_rect.position.x + fill_w, bar_rect.position.y + bar_rect.size.y * 0.5), 1.2, ThemePal.TEXT_PRIMARY)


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
