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

# Cached static interior geometry (rebuilt on setup)
var _routing_cache_ready: bool = false
var _filter_diamond_poly: PackedVector2Array = PackedVector2Array()
var _filter_diamond_outline: PackedVector2Array = PackedVector2Array()
var _filter_p_true: Vector2 = Vector2.ZERO
var _filter_p_false: Vector2 = Vector2.ZERO
var _buffer_vault_rect: Rect2 = Rect2()
var _buffer_vault_poly: PackedVector2Array = PackedVector2Array()
var _buffer_vault_outline: PackedVector2Array = PackedVector2Array()
var _buffer_vault_ticks: PackedVector2Array = PackedVector2Array()
var _split_p_in: Vector2 = Vector2.ZERO
var _split_p_mid: Vector2 = Vector2.ZERO
var _split_p_o1: Vector2 = Vector2.ZERO
var _split_p_o2: Vector2 = Vector2.ZERO
var _merge_p_i1: Vector2 = Vector2.ZERO
var _merge_p_i2: Vector2 = Vector2.ZERO
var _merge_p_mid: Vector2 = Vector2.ZERO
var _merge_p_out: Vector2 = Vector2.ZERO
var _dup_p_in: Vector2 = Vector2.ZERO
var _dup_p_mid: Vector2 = Vector2.ZERO
var _dup_p_o1: Vector2 = Vector2.ZERO
var _dup_p_o2: Vector2 = Vector2.ZERO
var _dup_m_a: Vector2 = Vector2.ZERO
var _dup_m_b: Vector2 = Vector2.ZERO


func _on_setup() -> void:
	_compare_mv = MathValue.parse_literal(compare_value_str)
	_rebuild_routing_cache(_cached_well_rect)


func _rebuild_routing_cache(well_rect: Rect2) -> void:
	var c := well_rect.get_center()
	# Filter diamond
	var r := 7.0
	_filter_diamond_poly = PackedVector2Array([
		c + Vector2(0.0, -r),
		c + Vector2(r, 0.0),
		c + Vector2(0.0, r),
		c + Vector2(-r, 0.0),
	])
	_filter_diamond_outline = _make_closed_polyline(_filter_diamond_poly)
	_filter_p_true = _rot_pt(c, Vector2(7.5, -5.5))
	_filter_p_false = _rot_pt(c, Vector2(7.5, 5.5))

	# Buffer vault
	_buffer_vault_rect = Rect2(c.x - 5.5, c.y - 8.5, 11.0, 17.0)
	_buffer_vault_poly = ThemePal.rounded_rect_points(_buffer_vault_rect, 1.5, 4)
	_buffer_vault_outline = _make_closed_polyline(_buffer_vault_poly)
	var vticks := PackedVector2Array()
	for frac: float in [0.25, 0.5, 0.75]:
		var ty: float = _buffer_vault_rect.end.y - _buffer_vault_rect.size.y * frac
		vticks.append(Vector2(_buffer_vault_rect.position.x - 2.0, ty))
		vticks.append(Vector2(_buffer_vault_rect.position.x, ty))
		vticks.append(Vector2(_buffer_vault_rect.end.x, ty))
		vticks.append(Vector2(_buffer_vault_rect.end.x + 2.0, ty))
	_buffer_vault_ticks = vticks

	# Rotated splitter / merger / duplicator endpoints
	_split_p_in = _rot_pt(c, Vector2(-9.5, -4.5))
	_split_p_mid = _rot_pt(c, Vector2(-1.5, -1.0))
	_split_p_o1 = _rot_pt(c, Vector2(9.5, -4.5))
	_split_p_o2 = _rot_pt(c, Vector2(9.5, 5.0))

	_merge_p_i1 = _rot_pt(c, Vector2(-9.5, -4.5))
	_merge_p_i2 = _rot_pt(c, Vector2(-9.5, 5.0))
	_merge_p_mid = _rot_pt(c, Vector2(1.5, -1.0))
	_merge_p_out = _rot_pt(c, Vector2(9.5, -4.5))

	_dup_p_in = _rot_pt(c, Vector2(-9.5, -4.0))
	_dup_p_mid = _rot_pt(c, Vector2(-0.5, -0.5))
	_dup_p_o1 = _rot_pt(c, Vector2(9.5, -4.5))
	_dup_p_o2 = _rot_pt(c, Vector2(9.5, 5.0))
	_dup_m_a = _rot_pt(c, Vector2(-2.2, -6.5))
	_dup_m_b = _rot_pt(c, Vector2(2.2, 6.5))
	_routing_cache_ready = true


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


func _rot_pt(c: Vector2, local_v: Vector2) -> Vector2:
	var ang := float(posmod(rotation_steps, 4)) * (PI * 0.5)
	return c + local_v.rotated(ang)


func _draw_machine_interior(well_rect: Rect2, accent: Color, font: Font) -> void:
	if not _routing_cache_ready:
		_rebuild_routing_cache(well_rect)
	var c := well_rect.get_center()
	var flash := clampf(_emit_flash, 0.0, 1.0)
	var glow_col := Color(accent.r, accent.g, accent.b, 0.25 + 0.30 * flash)
	var line_col := accent.lightened(0.15 + 0.25 * flash)

	match route_mode:
		"SPLITTER":
			# Bifurcator Y-fork aligned with machine rotation (precomputed points)
			draw_line(_split_p_in, _split_p_mid, glow_col, 3.2)
			draw_line(_split_p_mid, _split_p_o1, glow_col, 3.0)
			draw_line(_split_p_mid, _split_p_o2, glow_col, 3.0)
			draw_line(_split_p_in, _split_p_mid, line_col, 1.4)
			draw_line(_split_p_mid, _split_p_o1, line_col, 1.35)
			draw_line(_split_p_mid, _split_p_o2, line_col, 1.35)
			draw_circle(_split_p_mid, 2.4, ThemePal.SOCKET_WELL)
			draw_circle(_split_p_mid, 1.5, line_col)
			if status == Status.RUNNING or flash > 0.05:
				var t := fmod(_anim_phase * 1.4, 1.0)
				var branch_end := _split_p_o1 if (_rr_counter % 2 == 0) else _split_p_o2
				var pip := _split_p_in.lerp(_split_p_mid, t * 2.0) if t < 0.5 else _split_p_mid.lerp(branch_end, (t - 0.5) * 2.0)
				draw_circle(pip, 1.6, ThemePal.TEXT_PRIMARY)
			if font != null and (ratio_a != 1 or ratio_b != 1):
				_draw_centered_text(font, Vector2(c.x, well_rect.end.y - 3.2), "%d:%d" % [ratio_a, ratio_b], 6, ThemePal.TEXT_PRIMARY, true)

		"MERGER":
			# Confluence reverse-Y aligned with machine rotation (precomputed points)
			draw_line(_merge_p_i1, _merge_p_mid, glow_col, 3.0)
			draw_line(_merge_p_i2, _merge_p_mid, glow_col, 3.0)
			draw_line(_merge_p_mid, _merge_p_out, glow_col, 3.2)
			draw_line(_merge_p_i1, _merge_p_mid, line_col, 1.35)
			draw_line(_merge_p_i2, _merge_p_mid, line_col, 1.35)
			draw_line(_merge_p_mid, _merge_p_out, line_col, 1.4)
			draw_circle(_merge_p_mid, 2.4, ThemePal.SOCKET_WELL)
			draw_circle(_merge_p_mid, 1.5, line_col)
			if status == Status.RUNNING or flash > 0.05:
				var t := fmod(_anim_phase * 1.4, 1.0)
				var start_pt := _merge_p_i1 if (_rr_counter % 2 == 0) else _merge_p_i2
				var pip := start_pt.lerp(_merge_p_mid, t * 2.0) if t < 0.5 else _merge_p_mid.lerp(_merge_p_out, (t - 0.5) * 2.0)
				draw_circle(pip, 1.6, ThemePal.TEXT_PRIMARY)

		"FILTER":
			# Predicate Sieve diamond lens + ⊤ / ⊥ indicators (cached polygons)
			draw_colored_polygon(_filter_diamond_poly, Color(0.04, 0.12, 0.14, 0.95).lerp(accent, 0.16 * flash))
			draw_polyline(_filter_diamond_outline, line_col, 1.25, true)
			# True (⊤ emerald) and False (⊥ coral) branch indicator dots
			draw_circle(_filter_p_true, 1.7, ThemePal.STATUS_RUNNING)
			draw_circle(_filter_p_false, 1.7, ThemePal.STATUS_ERROR)
			if font != null:
				var nerdy := BuildingBase.cached_nerdy_mode
				var p_txt := ""
				match predicate:
					"is_prime": p_txt = "ℙ?" if nerdy else "★?"
					"is_even": p_txt = "2n" if nerdy else "2·4"
					"is_int": p_txt = "ℤ?" if nerdy else "1·2"
					"is_error": p_txt = "∅?" if nerdy else "✨?"
					_: p_txt = (predicate + compare_value_str).left(4)
				_draw_centered_text(font, c, p_txt, 6, ThemePal.TEXT_PRIMARY, true)

		"BUFFER":
			# Accumulator Vault with live vertical fill bar meter (0..32, cached vault polygon)
			var total := 0
			for b in input_buffers:
				total += b.size()
			for b in output_buffers:
				total += b.size()
			var ratio := clampf(float(total) / 32.0, 0.0, 1.0)
			var vault := _buffer_vault_rect
			draw_colored_polygon(_buffer_vault_poly, ThemePal.SOCKET_WELL)
			draw_polyline(_buffer_vault_outline, Color(accent.r, accent.g, accent.b, 0.55), 1.0, true)
			if ratio > 0.005:
				var inner_h := (vault.size.y - 2.0) * ratio
				var fill_rect := Rect2(vault.position.x + 1.0, vault.end.y - 1.0 - inner_h, vault.size.x - 2.0, inner_h)
				var fill_col := accent.lerp(ThemePal.ACCENT_SOURCES, clampf((ratio - 0.65) / 0.35, 0.0, 1.0))
				draw_rect(fill_rect, Color(fill_col.r, fill_col.g, fill_col.b, 0.78), true)
				draw_line(
					Vector2(fill_rect.position.x, fill_rect.position.y),
					Vector2(fill_rect.end.x, fill_rect.position.y),
					ThemePal.TEXT_PRIMARY,
					1.0
				)
			# Brass graduation ticks at 25%, 50%, 75% (batched single draw_multiline)
			draw_multiline(_buffer_vault_ticks, ThemePal.BRASS_TICK, 0.8)
			if font != null:
				_draw_centered_text(font, c, str(total), 7, ThemePal.TEXT_PRIMARY, true)

		"DUPLICATOR":
			# Identity Mirror: crystalline twin-prism reflection (precomputed points)
			var prism_col := ThemePal.ACCENT_FORMULAS.lerp(accent, 0.5 + 0.35 * sin(_anim_phase * 2.4))
			draw_line(_dup_p_in, _dup_p_mid, Color(accent.r, accent.g, accent.b, 0.85), 1.35)
			draw_line(_dup_p_mid, _dup_p_o1, line_col, 1.35)
			draw_line(_dup_p_mid, _dup_p_o2, prism_col.lightened(0.20), 1.35)
			# Angled mirror prism bar
			draw_line(_dup_m_a, _dup_m_b, Color(prism_col.r, prism_col.g, prism_col.b, 0.35 + 0.35 * flash), 4.0)
			draw_line(_dup_m_a, _dup_m_b, ThemePal.TEXT_PRIMARY.lerp(prism_col, 0.35), 1.5)
			if font != null:
				_draw_centered_text(font, Vector2(c.x, well_rect.end.y - 3.2), "2×", 6, prism_col.lightened(0.35), true)

		_:
			super._draw_machine_interior(well_rect, accent, font)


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
