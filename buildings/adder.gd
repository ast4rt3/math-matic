extends Node2D

var pending_inputs: Dictionary = {} # Vector2i -> float
var output_value: float = 0.0
var output_ready: bool = false

var value_label: Label = null


func _ready() -> void:
	value_label = Label.new()
	value_label.text = ""
	value_label.add_theme_font_size_override("font_size", 14)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	value_label.position = Vector2(-32, -32)
	value_label.size = Vector2(64, 64)
	value_label.z_index = 20
	add_child(value_label)


func receive(val: float, source: Vector2i) -> void:
	pending_inputs[source] = val
	_try_compute()
	_update_label()


func _process(_delta: float) -> void:
	_try_compute()


func _try_compute() -> void:
	if not output_ready and pending_inputs.size() >= 2:
		var keys := pending_inputs.keys()
		var a: float = pending_inputs[keys[0]]
		var b: float = pending_inputs[keys[1]]
		pending_inputs.erase(keys[0])
		pending_inputs.erase(keys[1])
		output_value = a + b
		output_ready = true
		_update_label()


func can_receive(source: Vector2i) -> bool:
	if output_ready:
		return false
	if pending_inputs.has(source):
		return false
	if pending_inputs.size() >= 2:
		return false
	return true


func can_output() -> bool:
	return output_ready


func get_output_value() -> float:
	return output_value


func consume_output() -> void:
	output_ready = false
	output_value = 0.0
	_update_label()


func _update_label() -> void:
	if value_label == null:
		return
	if output_ready:
		value_label.text = str(int(output_value)) if is_equal_approx(output_value, round(output_value)) else str(output_value)
	elif pending_inputs.size() == 1:
		var keys := pending_inputs.keys()
		var v: float = pending_inputs[keys[0]]
		var s := str(int(v)) if is_equal_approx(v, round(v)) else str(v)
		value_label.text = s + " + ?"
	else:
		value_label.text = ""
