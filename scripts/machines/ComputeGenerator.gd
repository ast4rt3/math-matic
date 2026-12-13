extends BuildingBase
class_name ComputeGenerator

const LISSAJOUS_SAMPLES: int = 36

var compute_capacity: float = 40.0
var _lissajous_primary: PackedVector2Array = PackedVector2Array()
var _lissajous_echo: PackedVector2Array = PackedVector2Array()
var _cached_coil_anchors: PackedVector2Array = PackedVector2Array()


func _on_setup() -> void:
	status = Status.RUNNING
	status_message = _get_display_symbol()
	_lissajous_primary.resize(LISSAJOUS_SAMPLES + 1)
	_lissajous_echo.resize(LISSAJOUS_SAMPLES + 1)
	_rebuild_coil_anchors(_cached_well_rect)


func _rebuild_coil_anchors(well_rect: Rect2) -> void:
	var c := well_rect.get_center() + Vector2(0.0, -3.2)
	var cavity_r := 12.6
	var r0 := cavity_r - 2.0
	var r1 := cavity_r + 1.6
	_cached_coil_anchors = PackedVector2Array([
		c + Vector2(r0, 0.0), c + Vector2(r1, 0.0),
		c + Vector2(0.0, r0), c + Vector2(0.0, r1),
		c + Vector2(-r0, 0.0), c + Vector2(-r1, 0.0),
		c + Vector2(0.0, -r0), c + Vector2(0.0, -r1),
	])


func _notify_compute_changed() -> void:
	var p := get_parent()
	if p != null and p.has_method("invalidate_compute_cache"):
		p.invalidate_compute_cache()


func apply_config(cfg: Dictionary) -> void:
	if cfg.has("compute_capacity"):
		compute_capacity = maxf(0.0, float(cfg["compute_capacity"]))
	status = Status.RUNNING
	status_message = _get_display_symbol()
	_redraw_dirty = true
	_notify_compute_changed()


func get_compute_draw() -> float:
	return 0.0


func get_compute_bonus() -> float:
	return compute_capacity


func _get_display_symbol() -> String:
	var unit := "Φ" if BuildingBase.cached_nerdy_mode else "⚡"
	return "+%.0f %s" % [compute_capacity, unit]


func _get_display_subtitle() -> String:
	return "FLUX" if BuildingBase.cached_nerdy_mode else "POWER"


func _is_visually_active() -> bool:
	return true


func _draw_machine_interior(well_rect: Rect2, accent: Color, font: Font) -> void:
	var c := well_rect.get_center() + Vector2(0.0, -3.2)
	var gold := ThemePal.ACCENT_SOURCES
	var cavity_r := 12.6

	# Circular ivory-gold harmonic resonator chamber
	draw_circle(c, cavity_r + 1.5, Color(accent.r, accent.g, accent.b, 0.08))
	draw_circle(c, cavity_r, ThemePal.SOCKET_WELL)
	draw_arc(c, cavity_r, 0.0, TAU, 36, Color(accent.r, accent.g, accent.b, 0.58), 1.15, true)
	draw_arc(c, cavity_r * 0.58, 0.0, TAU, 24, Color(gold.r, gold.g, gold.b, 0.16), 0.75, true)

	# 4 cardinal brass coil anchors (single batched draw_multiline)
	if _cached_coil_anchors.is_empty():
		_rebuild_coil_anchors(well_rect)
	draw_multiline(_cached_coil_anchors, ThemePal.BRASS_TICK, 1.3)

	# Calm rotating Lissajous harmonic wave (36-point closed curve, reused buffers)
	if _lissajous_primary.size() != LISSAJOUS_SAMPLES + 1:
		_lissajous_primary.resize(LISSAJOUS_SAMPLES + 1)
		_lissajous_echo.resize(LISSAJOUS_SAMPLES + 1)
	var p := _anim_phase * 0.72
	var amp := cavity_r - 3.0
	var amp_echo := amp * 0.88
	var p_y := p * 0.65
	var p_echo_x := p + 0.55
	var p_echo_y := p_y - 0.35
	var dt := TAU / float(LISSAJOUS_SAMPLES)
	for i in range(LISSAJOUS_SAMPLES + 1):
		var t := float(i) * dt
		var t2 := 2.0 * t
		var t3 := 3.0 * t
		_lissajous_primary[i] = Vector2(c.x + sin(t2 + p) * amp, c.y + sin(t3 + p_y) * amp)
		_lissajous_echo[i] = Vector2(c.x + sin(t2 + p_echo_x) * amp_echo, c.y + sin(t3 + p_echo_y) * amp_echo)

	draw_polyline(_lissajous_echo, Color(gold.r, gold.g, gold.b, 0.32), 1.0, true)
	draw_polyline(_lissajous_primary, Color(accent.r, accent.g, accent.b, 0.90), 1.25, true)

	# Soft harmonic nucleus pulse
	var pulse := 0.7 + 0.3 * sin(_anim_phase * 2.8)
	draw_circle(c, 3.0, Color(gold.r, gold.g, gold.b, 0.22 * pulse))
	draw_circle(c, 1.4, accent.lightened(0.25))

	# Clean bottom +40 ⚡ (or +40 Φ in Nerdy Mode) capacity badge
	if font != null:
		var badge := _get_display_symbol()
		_draw_centered_text(font, Vector2(well_rect.get_center().x, well_rect.end.y - 4.0), badge, 8, gold.lightened(0.18), true)


func serialize_state() -> Dictionary:
	var d := super.serialize_state()
	d["compute_capacity"] = compute_capacity
	return d


func deserialize_state(data: Dictionary) -> void:
	super.deserialize_state(data)
	compute_capacity = maxf(0.0, float(data.get("compute_capacity", compute_capacity)))
	_notify_compute_changed()
	queue_redraw()


func get_inspector_info() -> Dictionary:
	var info := super.get_inspector_info()
	info["compute_capacity"] = compute_capacity
	return info
