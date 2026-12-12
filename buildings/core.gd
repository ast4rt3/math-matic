# buildings/core.gd
extends Node2D

var currency: Dictionary = { 1.0: 50 }

@onready var label: Label = $CounterLabel


func _ready() -> void:
	update_label()


func receive(value: float, _source: Vector2i) -> void:
	if currency.has(value):
		currency[value] += 1
	else:
		currency[value] = 1
	update_label()


func get_output_value() -> float:
	return 0.0


func spend(value: float, amount: int) -> bool:
	if currency.has(value) and currency[value] >= amount:
		currency[value] -= amount
		update_label()
		return true
	var int_val := int(value)
	if currency.has(int_val) and currency[int_val] >= amount:
		currency[int_val] -= amount
		update_label()
		return true
	return false


func update_label() -> void:
	if label == null:
		return
	var text := ""
	for val in currency.keys():
		var val_str := str(int(val)) if is_equal_approx(float(val), float(int(val))) else str(val)
		text += val_str + "'s: " + str(currency[val]) + "\n"
	label.text = text.strip_edges()


func get_currency_text() -> String:
	return label.text if label != null else ""
