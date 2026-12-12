extends BuildingBase
class_name ComputeGenerator

var compute_capacity: float = 40.0


func _on_setup() -> void:
	status = Status.RUNNING
	status_message = "+%.0f CU" % compute_capacity


func apply_config(cfg: Dictionary) -> void:
	if cfg.has("compute_capacity"):
		compute_capacity = maxf(0.0, float(cfg["compute_capacity"]))
	status = Status.RUNNING
	status_message = "+%.0f CU" % compute_capacity
	_redraw_dirty = true


func get_compute_draw() -> float:
	return 0.0


func get_compute_bonus() -> float:
	return compute_capacity


func _get_display_symbol() -> String:
	return "+%.0f" % compute_capacity


func _get_display_subtitle() -> String:
	return "COMPUTE"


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
