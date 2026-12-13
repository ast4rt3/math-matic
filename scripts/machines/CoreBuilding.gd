extends BuildingBase
class_name CoreBuilding

var economy_manager: EconomyManager = null
var research_manager: ResearchManager = null

var total_delivered: int = 0
var last_delivered_key: String = ""
var local_inventory: Dictionary = {}
var _delivery_pulses: Array[float] = []

# Reusable draw buffers (zero per-draw allocations)
var _cached_axes_lines: PackedVector2Array = PackedVector2Array()
var _diamond_poly: PackedVector2Array = PackedVector2Array()
var _diamond_outline: PackedVector2Array = PackedVector2Array()
var _inner_diamond_poly: PackedVector2Array = PackedVector2Array()


func _on_setup() -> void:
	status = Status.RUNNING
	status_message = "Ready for deliveries"
	_diamond_poly.resize(4)
	_diamond_outline.resize(5)
	_inner_diamond_poly.resize(4)
	_rebuild_core_axes_cache(_cached_well_rect)


func _rebuild_core_axes_cache(well_rect: Rect2) -> void:
	var c := well_rect.get_center()
	var ax_half := minf(well_rect.size.x, well_rect.size.y) * 0.5 - 2.5
	var pts := PackedVector2Array([
		c + Vector2(-ax_half, 0.0), c + Vector2(ax_half, 0.0),
		c + Vector2(0.0, -ax_half), c + Vector2(0.0, ax_half),
	])
	for step: float in [-16.0, -8.0, 8.0, 16.0]:
		pts.append(c + Vector2(step, -1.6))
		pts.append(c + Vector2(step, 1.6))
		pts.append(c + Vector2(-1.6, step))
		pts.append(c + Vector2(1.6, step))
	_cached_axes_lines = pts


func _on_sim_tick(_tick: int, _efficiency: float) -> void:
	var processed_any := false
	for port_idx in get_input_port_indices():
		var buf: Array = input_buffers[port_idx]
		var limit := mini(buf.size(), 8)
		for _i in range(limit):
			var val: Variant = buf.pop_front()
			if val == null:
				continue
			_consume_delivered(val)
			processed_any = true

	status = Status.RUNNING
	if processed_any:
		_redraw_dirty = true


func _consume_delivered(val: Variant) -> void:
	var mv: MathValue = val as MathValue
	if mv == null:
		mv = MathValue.from_float(float(val))
	total_delivered += 1
	last_delivered_key = mv.canonical_key()
	local_inventory[last_delivered_key] = int(local_inventory.get(last_delivered_key, 0)) + 1
	trigger_receive_flash(1.0)
	if _delivery_pulses.is_empty() or _delivery_pulses[_delivery_pulses.size() - 1] > 0.22:
		if _delivery_pulses.size() >= 4:
			_delivery_pulses.pop_front()
		_delivery_pulses.append(0.0)

	if economy_manager != null:
		economy_manager.on_number_delivered(mv, research_manager)
	elif research_manager != null:
		research_manager.on_number_delivered(mv)


func _get_display_symbol() -> String:
	return "◈" if BuildingBase.cached_nerdy_mode else "◉"


func _get_display_subtitle() -> String:
	var sym := _get_display_symbol()
	if economy_manager != null:
		return "%s%.0f | %d" % [sym, economy_manager.credits, total_delivered]
	return "%d recv" % total_delivered


func _is_visually_active() -> bool:
	return true


func _on_visual_process(delta: float) -> void:
	for i in range(_delivery_pulses.size() - 1, -1, -1):
		_delivery_pulses[i] += delta * 1.35
		if _delivery_pulses[i] >= 1.0:
			_delivery_pulses.remove_at(i)


func _draw_machine_interior(well_rect: Rect2, accent: Color, font: Font) -> void:
	var c := well_rect.get_center()
	var gold := ThemePal.ACCENT_SOURCES
	var ivory := accent
	var flash := clampf(_receive_flash, 0.0, 1.0)

	# Subtle warm core radiance
	draw_circle(c, 21.0, Color(gold.r, gold.g, gold.b, 0.05 + 0.10 * flash))
	draw_circle(c, 12.0, Color(gold.r, gold.g, gold.b, 0.09 + 0.14 * flash))

	# Cartesian axes intersecting at the Origin Nexus (single batched draw_multiline)
	var axis_col := Color(ivory.r, ivory.g, ivory.b, 0.26)
	if _cached_axes_lines.is_empty():
		_rebuild_core_axes_cache(well_rect)
	draw_multiline(_cached_axes_lines, axis_col, 0.85)

	# Outer rotating brass astrolabe ring + 12 compass graduations
	var outer_r := 19.5
	var rot_cw := _anim_phase * 0.24
	draw_arc(c, outer_r, 0.0, TAU, 48, Color(gold.r, gold.g, gold.b, 0.34), 1.0, true)
	for i in range(12):
		var a := rot_cw + float(i) * (TAU / 12.0)
		var dir := Vector2(cos(a), sin(a))
		var inner_len := outer_r - (3.2 if (i % 3 == 0) else 1.8)
		var t_col := Color(gold.r, gold.g, gold.b, 0.65 if (i % 3 == 0) else 0.35)
		draw_line(c + dir * inner_len, c + dir * outer_r, t_col, 1.0)

	# Middle counter-rotating segmented golden astrolabe arcs
	var mid_r := 13.8
	var rot_ccw := -_anim_phase * 0.46
	var arc_col := Color(gold.r, gold.g, gold.b, 0.62 + 0.25 * flash)
	for i in range(3):
		var a0 := rot_ccw + float(i) * (TAU / 3.0)
		draw_arc(c, mid_r, a0, a0 + 1.25, 16, arc_col, 1.35, true)
		var tip := c + Vector2(cos(a0 + 1.25), sin(a0 + 1.25)) * mid_r
		draw_circle(tip, 1.25, ivory)

	# Expanding delivery pulse rings
	for p in _delivery_pulses:
		var pr := lerpf(5.5, 25.0, p)
		var pa := (1.0 - p) * (1.0 - p) * 0.72
		draw_arc(c, pr, 0.0, TAU, 36, Color(gold.r, gold.g, gold.b, pa), 1.5, true)

	# Central Origin Diamond emblem (reused buffers, zero per-draw allocations)
	if _diamond_poly.size() != 4:
		_diamond_poly.resize(4)
		_diamond_outline.resize(5)
		_inner_diamond_poly.resize(4)
	var d_r := 6.6 + 1.0 * flash
	var p0 := c + Vector2(0.0, -d_r)
	var p1 := c + Vector2(d_r, 0.0)
	var p2 := c + Vector2(0.0, d_r)
	var p3 := c + Vector2(-d_r, 0.0)
	_diamond_poly[0] = p0
	_diamond_poly[1] = p1
	_diamond_poly[2] = p2
	_diamond_poly[3] = p3
	_diamond_outline[0] = p0
	_diamond_outline[1] = p1
	_diamond_outline[2] = p2
	_diamond_outline[3] = p3
	_diamond_outline[4] = p0
	draw_colored_polygon(_diamond_poly, ThemePal.SOCKET_WELL.lerp(gold, 0.22 + 0.35 * flash))
	draw_polyline(_diamond_outline, gold.lightened(0.20 + 0.30 * flash), 1.35, true)

	var inner_r := 2.6 + 0.6 * flash
	_inner_diamond_poly[0] = c + Vector2(0.0, -inner_r)
	_inner_diamond_poly[1] = c + Vector2(inner_r, 0.0)
	_inner_diamond_poly[2] = c + Vector2(0.0, inner_r)
	_inner_diamond_poly[3] = c + Vector2(-inner_r, 0.0)
	draw_colored_polygon(_inner_diamond_poly, gold.lightened(0.45))

	# Compact telemetry readout tucked cleanly at bottom of well
	if font != null:
		var coin_sym := "◈" if BuildingBase.cached_nerdy_mode else "◉"
		var readout := ("%s %.0f" % [coin_sym, economy_manager.credits]) if economy_manager != null else ("%d" % total_delivered)
		_draw_centered_text(font, Vector2(c.x, well_rect.end.y - 4.8), readout, 7, ivory, true)


func serialize_state() -> Dictionary:
	var d := super.serialize_state()
	d["total_delivered"] = total_delivered
	d["last_delivered_key"] = last_delivered_key
	return d


func deserialize_state(data: Dictionary) -> void:
	super.deserialize_state(data)
	total_delivered = int(data.get("total_delivered", 0))
	last_delivered_key = String(data.get("last_delivered_key", ""))
	queue_redraw()


func get_inspector_info() -> Dictionary:
	var info := super.get_inspector_info()
	info["total_delivered"] = total_delivered
	info["last_delivered"] = last_delivered_key
	if economy_manager != null:
		info["credits"] = economy_manager.credits
	return info
