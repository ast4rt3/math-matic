extends BuildingBase
class_name MatrixBlenderMachine

const MODE_MATRIX: String = "matrix"
const MODE_MODPOW: String = "modpow"

var blender_mode: String = MODE_MATRIX # "matrix" | "modpow"
var m00: int = 1
var m01: int = 1
var m10: int = 0
var m11: int = 1
var modulus: int = 17

var last_u_str: String = ""
var last_v_str: String = ""
var last_result_str: String = ""

# Cached static viewport geometry & reusable draw buffers
var _blender_cache_ready: bool = false
var _cached_vp_rect: Rect2 = Rect2()
var _cached_vp_poly: PackedVector2Array = PackedVector2Array()
var _cached_vp_outline: PackedVector2Array = PackedVector2Array()
var _unit_poly: PackedVector2Array = PackedVector2Array()
var _trans_poly: PackedVector2Array = PackedVector2Array()
var _trans_outline: PackedVector2Array = PackedVector2Array()


func _on_setup() -> void:
	_unit_poly.resize(5)
	_trans_poly.resize(4)
	_trans_outline.resize(5)
	_rebuild_blender_cache(_cached_well_rect)


func _rebuild_blender_cache(well_rect: Rect2) -> void:
	_cached_vp_rect = Rect2(
		well_rect.position.x + 5.2,
		well_rect.position.y + 3.2,
		well_rect.size.x - 10.4,
		well_rect.size.y - 11.2
	)
	_cached_vp_poly = ThemePal.rounded_rect_points(_cached_vp_rect, 2.0, 4)
	_cached_vp_outline = _make_closed_polyline(_cached_vp_poly)
	_blender_cache_ready = true


func apply_config(cfg: Dictionary) -> void:
	if cfg.has("blender_mode"):
		var bm := String(cfg["blender_mode"]).to_lower()
		if bm == MODE_MATRIX or bm == MODE_MODPOW:
			blender_mode = bm
	if cfg.has("m00"):
		m00 = clampi(int(cfg["m00"]), -99, 99)
	if cfg.has("m01"):
		m01 = clampi(int(cfg["m01"]), -99, 99)
	if cfg.has("m10"):
		m10 = clampi(int(cfg["m10"]), -99, 99)
	if cfg.has("m11"):
		m11 = clampi(int(cfg["m11"]), -99, 99)
	if cfg.has("modulus"):
		modulus = clampi(int(cfg["modulus"]), 2, 1000000)
	_redraw_dirty = true


func set_matrix(a: int, b: int, c: int, d: int) -> void:
	m00 = clampi(a, -99, 99)
	m01 = clampi(b, -99, 99)
	m10 = clampi(c, -99, 99)
	m11 = clampi(d, -99, 99)
	queue_redraw()


func set_modulus(m: int) -> void:
	modulus = clampi(m, 2, 1000000)
	queue_redraw()


func apply_preset(preset_name: String) -> void:
	match preset_name.to_lower():
		"swap":
			set_matrix(0, 1, 1, 0)
		"rotate90", "rotate":
			set_matrix(0, -1, 1, 0)
		"scale2", "scale":
			set_matrix(2, 0, 0, 2)
		"shear":
			set_matrix(1, 1, 0, 1)
		"identity":
			set_matrix(1, 0, 0, 1)
		_:
			pass


func _on_sim_tick(_tick: int, efficiency: float) -> void:
	var in_ports := get_input_port_indices()
	var out_ports := get_output_port_indices()
	if in_ports.size() < 2 or out_ports.is_empty():
		status = Status.IDLE
		return

	if input_buffers[in_ports[0]].is_empty() or input_buffers[in_ports[1]].is_empty():
		status = Status.STARVED
		status_message = "Waiting for X & Y" if blender_mode == MODE_MATRIX else "Waiting for A & B"
		return

	if blender_mode == MODE_MATRIX:
		if out_ports.size() < 2:
			status = Status.IDLE
			return
		if not can_push_output_at_port(out_ports[0]) or not can_push_output_at_port(out_ports[1]):
			status = Status.BLOCKED
			status_message = "U/V belts full"
			return
	else:
		if not can_push_output_at_port(out_ports[0]):
			status = Status.BLOCKED
			status_message = "Output belt full"
			return

	var needed := float(maxi(1, definition.base_cycle_ticks if definition != null else 10))
	cycle_progress += maxf(0.05, efficiency)
	status = Status.RUNNING
	status_message = ""
	if cycle_progress < needed:
		return
	cycle_progress -= needed

	var in0: MathValue = input_buffers[in_ports[0]].pop_front() as MathValue
	var in1: MathValue = input_buffers[in_ports[1]].pop_front() as MathValue
	if in0 == null or in1 == null:
		return

	if blender_mode == MODE_MATRIX:
		var u := MathValue.add(
			MathValue.mul(MathValue.from_int(m00), in0),
			MathValue.mul(MathValue.from_int(m01), in1)
		)
		var v := MathValue.add(
			MathValue.mul(MathValue.from_int(m10), in0),
			MathValue.mul(MathValue.from_int(m11), in1)
		)
		last_u_str = u.display_short(5)
		last_v_str = v.display_short(5)
		last_result_str = "%s, %s" % [last_u_str, last_v_str]
		if u.is_error():
			status = Status.ERROR
			status_message = ThemePal.format_error_hiccup(u, BuildingBase.cached_nerdy_mode)
		elif v.is_error():
			status = Status.ERROR
			status_message = ThemePal.format_error_hiccup(v, BuildingBase.cached_nerdy_mode)
		push_output_at_port(out_ports[0], u)
		push_output_at_port(out_ports[1], v)
	else:
		var res := _eval_modpow(in0, in1, modulus)
		last_result_str = res.display_short(6)
		if res.is_error():
			status = Status.ERROR
			status_message = ThemePal.format_error_hiccup(res, BuildingBase.cached_nerdy_mode)
		push_output_at_port(out_ports[0], res)


static func _mul_mod(a: int, b: int, m: int) -> int:
	if m <= 1:
		return 0
	var x := posmod(a, m)
	var y := posmod(b, m)
	if m <= 3000000000:
		return (x * y) % m
	# Overflow-safe Russian peasant modular multiplication for huge moduli
	var acc: int = 0
	while y > 0:
		if (y & 1) == 1:
			acc = (acc + x) % m
		x = (x + x) % m
		y >>= 1
	return acc


static func _eval_modpow(a: MathValue, b: MathValue, m: int) -> MathValue:
	var comp := maxi(a.complexity if a != null else 0, b.complexity if b != null else 0) + 4
	if a == null or b == null:
		return MathValue.from_error(MathValue.ErrorCode.NAN_VAL, comp)
	if a.is_error():
		return MathValue.from_error(a.error_code, comp)
	if b.is_error():
		return MathValue.from_error(b.error_code, comp)
	if m <= 0:
		return MathValue.from_error(MathValue.ErrorCode.DIV_ZERO, comp)
	if m == 1:
		return MathValue.from_int(0, comp)

	if a.kind == MathValue.Kind.INT and b.kind == MathValue.Kind.INT:
		if b.num < 0:
			return MathValue.from_error(MathValue.ErrorCode.DOMAIN, comp)
		var base: int = posmod(a.num, m)
		var exp_val: int = b.num
		var res: int = 1 % m
		while exp_val > 0:
			if (exp_val & 1) == 1:
				res = _mul_mod(res, base, m)
			base = _mul_mod(base, base, m)
			exp_val >>= 1
		return MathValue.from_int(res, comp)

	# Non-integer fallback via MathValue.power + mod
	var pw := MathValue.power(a, b)
	if pw.is_error():
		return pw
	return MathValue.mod(pw, MathValue.from_int(m))


func _get_display_symbol() -> String:
	var nerdy := BuildingBase.cached_nerdy_mode
	if blender_mode == MODE_MATRIX:
		return "[M]" if nerdy else "❖"
	return "aᵇ%" if nerdy else "🔒"


func _get_display_subtitle() -> String:
	if blender_mode == MODE_MATRIX:
		return "%d,%d/%d,%d" % [m00, m01, m10, m11]
	return "mod %d" % modulus


func _draw_machine_interior(well_rect: Rect2, accent: Color, font: Font) -> void:
	if blender_mode == MODE_MATRIX:
		_draw_matrix_interior(well_rect, accent, font)
	else:
		_draw_modpow_interior(well_rect, accent, font)


func _draw_matrix_interior(well_rect: Rect2, accent: Color, font: Font) -> void:
	if not _blender_cache_ready:
		_rebuild_blender_cache(well_rect)
	var flash := clampf(_emit_flash, 0.0, 1.0)
	var is_err := (status == Status.ERROR)
	var tint := ThemePal.STATUS_ERROR if is_err else accent
	var gold := ThemePal.ACCENT_SOURCES

	# Mini 2D coordinate viewport (cached polygon + outline)
	var vp := _cached_vp_rect
	var vc := vp.get_center()
	draw_colored_polygon(_cached_vp_poly, Color(0.025, 0.045, 0.095, 0.98).lerp(tint, 0.10 * flash))
	draw_polyline(_cached_vp_outline, Color(tint.r, tint.g, tint.b, 0.55 + 0.30 * flash), 0.95, true)

	# Faint reference crosshairs
	var axis_col := Color(0.55, 0.68, 0.84, 0.20)
	draw_line(Vector2(vp.position.x + 1.5, vc.y), Vector2(vp.end.x - 1.5, vc.y), axis_col, 0.7)
	draw_line(Vector2(vc.x, vp.position.y + 1.5), Vector2(vc.x, vp.end.y - 1.5), axis_col, 0.7)

	# Basis vectors in math coords (y-up -> negate y for canvas)
	var e1 := Vector2(float(m00), -float(m10))
	var e2 := Vector2(float(m01), -float(m11))
	var e12 := e1 + e2

	# Auto-scale so both unit square and transformed parallelogram fit crisply inside vp
	var max_coord := maxf(1.25, maxf(maxf(absf(e1.x), absf(e1.y)), maxf(maxf(absf(e2.x), absf(e2.y)), maxf(absf(e12.x), absf(e12.y)))))
	var half_span := minf(vp.size.x, vp.size.y) * 0.42
	var scale := half_span / max_coord

	# Ghost original unit square (reused buffer)
	if _unit_poly.size() != 5:
		_unit_poly.resize(5)
		_trans_poly.resize(4)
		_trans_outline.resize(5)
	_unit_poly[0] = vc
	_unit_poly[1] = vc + Vector2(scale, 0.0)
	_unit_poly[2] = vc + Vector2(scale, -scale)
	_unit_poly[3] = vc + Vector2(0.0, -scale)
	_unit_poly[4] = vc
	draw_polyline(_unit_poly, Color(0.65, 0.74, 0.88, 0.25), 0.75, true)

	# Transformed parallelogram (0, e1, e1+e2, e2) (reused buffers)
	var p0 := vc
	var p1 := vc + e1 * scale
	var p2 := vc + e12 * scale
	var p3 := vc + e2 * scale
	var det := m00 * m11 - m01 * m10
	var fill_base := tint if det >= 0 else ThemePal.ACCENT_FORMULAS
	_trans_poly[0] = p0
	_trans_poly[1] = p1
	_trans_poly[2] = p2
	_trans_poly[3] = p3
	draw_colored_polygon(_trans_poly, Color(fill_base.r, fill_base.g, fill_base.b, 0.26 + 0.24 * flash))

	_trans_outline[0] = p0
	_trans_outline[1] = p1
	_trans_outline[2] = p2
	_trans_outline[3] = p3
	_trans_outline[4] = p0
	draw_polyline(_trans_outline, fill_base.lightened(0.28 + 0.20 * flash), 1.0, true)

	# Colored basis vectors e1 (cyan) & e2 (gold)
	draw_line(p0, p1, tint.lightened(0.25), 1.35, true)
	draw_circle(p1, 1.3, tint.lightened(0.45))
	draw_line(p0, p3, gold.lightened(0.15), 1.35, true)
	draw_circle(p3, 1.3, gold.lightened(0.40))
	draw_circle(p0, 1.1, ThemePal.TEXT_PRIMARY)

	# Compact knob readout tucked cleanly along bottom
	if font != null:
		var nerdy := BuildingBase.cached_nerdy_mode
		var readout := ("[%d,%d;%d,%d]" % [m00, m01, m10, m11]) if nerdy else "Mix 2×2"
		_draw_centered_text(font, Vector2(well_rect.get_center().x, well_rect.end.y - 4.0), readout.left(11), 6, ThemePal.TEXT_PRIMARY, true)

	# Sweeping cycle progress bar along bottom inner edge of viewport
	if _visual_progress > 0.01:
		var bar_w := (vp.size.x - 3.0) * clampf(_visual_progress, 0.0, 1.0)
		draw_rect(Rect2(vp.position.x + 1.5, vp.end.y - 1.7, bar_w, 1.2), tint.lightened(0.25), true)


func _draw_modpow_interior(well_rect: Rect2, accent: Color, font: Font) -> void:
	var c := well_rect.get_center() + Vector2(0.0, -2.5)
	var flash := clampf(_emit_flash, 0.0, 1.0)
	var gold := ThemePal.ACCENT_SOURCES
	var is_err := (status == Status.ERROR)
	var ring_col := ThemePal.STATUS_ERROR if is_err else gold
	var dial_r := 11.8

	# Recessed golden vault dial housing
	draw_circle(c, dial_r + 1.6, Color(ring_col.r, ring_col.g, ring_col.b, 0.10 + 0.18 * flash))
	draw_circle(c, dial_r, ThemePal.SOCKET_WELL)
	draw_arc(c, dial_r, 0.0, TAU, 36, Color(ring_col.r, ring_col.g, ring_col.b, 0.65 + 0.30 * flash), 1.25, true)

	# Rotating combination lock notches (scaled to modulus, capped for visual crispness)
	var notches := clampi(modulus, 6, 20)
	var spin := _anim_phase * (0.55 if status == Status.RUNNING else 0.0)
	for i in range(notches):
		var a := spin + float(i) * (TAU / float(notches))
		var dir := Vector2(cos(a), sin(a))
		var inner := dial_r - (2.8 if (i % 4 == 0) else 1.7)
		var ncol := Color(ring_col.r, ring_col.g, ring_col.b, 0.85 if (i % 4 == 0) else 0.42)
		draw_line(c + dir * inner, c + dir * dial_r, ncol, 0.95)

	# Inner rotating vault ring + progress sweep
	var inner_r := dial_r - 3.6
	draw_arc(c, inner_r, 0.0, TAU, 28, Color(accent.r, accent.g, accent.b, 0.25), 0.9, true)
	if _visual_progress > 0.01:
		var a0 := -PI * 0.5
		var a1 := a0 + TAU * clampf(_visual_progress, 0.0, 1.0)
		draw_arc(c, dial_r + 1.3, a0, a1, maxi(8, int(_visual_progress * 32.0)), accent.lightened(0.20), 1.35, true)

	# Center dial label ("mod m") + bottom live result
	if font != null:
		var nerdy := BuildingBase.cached_nerdy_mode
		var center_txt := "m=%d" % modulus if nerdy else "mod %d" % modulus
		if center_txt.length() > 6:
			center_txt = "%d" % modulus
		_draw_centered_text(font, c, center_txt, 6, ring_col.lightened(0.25 + 0.20 * flash), true)

		var sub_txt := last_result_str.left(7) if last_result_str != "" else ("aᵇ mod %d" % modulus if nerdy else "Lock %d" % modulus)
		_draw_centered_text(font, Vector2(well_rect.get_center().x, well_rect.end.y - 3.6), sub_txt.left(9), 6, ThemePal.TEXT_PRIMARY, true)


func serialize_state() -> Dictionary:
	var d := super.serialize_state()
	d["blender_mode"] = blender_mode
	d["m00"] = m00
	d["m01"] = m01
	d["m10"] = m10
	d["m11"] = m11
	d["modulus"] = modulus
	d["last_u_str"] = last_u_str
	d["last_v_str"] = last_v_str
	d["last_result_str"] = last_result_str
	return d


func deserialize_state(data: Dictionary) -> void:
	super.deserialize_state(data)
	var bm := String(data.get("blender_mode", blender_mode)).to_lower()
	if bm == MODE_MATRIX or bm == MODE_MODPOW:
		blender_mode = bm
	m00 = clampi(int(data.get("m00", m00)), -99, 99)
	m01 = clampi(int(data.get("m01", m01)), -99, 99)
	m10 = clampi(int(data.get("m10", m10)), -99, 99)
	m11 = clampi(int(data.get("m11", m11)), -99, 99)
	modulus = clampi(int(data.get("modulus", modulus)), 2, 1000000)
	last_u_str = String(data.get("last_u_str", ""))
	last_v_str = String(data.get("last_v_str", ""))
	last_result_str = String(data.get("last_result_str", ""))
	queue_redraw()


func get_inspector_info() -> Dictionary:
	var info := super.get_inspector_info()
	info["blender_mode"] = blender_mode
	info["m00"] = m00
	info["m01"] = m01
	info["m10"] = m10
	info["m11"] = m11
	info["modulus"] = modulus
	info["det"] = m00 * m11 - m01 * m10
	info["last_u"] = last_u_str
	info["last_v"] = last_v_str
	info["last_result"] = last_result_str
	return info
