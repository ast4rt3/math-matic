extends BuildingBase
class_name StreamMachine

const VALID_MODES: Array[String] = ["delta", "integral", "mean", "min", "max", "memory"]
const MAX_SPARKLINE: int = 16

var stream_mode: String = "delta" # delta | integral | mean | min | max | memory
var window: int = 4
var seed_value: int = 1

var running_total: MathValue = MathValue.from_int(0)
var last_input: MathValue = null
var last_result_str: String = ""

var _window_values: Array[MathValue] = []
var _memory_emitted_seed: bool = false
var _history: Array[float] = []

# Cached static interior geometry & reusable sparkline buffer
var _stream_cache_ready: bool = false
var _cached_screen_rect: Rect2 = Rect2()
var _cached_screen_poly: PackedVector2Array = PackedVector2Array()
var _cached_screen_outline: PackedVector2Array = PackedVector2Array()
var _cached_plot_rect: Rect2 = Rect2()
var _sparkline_pts: PackedVector2Array = PackedVector2Array()


func _on_setup() -> void:
	_rebuild_stream_cache(_cached_well_rect)


func _rebuild_stream_cache(well_rect: Rect2) -> void:
	_cached_screen_rect = well_rect.grow(-1.4)
	_cached_screen_poly = ThemePal.rounded_rect_points(_cached_screen_rect, 1.8, 4)
	_cached_screen_outline = _make_closed_polyline(_cached_screen_poly)
	_cached_plot_rect = Rect2(
		_cached_screen_rect.position.x + 1.8,
		_cached_screen_rect.position.y + 2.2,
		_cached_screen_rect.size.x - 3.6,
		_cached_screen_rect.size.y * 0.56
	)
	_stream_cache_ready = true


func apply_config(cfg: Dictionary) -> void:
	if cfg.has("stream_mode"):
		var m := String(cfg["stream_mode"]).to_lower()
		if m in VALID_MODES:
			stream_mode = m
	if cfg.has("window"):
		window = clampi(int(cfg["window"]), 2, 16)
	if cfg.has("seed"):
		seed_value = int(cfg["seed"])
	elif cfg.has("seed_value"):
		seed_value = int(cfg["seed_value"])
	reset_state()


func set_stream_mode(m: String) -> void:
	var low := m.to_lower()
	if low in VALID_MODES and low != stream_mode:
		stream_mode = low
		reset_state()


func set_window(w: int) -> void:
	window = clampi(w, 2, 16)
	while _window_values.size() > window:
		_window_values.pop_front()
	queue_redraw()


func set_seed_value(s: int) -> void:
	seed_value = s
	if not _memory_emitted_seed:
		queue_redraw()


func reset_state() -> void:
	running_total = MathValue.from_int(0)
	last_input = null
	_window_values.clear()
	_memory_emitted_seed = false
	_history.clear()
	last_result_str = ""
	cycle_progress = 0.0
	status = Status.IDLE
	status_message = ""
	_redraw_dirty = true
	queue_redraw()


func _record_sparkline(mv: MathValue) -> void:
	if mv == null or mv.is_error():
		return
	var fv := mv.to_float()
	if is_nan(fv) or is_inf(fv):
		return
	_history.append(fv)
	if _history.size() > MAX_SPARKLINE:
		_history.pop_front()


func _on_sim_tick(_tick: int, efficiency: float) -> void:
	var in_ports := get_input_port_indices()
	var out_ports := get_output_port_indices()
	if out_ports.is_empty():
		status = Status.IDLE
		return
	var out_idx := out_ports[0]

	var needed := float(maxi(1, definition.base_cycle_ticks if definition != null else 8))

	# Memory Step self-starts by emitting seed_value on its very first cycle even without an input!
	if stream_mode == "memory" and not _memory_emitted_seed:
		if not can_push_output_at_port(out_idx):
			status = Status.BLOCKED
			status_message = "Output belt full"
			return
		cycle_progress += maxf(0.05, efficiency)
		status = Status.RUNNING
		status_message = ""
		if cycle_progress < needed:
			return
		cycle_progress -= needed
		_memory_emitted_seed = true
		var seed_mv := MathValue.from_int(seed_value, 1)
		last_result_str = seed_mv.display_short(6)
		_record_sparkline(seed_mv)
		push_output_at_port(out_idx, seed_mv)
		return

	if in_ports.is_empty() or input_buffers[in_ports[0]].is_empty():
		status = Status.STARVED
		status_message = "Waiting for belt"
		return

	if not can_push_output_at_port(out_idx):
		status = Status.BLOCKED
		status_message = "Output belt full"
		return

	cycle_progress += maxf(0.05, efficiency)
	status = Status.RUNNING
	status_message = ""
	if cycle_progress < needed:
		return
	cycle_progress -= needed

	var x: MathValue = input_buffers[in_ports[0]].pop_front() as MathValue
	if x == null:
		return

	if x.is_error():
		last_result_str = x.display_short(6)
		status = Status.ERROR
		status_message = ThemePal.format_error_hiccup(x, BuildingBase.cached_nerdy_mode)
		push_output_at_port(out_idx, x)
		return

	var res: MathValue = _process_sample(x)
	last_result_str = res.display_short(6)
	if res.is_error():
		status = Status.ERROR
		status_message = ThemePal.format_error_hiccup(res, BuildingBase.cached_nerdy_mode)
	else:
		_record_sparkline(res)
	push_output_at_port(out_idx, res)


func _process_sample(x: MathValue) -> MathValue:
	match stream_mode:
		"delta":
			var prev: MathValue = last_input if last_input != null else MathValue.from_int(0)
			last_input = x.duplicate_val()
			return MathValue.sub(x, prev)

		"integral":
			if running_total == null:
				running_total = MathValue.from_int(0)
			running_total = MathValue.add(running_total, x)
			return running_total.duplicate_val()

		"mean":
			_push_window(x)
			var total := MathValue.from_int(0)
			for v in _window_values:
				total = MathValue.add(total, v)
			return MathValue.div(total, MathValue.from_int(_window_values.size()))

		"min":
			_push_window(x)
			var best: MathValue = _window_values[0]
			for i in range(1, _window_values.size()):
				if _window_values[i].compare_to(best) < 0:
					best = _window_values[i]
			var out_min := best.duplicate_val()
			out_min.complexity = maxi(out_min.complexity, 2)
			return out_min

		"max":
			_push_window(x)
			var best_hi: MathValue = _window_values[0]
			for i in range(1, _window_values.size()):
				if _window_values[i].compare_to(best_hi) > 0:
					best_hi = _window_values[i]
			var out_max := best_hi.duplicate_val()
			out_max.complexity = maxi(out_max.complexity, 2)
			return out_max

		"memory":
			last_input = x.duplicate_val()
			var delayed := x.duplicate_val()
			delayed.complexity = maxi(delayed.complexity, 1)
			return delayed

		_:
			return x.duplicate_val()


func _push_window(x: MathValue) -> void:
	_window_values.append(x.duplicate_val())
	var cap := maxi(1, window)
	while _window_values.size() > cap:
		_window_values.pop_front()


func _get_display_symbol() -> String:
	var nerdy := BuildingBase.cached_nerdy_mode
	match stream_mode:
		"delta":
			return "Δx" if nerdy else "↗"
		"integral":
			return "Σx" if nerdy else "∑"
		"mean":
			return "μ" if nerdy else "≈"
		"min":
			return "min" if nerdy else "▼"
		"max":
			return "max" if nerdy else "▲"
		"memory":
			return "z⁻¹" if nerdy else "⏱"
		_:
			return "~"


func _get_display_subtitle() -> String:
	if last_result_str != "":
		return last_result_str
	if stream_mode == "memory":
		return "s=%d" % seed_value
	return ""


func _draw_machine_interior(well_rect: Rect2, accent: Color, font: Font) -> void:
	if not _stream_cache_ready:
		_rebuild_stream_cache(well_rect)
	var flash := clampf(_emit_flash, 0.0, 1.0)
	var is_err := (status == Status.ERROR)
	var tint := ThemePal.STATUS_ERROR if is_err else accent

	# Recessed glowing ticker screen (cached polygon + outline)
	var screen := _cached_screen_rect
	var screen_fill := Color(0.025, 0.045, 0.095, 0.98).lerp(tint, 0.10 * flash)
	draw_colored_polygon(_cached_screen_poly, screen_fill)
	draw_polyline(_cached_screen_outline, Color(tint.r, tint.g, tint.b, 0.45 + 0.35 * flash), 0.9, true)

	# Sparkline plot area (top 68% of screen)
	var plot_rect := _cached_plot_rect

	# Subtle horizontal midline
	var mid_y := plot_rect.position.y + plot_rect.size.y * 0.5
	draw_line(
		Vector2(plot_rect.position.x, mid_y),
		Vector2(plot_rect.end.x, mid_y),
		Color(tint.r, tint.g, tint.b, 0.16),
		0.7
	)

	if _history.size() >= 2:
		var min_v: float = _history[0]
		var max_v: float = _history[0]
		for v in _history:
			if v < min_v:
				min_v = v
			if v > max_v:
				max_v = v
		var span := max_v - min_v
		if span < 0.001:
			min_v -= 1.0
			max_v += 1.0
			span = 2.0

		var n := _history.size()
		if _sparkline_pts.size() != n:
			_sparkline_pts.resize(n)
		var inv_n := 1.0 / float(maxi(1, n - 1))
		for i in range(n):
			var tx := float(i) * inv_n
			var ty := clampf((_history[i] - min_v) / span, 0.0, 1.0)
			_sparkline_pts[i] = Vector2(
				plot_rect.position.x + tx * plot_rect.size.x,
				plot_rect.end.y - ty * plot_rect.size.y
			)

		# Soft glowing trail underlay + crisp sparkline + live tip dot
		draw_polyline(_sparkline_pts, Color(tint.r, tint.g, tint.b, 0.28 + 0.24 * flash), 2.8, true)
		draw_polyline(_sparkline_pts, tint.lightened(0.32 + 0.18 * flash), 1.15, true)
		var latest := _sparkline_pts[n - 1]
		draw_circle(latest, 1.9, Color(tint.r, tint.g, tint.b, 0.35 + 0.35 * flash))
		draw_circle(latest, 1.0, ThemePal.TEXT_PRIMARY)
	elif font != null:
		# Clean centered mode glyph before stream fills
		var sym := _get_display_symbol()
		var fsize := 9 if sym.length() <= 2 else 7
		_draw_centered_text(font, plot_rect.get_center(), sym, fsize, tint.lightened(0.30), true)

	# Compact bottom readout bar (symbol + latest value or seed)
	if font != null:
		var sym_s := _get_display_symbol()
		var readout := ""
		if last_result_str != "":
			readout = "%s %s" % [sym_s, last_result_str.left(4)]
		elif stream_mode == "memory":
			readout = "%s:%d" % [sym_s, seed_value]
		elif stream_mode in ["mean", "min", "max"]:
			readout = "%s(%d)" % [sym_s, window]
		else:
			readout = sym_s
		var lbl_y := screen.end.y - 3.6
		_draw_centered_text(font, Vector2(screen.get_center().x, lbl_y), readout.left(7), 6, ThemePal.TEXT_PRIMARY, false)

	# Tiny progress tick bar along very bottom edge of screen
	if _visual_progress > 0.01:
		var bar_w := (screen.size.x - 3.0) * clampf(_visual_progress, 0.0, 1.0)
		draw_rect(
			Rect2(screen.position.x + 1.5, screen.end.y - 1.5, bar_w, 1.1),
			tint.lightened(0.25),
			true
		)


func serialize_state() -> Dictionary:
	var d := super.serialize_state()
	d["stream_mode"] = stream_mode
	d["window"] = window
	d["seed_value"] = seed_value
	d["memory_emitted_seed"] = _memory_emitted_seed
	d["last_result_str"] = last_result_str
	d["running_total"] = running_total.to_dict() if running_total != null else MathValue.from_int(0).to_dict()
	d["last_input"] = last_input.to_dict() if last_input != null else null
	var win_ser: Array = []
	for v in _window_values:
		if v != null:
			win_ser.append(v.to_dict())
	d["window_values"] = win_ser
	d["history"] = _history.duplicate()
	return d


func deserialize_state(data: Dictionary) -> void:
	super.deserialize_state(data)
	var m := String(data.get("stream_mode", stream_mode)).to_lower()
	if m in VALID_MODES:
		stream_mode = m
	window = clampi(int(data.get("window", window)), 2, 16)
	seed_value = int(data.get("seed_value", seed_value))
	_memory_emitted_seed = bool(data.get("memory_emitted_seed", false))
	last_result_str = String(data.get("last_result_str", ""))

	var rt: Variant = data.get("running_total", null)
	if rt is Dictionary:
		running_total = MathValue.from_dict(rt)
	else:
		running_total = MathValue.from_int(0)

	var li: Variant = data.get("last_input", null)
	if li is Dictionary:
		last_input = MathValue.from_dict(li)
	else:
		last_input = null

	_window_values.clear()
	var win_ser: Variant = data.get("window_values", [])
	if win_ser is Array:
		for item in win_ser:
			if item is Dictionary:
				_window_values.append(MathValue.from_dict(item))

	_history.clear()
	var hist_ser: Variant = data.get("history", [])
	if hist_ser is Array:
		for h in hist_ser:
			_history.append(float(h))
		while _history.size() > MAX_SPARKLINE:
			_history.pop_front()
	queue_redraw()


func get_inspector_info() -> Dictionary:
	var info := super.get_inspector_info()
	info["stream_mode"] = stream_mode
	info["window"] = window
	info["seed_value"] = seed_value
	info["running_total"] = running_total.display_short(10) if running_total != null else "0"
	info["last_result"] = last_result_str
	info["history_count"] = _history.size()
	return info
