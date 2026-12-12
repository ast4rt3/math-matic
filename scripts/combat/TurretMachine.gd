extends BuildingBase
class_name TurretMachine

const MAX_FIRE_RATE_BUFF: float = 0.85
const MAX_DAMAGE_BUFF: float = 500.0
const MIN_FIRE_INTERVAL: float = 0.15
const FIRE_ALIGN_TOLERANCE: float = 0.18

var defense_mode_enabled: bool = false
var sim_speed: float = 1.0

var ammo: int = 0
var fire_rate_buff: float = 0.0
var damage_buff: float = 0.0
var base_fire_rate: float = 1.0
var base_damage: float = 1.0
var attack_range: float = 640.0

var _barrel_angle: float = -PI * 0.5
var _time_since_last_shot: float = 0.0
var _target: Node2D = null
var _bullet_scene: PackedScene = null


func _on_setup() -> void:
	add_to_group("turrets")
	if ResourceLoader.exists("res://buildings/Bullet.tscn"):
		_bullet_scene = ResourceLoader.load("res://buildings/Bullet.tscn") as PackedScene
	status = Status.IDLE
	status_message = "Standby (Defense Mode off)"


func apply_config(cfg: Dictionary) -> void:
	if cfg.has("attack_range"):
		attack_range = maxf(64.0, float(cfg["attack_range"]))
	if cfg.has("defense_mode_enabled"):
		defense_mode_enabled = bool(cfg["defense_mode_enabled"])
	_redraw_dirty = true


func set_defense_mode(enabled: bool) -> void:
	defense_mode_enabled = enabled
	if not enabled:
		status = Status.IDLE
		status_message = "Standby (Defense Mode off)"
	queue_redraw()


func _on_sim_tick(_tick: int, efficiency: float) -> void:
	_drain_supply_ports()

	if not defense_mode_enabled:
		status = Status.IDLE
		status_message = "Defense Mode disabled"
		return

	var eff_dt := 0.05 * maxf(0.1, efficiency)
	_time_since_last_shot = minf(_time_since_last_shot + eff_dt, 10.0)

	if _target == null or not is_instance_valid(_target) or global_position.distance_to(_target.global_position) > attack_range:
		_find_target()

	if _target == null or not is_instance_valid(_target):
		status = Status.IDLE
		status_message = "Scanning (%d ammo)" % ammo
		return

	var delta_vec := _target.global_position - global_position
	if delta_vec.length_squared() < 1.0:
		return

	var target_angle := delta_vec.angle()
	_barrel_angle = lerp_angle(_barrel_angle, target_angle, clampf(10.0 * eff_dt, 0.0, 1.0))
	_redraw_dirty = true

	if ammo <= 0:
		status = Status.STARVED
		status_message = "Out of ammo"
		return

	status = Status.RUNNING
	status_message = "Engaging (%d ammo)" % ammo

	var angle_err := absf(angle_difference(_barrel_angle, target_angle))
	var fire_interval := maxf(MIN_FIRE_INTERVAL, base_fire_rate - fire_rate_buff)
	if angle_err <= FIRE_ALIGN_TOLERANCE and _time_since_last_shot >= fire_interval:
		_shoot()


func _drain_supply_ports() -> void:
	var in_ports := get_input_port_indices()
	for i in range(in_ports.size()):
		var p_idx := in_ports[i]
		var buf: Array = input_buffers[p_idx]
		while not buf.is_empty():
			var mv: MathValue = buf.pop_front() as MathValue
			if mv == null or mv.is_error():
				continue
			var v := mv.to_float()
			if i == 0:
				# Ammo port (also supports legacy negative/positive buff values)
				if v < 0.0:
					fire_rate_buff = minf(MAX_FIRE_RATE_BUFF, fire_rate_buff + absf(v) * 0.05)
				else:
					ammo = mini(ammo + maxi(1, int(floor(v))), 999)
			else:
				# Buff port
				if v < 0.0:
					fire_rate_buff = minf(MAX_FIRE_RATE_BUFF, fire_rate_buff + absf(v) * 0.05)
				elif v > 0.0:
					damage_buff = minf(MAX_DAMAGE_BUFF, damage_buff + v)
			_redraw_dirty = true


func _find_target() -> void:
	_target = null
	if not is_inside_tree():
		return
	var best_dist_sq := attack_range * attack_range
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if enemy is Node2D and is_instance_valid(enemy):
			var d_sq := global_position.distance_squared_to(enemy.global_position)
			if d_sq <= best_dist_sq:
				best_dist_sq = d_sq
				_target = enemy


func _shoot() -> void:
	if ammo <= 0 or _bullet_scene == null:
		return
	ammo -= 1
	_time_since_last_shot = 0.0
	trigger_emit_flash(1.2)

	var bullet := _bullet_scene.instantiate()
	var dir_vec := Vector2.RIGHT.rotated(_barrel_angle)
	bullet.global_position = global_position + dir_vec * 26.0
	bullet.rotation = _barrel_angle
	bullet.sim_speed = sim_speed
	bullet.max_range = attack_range * 1.25
	if bullet.has_method("set_damage"):
		bullet.set_damage(base_damage + damage_buff)
	else:
		bullet.damage = base_damage + damage_buff

	var host := get_tree().current_scene
	if host == null:
		host = get_parent()
	if host != null:
		host.add_child(bullet)
	else:
		bullet.queue_free()


func _is_visually_active() -> bool:
	return defense_mode_enabled or super._is_visually_active()


func _draw_machine_interior(well_rect: Rect2, accent: Color, font: Font) -> void:
	var c := well_rect.get_center()
	var flash := clampf(_emit_flash, 0.0, 1.0)
	var compass_r := 19.5
	var active_alpha := 0.85 if defense_mode_enabled else 0.42

	# Circular vector compass basin
	draw_circle(c, compass_r, ThemePal.SOCKET_WELL)
	draw_arc(c, compass_r, 0.0, TAU, 48, Color(accent.r, accent.g, accent.b, 0.45 * active_alpha + 0.30 * flash), 1.15, true)
	draw_arc(c, 12.5, 0.0, TAU, 32, Color(accent.r, accent.g, accent.b, 0.16 * active_alpha), 0.85, true)

	# 16 compass degree ticks + subtle crosshairs
	for i in range(16):
		var a := float(i) * (TAU / 16.0)
		var dir := Vector2(cos(a), sin(a))
		var is_card := (i % 4 == 0)
		var inner_r := compass_r - (3.4 if is_card else 1.7)
		var t_col := Color(accent.r, accent.g, accent.b, (0.62 if is_card else 0.30) * active_alpha)
		draw_line(c + dir * inner_r, c + dir * compass_r, t_col, 0.95)

	# Rotating vector scan arc when Defense Mode is active
	if defense_mode_enabled:
		var scan_a := _anim_phase * 1.45
		draw_arc(c, 16.2, scan_a, scan_a + 0.95, 16, Color(accent.r, accent.g, accent.b, 0.34), 1.8, true)

	# Rotating directional vector rail emitter / barrel
	var b_dir := Vector2.RIGHT.rotated(_barrel_angle)
	var b_perp := Vector2(-b_dir.y, b_dir.x)
	var rail_col := ThemePal.BORDER_HIGHLIGHT.lerp(accent, 0.35 + 0.40 * flash)
	var needle_col := accent.lightened(0.15 + 0.45 * flash)

	# Twin sleek guide rails
	draw_line(c + b_perp * 2.4 + b_dir * 4.0, c + b_perp * 2.1 + b_dir * 19.5, rail_col, 1.3)
	draw_line(c - b_perp * 2.4 + b_dir * 4.0, c - b_perp * 2.1 + b_dir * 19.5, rail_col, 1.3)
	# Luminous central vector impulse needle + arrowhead
	draw_line(c + b_dir * 3.0, c + b_dir * 22.5, Color(needle_col.r, needle_col.g, needle_col.b, 0.28 + 0.35 * flash), 4.2)
	draw_line(c + b_dir * 3.0, c + b_dir * 22.5, needle_col, 1.8)
	var tip := c + b_dir * 24.5
	var base := c + b_dir * 19.5
	var head := PackedVector2Array([
		tip,
		base + b_perp * 3.0,
		base - b_perp * 3.0,
	])
	draw_colored_polygon(head, needle_col.lightened(0.25))

	# Central beveled pivot hub
	draw_circle(c, 7.2, ThemePal.CHASSIS_DARK)
	draw_arc(c, 7.2, 0.0, TAU, 24, Color(accent.r, accent.g, accent.b, 0.78), 1.2, true)
	draw_circle(c, 3.0, needle_col)
	draw_circle(c, 1.2, ThemePal.TEXT_PRIMARY)

	# Compact ammo readout at bottom of well
	if font != null:
		var lbl := "A:%d" % ammo
		var lbl_col := ThemePal.TEXT_PRIMARY if ammo > 0 else ThemePal.TEXT_MUTED
		_draw_centered_text(font, Vector2(c.x, well_rect.end.y - 4.2), lbl, 7, lbl_col, true)


func _draw() -> void:
	super._draw()
	if selected:
		var rng_col := Color(ThemePal.ACCENT_DEFENSE.r, ThemePal.ACCENT_DEFENSE.g, ThemePal.ACCENT_DEFENSE.b, 0.38)
		draw_arc(Vector2.ZERO, attack_range, 0.0, TAU, 96, rng_col, 1.5, true)


func _get_display_symbol() -> String:
	return "VEC"


func _get_display_subtitle() -> String:
	return "A:%d" % ammo


func serialize_state() -> Dictionary:
	var d := super.serialize_state()
	d["ammo"] = ammo
	d["fire_rate_buff"] = fire_rate_buff
	d["damage_buff"] = damage_buff
	d["attack_range"] = attack_range
	return d


func deserialize_state(data: Dictionary) -> void:
	super.deserialize_state(data)
	ammo = int(data.get("ammo", 0))
	fire_rate_buff = minf(MAX_FIRE_RATE_BUFF, float(data.get("fire_rate_buff", 0.0)))
	damage_buff = minf(MAX_DAMAGE_BUFF, float(data.get("damage_buff", 0.0)))
	attack_range = maxf(64.0, float(data.get("attack_range", attack_range)))
	queue_redraw()


func get_inspector_info() -> Dictionary:
	var info := super.get_inspector_info()
	info["defense_mode_enabled"] = defense_mode_enabled
	info["ammo"] = ammo
	info["fire_rate_buff"] = fire_rate_buff
	info["damage_buff"] = damage_buff
	info["attack_range"] = attack_range
	return info
