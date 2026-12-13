extends BuildingBase
class_name SourceMachine

const SEQUENCE_TYPES: Array[String] = ["naturals", "evens", "primes", "fibonacci"]

var mode: String = "constant" # "constant" | "sequence"
var constant_value: int = 1
var sequence_type: String = "naturals"

var _seq_index: int = 0
var _fib_a: int = 1
var _fib_b: int = 1
var _last_prime: int = 1
var _last_emitted_str: String = "1"


func apply_config(cfg: Dictionary) -> void:
	if cfg.has("mode"):
		mode = String(cfg["mode"])
	if cfg.has("constant_value"):
		constant_value = int(cfg["constant_value"])
	if cfg.has("sequence_type"):
		var st := String(cfg["sequence_type"])
		if st in SEQUENCE_TYPES and st != sequence_type:
			sequence_type = st
			reset_sequence()
	_last_emitted_str = str(constant_value) if mode == "constant" else _peek_next_preview()
	_redraw_dirty = true


func set_constant_value(v: int) -> void:
	constant_value = v
	mode = "constant"
	_last_emitted_str = str(v)
	queue_redraw()


func set_sequence_type(st: String) -> void:
	if st in SEQUENCE_TYPES:
		mode = "sequence"
		sequence_type = st
		reset_sequence()
		queue_redraw()


func reset_sequence() -> void:
	_seq_index = 0
	_fib_a = 1
	_fib_b = 1
	_last_prime = 1
	_last_emitted_str = _peek_next_preview()
	_redraw_dirty = true


func _on_sim_tick(_tick: int, efficiency: float) -> void:
	var out_ports := get_output_port_indices()
	if out_ports.is_empty():
		status = Status.IDLE
		return
	var out_idx := out_ports[0]
	if not can_push_output_at_port(out_idx):
		status = Status.BLOCKED
		status_message = "Output buffer full"
		return

	var needed := float(maxi(1, definition.base_cycle_ticks if definition != null else 10))
	cycle_progress += maxf(0.05, efficiency)
	status = Status.RUNNING
	status_message = ""
	if cycle_progress >= needed:
		cycle_progress -= needed
		var mv := _generate_next_value()
		_last_emitted_str = mv.display_short(6)
		push_output_at_port(out_idx, mv)


func _generate_next_value() -> MathValue:
	if mode == "constant":
		return MathValue.from_int(constant_value, 0)

	match sequence_type:
		"evens":
			_seq_index += 1
			return MathValue.from_int(_seq_index * 2, 1)
		"primes":
			var candidate := _last_prime + 1
			if candidate < 2:
				candidate = 2
			while not _is_prime_small(candidate):
				candidate += 1
				if candidate > 1000000000:
					candidate = 2
					break
			_last_prime = candidate
			_seq_index += 1
			return MathValue.from_int(candidate, 2)
		"fibonacci":
			var val := _fib_a
			var nxt := _fib_a + _fib_b
			if nxt < 0 or nxt > 1000000000000:
				_fib_a = 1
				_fib_b = 1
			else:
				_fib_a = _fib_b
				_fib_b = nxt
			_seq_index += 1
			return MathValue.from_int(val, 2)
		_: # naturals
			_seq_index += 1
			return MathValue.from_int(_seq_index, 1)


func _peek_next_preview() -> String:
	var nerdy := BuildingBase.cached_nerdy_mode
	if nerdy:
		match sequence_type:
			"evens":
				return "2n"
			"primes":
				return "ℙ"
			"fibonacci":
				return "Fₙ"
			_:
				return "ℕ"
	match sequence_type:
		"evens":
			return "2·4·6"
		"primes":
			return "★"
		"fibonacci":
			return "1·1·2"
		_:
			return "1·2·3"


static func _is_prime_small(n: int) -> bool:
	if n < 2:
		return false
	if n == 2 or n == 3:
		return true
	if n % 2 == 0 or n % 3 == 0:
		return false
	var d := 5
	while d * d <= n:
		if n % d == 0 or n % (d + 2) == 0:
			return false
		d += 6
	return true


func _get_display_symbol() -> String:
	if mode == "constant":
		return str(constant_value)
	return _peek_next_preview()


func _get_display_subtitle() -> String:
	if mode == "sequence":
		return _last_emitted_str
	return "SRC"


func _draw_machine_interior(well_rect: Rect2, accent: Color, font: Font) -> void:
	var c := well_rect.get_center()
	var well_r := minf(well_rect.size.x, well_rect.size.y) * 0.36
	var flash := clampf(_emit_flash, 0.0, 1.0)

	# Deep amber Axiom Well basin
	draw_circle(c, well_r, Color(0.035, 0.055, 0.10, 0.96))
	draw_circle(c, well_r, Color(accent.r, accent.g, accent.b, 0.07 + 0.18 * flash))
	draw_arc(c, well_r, 0.0, TAU, 32, Color(accent.r, accent.g, accent.b, 0.34 + 0.35 * flash), 0.9, true)

	# Gentle pulsing concentric ripple rings inside the well
	if status == Status.RUNNING or flash > 0.05:
		for k in range(2):
			var phase := fmod(_anim_phase * 0.62 + float(k) * 0.5, 1.0)
			var rip_r := lerpf(2.2, well_r - 0.6, phase)
			var rip_a := sin(phase * PI) * 0.44
			draw_arc(c, rip_r, 0.0, TAU, 24, Color(accent.r, accent.g, accent.b, rip_a), 0.95, true)

	# Crisp radial production progress arc around the well
	var prog_r := well_r + 1.35
	draw_arc(c, prog_r, 0.0, TAU, 32, Color(accent.r, accent.g, accent.b, 0.14), 1.3, true)
	if _visual_progress > 0.01:
		var a0 := -PI * 0.5
		var a1 := a0 + TAU * clampf(_visual_progress, 0.0, 1.0)
		var arc_col := accent.lightened(0.20 * flash)
		draw_arc(c, prog_r, a0, a1, maxi(8, int(_visual_progress * 32.0)), arc_col, 1.5, true)
		var tip := c + Vector2(cos(a1), sin(a1)) * prog_r
		draw_circle(tip, 1.25, ThemePal.TEXT_PRIMARY)

	# Bold constant numeral or pattern glyph (cozy by default, classic set glyphs in Nerdy Mode)
	if font != null:
		if mode == "constant":
			var txt := str(constant_value)
			var fsize := 11 if txt.length() <= 2 else 9
			var txt_col := ThemePal.TEXT_PRIMARY.lerp(accent.lightened(0.45), flash * 0.5)
			_draw_centered_text(font, c, txt, fsize, txt_col, true)
		else:
			var glyph := _peek_next_preview()
			var g_size := 9 if glyph.length() <= 2 else 6
			_draw_centered_text(font, c + Vector2(0.0, -2.0), glyph, g_size, accent.lightened(0.25 + 0.25 * flash), true)
			if _last_emitted_str != "":
				_draw_centered_text(font, c + Vector2(0.0, 5.8), _last_emitted_str.left(5), 6, ThemePal.TEXT_PRIMARY, true)


func serialize_state() -> Dictionary:
	var d := super.serialize_state()
	d["mode"] = mode
	d["constant_value"] = constant_value
	d["sequence_type"] = sequence_type
	d["seq_index"] = _seq_index
	d["fib_a"] = _fib_a
	d["fib_b"] = _fib_b
	d["last_prime"] = _last_prime
	return d


func deserialize_state(data: Dictionary) -> void:
	super.deserialize_state(data)
	mode = String(data.get("mode", mode))
	constant_value = int(data.get("constant_value", constant_value))
	sequence_type = String(data.get("sequence_type", sequence_type))
	_seq_index = int(data.get("seq_index", 0))
	_fib_a = int(data.get("fib_a", 1))
	_fib_b = int(data.get("fib_b", 1))
	_last_prime = int(data.get("last_prime", 1))
	_last_emitted_str = str(constant_value) if mode == "constant" else _peek_next_preview()
	queue_redraw()


func get_inspector_info() -> Dictionary:
	var info := super.get_inspector_info()
	info["mode"] = mode
	info["constant_value"] = constant_value
	info["sequence_type"] = sequence_type
	info["seq_index"] = _seq_index
	info["last_emitted"] = _last_emitted_str
	return info
