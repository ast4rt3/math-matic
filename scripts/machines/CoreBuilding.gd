extends BuildingBase
class_name CoreBuilding

var economy_manager: EconomyManager = null
var research_manager: ResearchManager = null

var total_delivered: int = 0
var last_delivered_key: String = ""
var local_inventory: Dictionary = {}


func _on_setup() -> void:
	status = Status.RUNNING
	status_message = "Ready for deliveries"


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

	if economy_manager != null:
		economy_manager.on_number_delivered(mv, research_manager)
	elif research_manager != null:
		research_manager.on_number_delivered(mv)


func _get_display_symbol() -> String:
	return "CORE"


func _get_display_subtitle() -> String:
	if economy_manager != null:
		return "$%.0f | %d" % [economy_manager.credits, total_delivered]
	return "%d recv" % total_delivered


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
