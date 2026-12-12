extends Node2D

var speed: float = 400.0
var damage: float = 1.0
var max_range: float = 1200.0
var sim_speed: float = 1.0
var traveled_distance: float = 0.0

@onready var label: Label = $Label
@onready var area_2d: Area2D = $Area2D


func _ready() -> void:
	if area_2d:
		area_2d.collision_layer = 2
		area_2d.collision_mask = 2
	_update_label()


func set_damage(value: float) -> void:
	damage = value
	_update_label()


func _update_label() -> void:
	if label == null:
		return
	if is_equal_approx(damage, round(damage)):
		label.text = str(int(round(damage)))
	else:
		label.text = "%.1f" % damage


func _process(delta: float) -> void:
	var step := speed * maxf(0.0, sim_speed) * delta
	if step <= 0.0:
		return
	position += Vector2.RIGHT.rotated(rotation) * step
	traveled_distance += step
	if traveled_distance >= max_range:
		queue_free()


func _on_area_2d_area_entered(area: Area2D) -> void:
	if area == null:
		return
	var target_parent := area.get_parent()
	if target_parent == null or not is_instance_valid(target_parent):
		return
	if target_parent.is_in_group("enemies"):
		if target_parent.has_method("take_damage"):
			target_parent.take_damage(damage)
		queue_free()
