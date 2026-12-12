extends BuildingBase
class_name ComputeGenerator

var compute_capacity: float = 40.0


func _on_setup() -> void:
	status = Status.RUNNING
	status_message = _get_display_symbol()


func apply_config(cfg: Dictionary) -> void:
	if cfg.has("compute_capacity"):
		compute_capacity = maxf(0.0, float(cfg["compute_capacity"]))
	status = Status.RUNNING
	status_message = _get_display_symbol()
	_redraw_dirty = true


func get_compute_draw() -> float:
	return 0.0


func get_compute_bonus() -> float:
	return compute_capacity


func _get_display_symbol() -> String:
	var unit := "Φ" if ThemePal.is_nerdy_mode(self) else "⚡"
	return "+%.0f %s" % [compute_capacity, unit]


func _get_display_subtitle() -> String:
	return "FLUX" if ThemePal.is_nerdy_mode(self) else "POWER"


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

	# 4 cardinal brass coil anchors
	for k in range(4):
		var a := float(k) * (PI * 0.5)
		var dir := Vector2(cos(a), sin(a))
		draw_line(c + dir * (cavity_r - 2.0), c + dir * (cavity_r + 1.6), ThemePal.BRASS_TICK, 1.3)

	# Calm rotating Lissajous harmonic wave (36-point closed curve)
	const SAMPLES := 36
	var p := _anim_phase * 0.72
	var amp := cavity_r - 3.0
	var primary_pts := PackedVector2Array()
	var echo_pts := PackedVector2Array()
	primary_pts.resize(SAMPLES + 1)
	echo_pts.resize(SAMPLES + 1)
	for i in range(SAMPLES + 1):
		var t := (float(i) / float(SAMPLES)) * TAU
		primary_pts[i] = c + Vector2(sin(2.0 * t + p) * amp, sin(3.0 * t + p * 0.65) * amp)
		echo_pts[i] = c + Vector2(sin(2.0 * t + p + 0.55) * (amp * 0.88), sin(3.0 * t + p * 0.65 - 0.35) * (amp * 0.88))

	draw_polyline(echo_pts, Color(gold.r, gold.g, gold.b, 0.32), 1.0, true)
	draw_polyline(primary_pts, Color(accent.r, accent.g, accent.b, 0.90), 1.25, true)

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
	queue_redraw()


func get_inspector_info() -> Dictionary:
	var info := super.get_inspector_info()
	info["compute_capacity"] = compute_capacity
	return info
