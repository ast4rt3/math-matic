class_name WireTooltip
extends PanelContainer

const COLOR_BG := Color(0.07, 0.09, 0.13, 0.95)
const COLOR_BORDER := Color(0.24, 0.78, 0.95, 0.90)
const COLOR_TEXT := Color(0.93, 0.96, 1.0, 1.0)
const COLOR_MUTED := Color(0.62, 0.70, 0.80, 1.0)
const COLOR_CYAN := Color(0.26, 0.88, 0.98, 1.0)
const COLOR_EMERALD := Color(0.25, 0.88, 0.58, 1.0)
const COLOR_RED := Color(0.95, 0.36, 0.40, 1.0)

var _header_label: Label
var _throughput_label: Label
var _items_label: Label
var _ui_built: bool = false


func _ready() -> void:
	_build_ui()
	visible = false


func _build_ui() -> void:
	if _ui_built:
		return
	_ui_built = true

	name = "WireTooltip"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 50
	custom_minimum_size = Vector2(210, 0)

	var sb := StyleBoxFlat.new()
	sb.bg_color = COLOR_BG
	sb.border_color = COLOR_BORDER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(8)
	add_theme_stylebox_override("panel", sb)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 3)
	add_child(vbox)

	_header_label = Label.new()
	_header_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_label.add_theme_font_size_override("font_size", 12)
	_header_label.add_theme_color_override("font_color", COLOR_CYAN)
	vbox.add_child(_header_label)

	_throughput_label = Label.new()
	_throughput_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_throughput_label.add_theme_font_size_override("font_size", 11)
	_throughput_label.add_theme_color_override("font_color", COLOR_EMERALD)
	vbox.add_child(_throughput_label)

	_items_label = Label.new()
	_items_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_items_label.add_theme_font_size_override("font_size", 11)
	_items_label.add_theme_color_override("font_color", COLOR_TEXT)
	vbox.add_child(_items_label)


func update_inspection(info: Dictionary, screen_pos: Vector2) -> void:
	if not _ui_built:
		_build_ui()

	if info.is_empty() or not bool(info.get("has_wire", false)):
		visible = false
		return

	var w_type: String = str(info.get("type", "wire"))
	var tier: int = int(info.get("tier", 1))
	var ips: float = float(info.get("throughput_ips", 0.0))
	var items: Array = info.get("items", [])

	var type_name := "Wire"
	match w_type:
		"crossing":
			type_name = "Crossing Bridge"
		"junction":
			type_name = "Junction"
		_:
			type_name = "Conduit Wire"

	_header_label.text = "%s Mk%d" % [type_name, tier]
	_throughput_label.text = "Throughput: %.1f items/s  (%d in flight)" % [ips, items.size()]

	if items.is_empty():
		_items_label.text = "Idle — no items on tile"
		_items_label.add_theme_color_override("font_color", COLOR_MUTED)
	else:
		var lines: Array[String] = []
		var has_err := false
		for entry in items:
			if not (entry is Dictionary):
				continue
			var mv := MathValue.from_wire_tuple(
				int(entry.get("kind", 0)),
				int(entry.get("num", 0)),
				int(entry.get("den", 1)),
				float(entry.get("fval", 0.0)),
				int(entry.get("err", 0)),
				int(entry.get("complexity", 0))
			)
			if mv.is_error():
				has_err = true
			var kind_str := _kind_name(mv.kind)
			var val_str := mv.canonical_key()
			if mv.is_rational():
				val_str = "%s (= %.4g)" % [val_str, mv.to_float()]
			elif mv.is_int() and mv.is_prime():
				val_str += " [Prime]"
			var lane := str(entry.get("lane", ""))
			var lane_prefix := ("[%s] " % lane.to_upper()) if (lane == "x" or lane == "y") else ""
			lines.append("%s%s  (%s, C=%d)" % [lane_prefix, val_str, kind_str, mv.complexity])
		_items_label.text = "\n".join(lines)
		_items_label.add_theme_color_override("font_color", COLOR_RED if has_err else COLOR_TEXT)

	visible = true
	reset_size()
	_position_near(screen_pos)


func hide_tooltip() -> void:
	visible = false


func _position_near(screen_pos: Vector2) -> void:
	var vp := get_viewport()
	var vp_size := vp.get_visible_rect().size if vp != null else Vector2(1280, 720)
	var offset := Vector2(18.0, 18.0)
	var target := screen_pos + offset
	var sz := size
	if target.x + sz.x > vp_size.x - 10.0:
		target.x = screen_pos.x - sz.x - 14.0
	if target.y + sz.y > vp_size.y - 10.0:
		target.y = screen_pos.y - sz.y - 14.0
	position = Vector2(maxf(8.0, target.x), maxf(8.0, target.y))


func _kind_name(k: int) -> String:
	match k:
		MathValue.Kind.INT:
			return "INT"
		MathValue.Kind.RATIONAL:
			return "RATIONAL"
		MathValue.Kind.FLOAT:
			return "FLOAT"
		MathValue.Kind.ERROR:
			return "ERROR"
		_:
			return "VAL"
