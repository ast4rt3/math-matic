extends Node2D

const MAX_FIRE_RATE_BUFF: float = 0.85
const MAX_DAMAGE_BUFF: float = 500.0
const MIN_FIRE_INTERVAL: float = 0.15
const FIRE_ALIGN_TOLERANCE: float = 0.18

var ammo: int = 0
var fire_rate_buff: float = 0.0
var damage_buff: float = 0.0

var base_fire_rate: float = 1.0 # seconds between shots
var base_damage: float = 1.0
var attack_range: float = 640.0
var sim_speed: float = 1.0
var active: bool = true

var time_since_last_shot: float = 0.0
var target: Node2D = null

@onready var head: Sprite2D = $Head
@onready var muzzle: Marker2D = $Head/Muzzle

var bullet_scene: PackedScene = preload("res://buildings/Bullet.tscn")


func _ready() -> void:
	add_to_group("turrets")


func _process(delta: float) -> void:
	if not active or sim_speed <= 0.0:
		return
	_step_combat(delta * sim_speed)


func sim_tick(_tick: int, efficiency: float = 1.0) -> void:
	if not active:
		return
	_step_combat(0.05 * clampf(efficiency, 0.0, 4.0))


func _step_combat(eff_dt: float) -> void:
	if eff_dt <= 0.0:
		return
	if target == null or not is_instance_valid(target) or global_position.distance_to(target.global_position) > attack_range:
		_find_target()

	time_since_last_shot = minf(time_since_last_shot + eff_dt, 10.0)

	if target != null and is_instance_valid(target) and head != null:
		var delta_vec := target.global_position - head.global_position
		if delta_vec.length_squared() < 1.0:
			return
		var target_angle := delta_vec.angle() + PI / 2.0
		head.rotation = lerp_angle(head.rotation, target_angle, clampf(10.0 * eff_dt, 0.0, 1.0))

		var angle_err := absf(angle_difference(head.rotation, target_angle))
		var fire_interval := maxf(MIN_FIRE_INTERVAL, base_fire_rate - fire_rate_buff)
		if angle_err <= FIRE_ALIGN_TOLERANCE and time_since_last_shot >= fire_interval and ammo > 0:
			shoot()


func _find_target() -> void:
	target = null
	if not is_inside_tree():
		return
	var best_dist_sq := attack_range * attack_range
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if enemy is Node2D and is_instance_valid(enemy):
			var d_sq := global_position.distance_squared_to(enemy.global_position)
			if d_sq <= best_dist_sq:
				best_dist_sq = d_sq
				target = enemy


func shoot() -> void:
	if ammo <= 0 or bullet_scene == null or muzzle == null:
		return
	ammo -= 1
	time_since_last_shot = 0.0

	var bullet := bullet_scene.instantiate()
	bullet.global_position = muzzle.global_position
	bullet.rotation = head.rotation - PI / 2.0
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


func can_receive(_source: Vector2i) -> bool:
	return true


func receive(val: float, _source: Vector2i) -> void:
	if is_equal_approx(val, 1.0):
		ammo = mini(ammo + 1, 999)
	elif val < 0.0:
		fire_rate_buff = minf(MAX_FIRE_RATE_BUFF, fire_rate_buff + absf(val) * 0.05)
	elif val > 1.0:
		damage_buff = minf(MAX_DAMAGE_BUFF, damage_buff + val)
