class_name WireTooltip
extends PanelContainer

const COLOR_BG := Color(0.055, 0.086, 0.149, 0.95) # #0E1626
const COLOR_RECESSED := Color(0.043, 0.067, 0.118, 0.96) # #0B111E
const COLOR_BORDER := Color(0.165, 0.231, 0.345, 0.92) # #2A3B58
const COLOR_TEXT := Color(0.929, 0.949, 0.980, 1.0) # #EDF2FA
const COLOR_MUTED := Color(0.545, 0.608, 0.706, 1.0) # #8B9BB4

const COLOR_T1 := Color(0.220, 0.741, 0.973, 1.0) # #38BDF8
const COLOR_T2 := Color(0.957, 0.725, 0.259, 1.0) # #F4B942
const COLOR_T3 := Color(0.753, 0.518, 0.988, 1.0) # #C084FC
const COLOR_BRIDGE := Color(0.180, 0.769, 0.714, 1.0) # #2EC4B6
const COLOR_BRANCH := Color(0.914, 0.847, 0.651, 1.0) # #E9D8A6

const COLOR_EMERALD := Color(0.204, 0.827, 0.600, 1.0) # #34D399
const COLOR_CYAN := Color(0.298, 0.788, 0.941, 1.0) # #4CC9F0
const COLOR_CORAL := Color(0.984, 0.443, 0.522, 1.0) # #FB7185
const COLOR_RED := Color(0.973, 0.443, 0.443, 1.0) # #F87171

var _header_label: Label
var _tier_pill: PanelContainer
var _tier_label: Label
var _throughput_label: Label
var _rows_box: VBoxContainer
var _ui_built: bool = false


func _ready() -> void:
	_build_ui()
	visible = false


func _make_style(bg: Color, border: Color, radius: int, bw: int, pad: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	return sb


func _build_ui() -> void:
	if _ui_built:
		return
	_ui_built = true

	name = "WireTooltip"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 50
	custom_minimum_size = Vector2(228, 0)

	add_theme_stylebox_override("panel", _make_style(COLOR_BG, COLOR_T1, 9, 1, 9))

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 5)
	add_child(vbox)

	var hdr := HBoxContainer.new()
	hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr.add_theme_constant_override("separation", 8)
	vbox.add_child(hdr)

	_header_label = Label.new()
	_header_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header_label.add_theme_font_size_override("font_size", 12)
	_header_label.add_theme_color_override("font_color", COLOR_T1)
	hdr.add_child(_header_label)

	_tier_pill = PanelContainer.new()
	_tier_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tier_pill.add_theme_stylebox_override("panel", _make_style(COLOR_RECESSED, COLOR_T1, 5, 1, 3))
	hdr.add_child(_tier_pill)

	_tier_label = Label.new()
	_tier_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tier_label.add_theme_font_size_override("font_size", 10)
	_tier_label.add_theme_color_override("font_color", COLOR_T1)
	_tier_pill.add_child(_tier_label)

	_throughput_label = Label.new()
	_throughput_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_throughput_label.add_theme_font_size_override("font_size", 11)
	_throughput_label.add_theme_color_override("font_color", COLOR_EMERALD)
	vbox.add_child(_throughput_label)

	var sep := HSeparator.new()
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(sep)

	_rows_box = VBoxContainer.new()
	_rows_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows_box.add_theme_constant_override("separation", 3)
	vbox.add_child(_rows_box)


func update_inspection(info: Dictionary, screen_pos: Vector2) -> void:
	if not _ui_built:
		_build_ui()

	if info.is_empty() or not bool(info.get("has_wire", false)):
		visible = false
		return

	var w_type: String = str(info.get("type", "wire"))
	var tier: int = clampi(int(info.get("tier", 1)), 1, 3)
	var ips: float = float(info.get("throughput_ips", 0.0))
	var items: Array = info.get("items", [])

	var nerdy := _is_nerdy_mode()
	var tier_tag: String = str(["", "Mk I", "Mk II", "Mk III"][tier]) if nerdy else str(["", "Tier 1", "Tier 2", "Tier 3"][tier])
	var accent := COLOR_T1
	var type_name := "Conduit" if nerdy else "Basic Belt"
	match w_type:
		"crossing":
			type_name = "Orthogonal Bridge" if nerdy else "Belt Overpass"
			accent = COLOR_BRIDGE
		"junction":
			type_name = "Branch Node" if nerdy else "Belt Junction"
			accent = COLOR_BRANCH
		_:
			if tier == 2:
				type_name = "Gilded Conduit" if nerdy else "Fast Belt"
				accent = COLOR_T2
			elif tier == 3:
				type_name = "Prismatic Bus" if nerdy else "Turbo Belt"
				accent = COLOR_T3
			else:
				type_name = "Conduit" if nerdy else "Basic Belt"
				accent = COLOR_T1

	var panel_sb := _make_style(COLOR_BG, accent, 9, 1, 9)
	panel_sb.border_width_top = 2
	add_theme_stylebox_override("panel", panel_sb)

	_header_label.text = type_name
	_header_label.add_theme_color_override("font_color", accent)
	_tier_label.text = tier_tag
	_tier_label.add_theme_color_override("font_color", accent)
	_tier_pill.add_theme_stylebox_override("panel", _make_style(accent.darkened(0.78), accent, 5, 1, 3))

	_throughput_label.text = "Flow: %.1f/s  ·  %d in transit" % [ips, items.size()]

	for child in _rows_box.get_children():
		child.queue_free()

	if items.is_empty():
		var idle_lbl := Label.new()
		idle_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		idle_lbl.text = "Quiet — no values on conduit" if nerdy else "Quiet — nothing riding this belt"
		idle_lbl.add_theme_font_size_override("font_size", 11)
		idle_lbl.add_theme_color_override("font_color", COLOR_MUTED)
		_rows_box.add_child(idle_lbl)
	else:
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
			var val_col := _value_color(mv)
			var val_str := mv.canonical_key()
			if mv.is_error():
				val_str = "∅ ERR" if nerdy else "✨ Fizzle Scrap"
			elif mv.is_rational():
				val_str = "%s = %.4f" % [val_str, mv.to_float()]
			elif mv.is_int() and mv.is_prime():
				val_str += " ★ℙ" if nerdy else " ★ Unbreakable"

			var row := HBoxContainer.new()
			row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_theme_constant_override("separation", 8)
			_rows_box.add_child(row)

			var lane := str(entry.get("lane", ""))
			var lane_prefix := ("[%s] " % lane.to_upper()) if (lane == "x" or lane == "y") else ""

			var v_lbl := Label.new()
			v_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			v_lbl.text = "%s%s" % [lane_prefix, val_str]
			v_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			v_lbl.add_theme_font_size_override("font_size", 11)
			v_lbl.add_theme_color_override("font_color", val_col)
			row.add_child(v_lbl)

			var meta_lbl := Label.new()
			meta_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if nerdy:
				meta_lbl.text = "%s · c=%d" % [_kind_name(mv.kind, true), mv.complexity]
			else:
				meta_lbl.text = "%s · Steps: %d" % [_kind_name(mv.kind, false), mv.complexity]
			meta_lbl.add_theme_font_size_override("font_size", 10)
			meta_lbl.add_theme_color_override("font_color", COLOR_MUTED)
			row.add_child(meta_lbl)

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


func _value_color(mv: MathValue) -> Color:
	if mv.is_error():
		return COLOR_RED
	if mv.is_rational():
		return COLOR_EMERALD
	if mv.kind == MathValue.Kind.FLOAT:
		return COLOR_T3
	if mv.is_int():
		if mv.is_prime():
			return COLOR_T2
		if mv.num < 0:
			return COLOR_CORAL
		if mv.num >= 10:
			return COLOR_CYAN
	return COLOR_TEXT


func _kind_name(k: int, nerdy: bool = false) -> String:
	match k:
		MathValue.Kind.INT:
			return "ℤ" if nerdy else "Whole"
		MathValue.Kind.RATIONAL:
			return "ℚ" if nerdy else "Slice"
		MathValue.Kind.FLOAT:
			return "ℝ" if nerdy else "Decimal"
		MathValue.Kind.ERROR:
			return "∅" if nerdy else "Scrap"
		_:
			return "VAL"


func _is_nerdy_mode() -> bool:
	if not is_inside_tree():
		return false
	var tree := get_tree()
	if tree != null and tree.root != null:
		var sm := tree.root.get_node_or_null("SaveManager")
		if sm != null and sm.get("nerdy_mode") != null:
			return bool(sm.get("nerdy_mode"))
	return false
