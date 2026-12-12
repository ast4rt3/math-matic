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


func _draw() -> void:
	super._draw()
	if selected:
		draw_arc(Vector2.ZERO, attack_range, 0.0, TAU, 64, Color(0.92, 0.30, 0.34, 0.35), 1.5)
	# Turret barrel
	var dir := Vector2.RIGHT.rotated(_barrel_angle)
	draw_circle(Vector2.ZERO, 10.0, Color(0.24, 0.26, 0.32))
	draw_line(Vector2.ZERO, dir * 24.0, Color(0.92, 0.34, 0.38), 5.0)
	draw_circle(Vector2.ZERO, 5.0, Color(0.92, 0.34, 0.38))


func _get_display_symbol() -> String:
	return "TUR"


func _get_display_subtitle() -> String:
	return "AMMO:%d" % ammo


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
