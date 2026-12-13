class_name BlueprintModal
extends Control

signal blueprint_load_requested(bp_data: Dictionary)
signal blueprint_save_current_requested(bp_name: String)
signal closed()

const UiIconScript := preload("res://scripts/ui/UiIcon.gd")

# Canonical Mathematical Atelier Palette
const COLOR_OVERLAY := Color(0.020, 0.031, 0.059, 0.80) # #05080F @ 80%
const COLOR_FLOOR := Color(0.043, 0.067, 0.118, 1.0) # #0B111E
const COLOR_RECESSED := Color(0.035, 0.055, 0.098, 0.96) # #090E19
const COLOR_BG := Color(0.055, 0.086, 0.149, 0.97) # #0E1626
const COLOR_CARD := Color(0.078, 0.122, 0.200, 0.96) # #141F33
const COLOR_CARD_HOVER := Color(0.110, 0.169, 0.275, 0.98) # #1C2B46
const COLOR_CARD_LOCKED := Color(0.047, 0.071, 0.118, 0.82) # #0C121E
const COLOR_BORDER := Color(0.165, 0.231, 0.345, 0.92) # #2A3B58
const COLOR_BORDER_SUBTLE := Color(0.118, 0.169, 0.259, 1.0) # #1E2B42
const COLOR_HIGHLIGHT := Color(0.243, 0.337, 0.494, 0.92) # #3E567E

const COLOR_GOLD := Color(0.957, 0.725, 0.259, 1.0) # #F4B942
const COLOR_CYAN := Color(0.298, 0.788, 0.941, 1.0) # #4CC9F0
const COLOR_EMERALD := Color(0.204, 0.827, 0.600, 1.0) # #34D399
const COLOR_RED := Color(0.973, 0.443, 0.443, 1.0) # #F87171
const COLOR_SLATE := Color(0.32, 0.44, 0.62, 1.0)
const COLOR_DIM := Color(0.18, 0.24, 0.34, 0.85)
const COLOR_TEXT := Color(0.929, 0.949, 0.980, 1.0) # #EDF2FA
const COLOR_MUTED := Color(0.545, 0.608, 0.706, 1.0) # #8B9BB4

var _ui_built: bool = false
var _has_selection: bool = false
var _selection_summary: String = ""
var _saved_count: int = 0

var _selection_label: Label = null
var _name_input: LineEdit = null
var _save_btn: Button = null
var _list_box: VBoxContainer = null


func _ready() -> void:
	_build_shell()
	visible = false


func open_modal(focus_save: bool = false) -> void:
	if not _ui_built:
		_build_shell()
	visible = true
	rebuild()
	if focus_save and is_instance_valid(_name_input):
		_name_input.grab_focus()
		_name_input.select_all()


func close_modal() -> void:
	visible = false
	closed.emit()


func toggle_modal() -> void:
	if visible:
		close_modal()
	else:
		open_modal(false)


func set_has_selection(has_sel: bool, summary: String = "") -> void:
	_has_selection = has_sel
	_selection_summary = summary
	if not _ui_built:
		return
	_refresh_save_bar()


func rebuild() -> void:
	if not _ui_built:
		_build_shell()
	_refresh_save_bar()
	if not is_instance_valid(_list_box):
		return

	for child in _list_box.get_children():
		child.queue_free()

	var bps: Array = []
	var sm := _get_save_manager()
	if sm != null and sm.has_method("load_blueprints"):
		var loaded = sm.load_blueprints()
		if loaded is Array:
			bps = loaded
	_saved_count = bps.size()

	if bps.is_empty():
		var empty_card := PanelContainer.new()
		empty_card.add_theme_stylebox_override("panel", _make_style(COLOR_RECESSED, COLOR_BORDER_SUBTLE, 8, 1, 20))
		_list_box.add_child(empty_card)

		var empty_lbl := Label.new()
		empty_lbl.text = "Drag with left mouse to select machines & belts, then save here."
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_lbl.add_theme_font_size_override("font_size", 12)
		empty_lbl.add_theme_color_override("font_color", COLOR_MUTED)
		empty_card.add_child(empty_lbl)
		return

	for entry in bps:
		if not (entry is Dictionary):
			continue
		_list_box.add_child(_create_blueprint_card(entry as Dictionary))


func _build_shell() -> void:
	if _ui_built:
		return
	_ui_built = true

	name = "BlueprintModal"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = COLOR_OVERLAY
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(640, 500)
	var frame_sb := _make_style(COLOR_BG, COLOR_BORDER, 12, 1, 16)
	frame_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	frame_sb.shadow_size = 24
	frame_sb.shadow_offset = Vector2(0, 4)
	frame.add_theme_stylebox_override("panel", frame_sb)
	center.add_child(frame)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	frame.add_child(vbox)

	# 2px top gold accent hairline
	var top_bar := ColorRect.new()
	top_bar.custom_minimum_size = Vector2(0, 2)
	top_bar.color = COLOR_GOLD
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(top_bar)

	# Header
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(hdr)

	hdr.add_child(UiIconScript.make("grid", COLOR_GOLD, 18.0))

	var title := Label.new()
	title.text = "BLUEPRINTS"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", COLOR_GOLD)
	hdr.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "Close"
	close_btn.tooltip_text = "Close (Esc)"
	close_btn.custom_minimum_size = Vector2(88, 34)
	close_btn.add_theme_font_size_override("font_size", 12)
	close_btn.focus_mode = Control.FOCUS_NONE
	_style_btn(close_btn, false, COLOR_CYAN)
	close_btn.pressed.connect(close_modal)
	hdr.add_child(close_btn)

	var divider := ColorRect.new()
	divider.custom_minimum_size = Vector2(0, 1)
	divider.color = COLOR_BORDER_SUBTLE
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(divider)

	# Top "Save Selection as Blueprint" bar
	var save_panel := PanelContainer.new()
	save_panel.add_theme_stylebox_override("panel", _make_style(COLOR_RECESSED, COLOR_BORDER_SUBTLE, 6, 1, 10))
	vbox.add_child(save_panel)

	var save_vbox := VBoxContainer.new()
	save_vbox.add_theme_constant_override("separation", 8)
	save_panel.add_child(save_vbox)

	_selection_label = Label.new()
	_selection_label.text = "Drag with left mouse to select machines & belts, then save here."
	_selection_label.add_theme_font_size_override("font_size", 11)
	_selection_label.add_theme_color_override("font_color", COLOR_MUTED)
	save_vbox.add_child(_selection_label)

	var save_row := HBoxContainer.new()
	save_row.add_theme_constant_override("separation", 8)
	save_vbox.add_child(save_row)

	_name_input = LineEdit.new()
	_name_input.placeholder_text = "Blueprint name (e.g. Fast Adder Row)"
	_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_input.custom_minimum_size = Vector2(0, 34)
	_name_input.add_theme_stylebox_override("normal", _make_style(COLOR_CARD, COLOR_BORDER, 7, 1, 8))
	_name_input.add_theme_stylebox_override("focus", _make_style(COLOR_CARD, COLOR_CYAN, 7, 2, 8))
	_name_input.add_theme_color_override("font_color", COLOR_TEXT)
	_name_input.add_theme_color_override("font_placeholder_color", COLOR_MUTED)
	_name_input.text_submitted.connect(func(_t: String): _on_save_pressed())
	_name_input.gui_input.connect(_on_name_input_gui_input)
	save_row.add_child(_name_input)

	_save_btn = Button.new()
	_save_btn.text = "Save Current Selection"
	_save_btn.custom_minimum_size = Vector2(180, 34)
	_save_btn.focus_mode = Control.FOCUS_NONE
	_save_btn.add_theme_font_size_override("font_size", 12)
	_save_btn.pressed.connect(_on_save_pressed)
	save_row.add_child(_save_btn)

	_refresh_save_bar()

	# Scrollable list of saved blueprints
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_list_box)


func _refresh_save_bar() -> void:
	if is_instance_valid(_save_btn):
		_save_btn.disabled = not _has_selection
		_style_btn(_save_btn, _has_selection, COLOR_EMERALD if _has_selection else COLOR_SLATE)
	if is_instance_valid(_selection_label):
		if _has_selection:
			var detail := _selection_summary if not _selection_summary.is_empty() else "Ready to save"
			_selection_label.text = "Current Selection: %s" % detail
			_selection_label.add_theme_color_override("font_color", COLOR_CYAN)
		else:
			_selection_label.text = "Drag with left mouse to select machines & belts, then save here."
			_selection_label.add_theme_color_override("font_color", COLOR_MUTED)


func _on_save_pressed() -> void:
	if not _has_selection:
		return
	var bp_name := _name_input.text.strip_edges() if is_instance_valid(_name_input) else ""
	if bp_name.is_empty():
		bp_name = "Blueprint %d" % (_saved_count + 1)
	if is_instance_valid(_name_input):
		_name_input.text = ""
	blueprint_save_current_requested.emit(bp_name)


func _on_name_input_gui_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		close_modal()
		get_viewport().set_input_as_handled()


func _create_blueprint_card(bp: Dictionary) -> PanelContainer:
	var bp_id := str(bp.get("id", ""))
	var bp_name := str(bp.get("name", "Blueprint"))
	var sz_arr = bp.get("size", [0, 0])
	var w := int(sz_arr[0]) if (sz_arr is Array and sz_arr.size() >= 1) else 0
	var h := int(sz_arr[1]) if (sz_arr is Array and sz_arr.size() >= 2) else 0
	var b_arr = bp.get("buildings", [])
	var w_arr = bp.get("wires", [])
	var b_count := int(bp.get("building_count", b_arr.size() if b_arr is Array else 0))
	var w_count := int(bp.get("wire_count", w_arr.size() if w_arr is Array else 0))

	var card := PanelContainer.new()
	var sb := _make_style(COLOR_CARD, COLOR_BORDER, 7, 1, 10)
	sb.border_width_left = 3
	sb.border_color = COLOR_GOLD
	card.add_theme_stylebox_override("panel", sb)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)

	var info_box := VBoxContainer.new()
	info_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_box.add_theme_constant_override("separation", 3)
	row.add_child(info_box)

	var name_lbl := Label.new()
	name_lbl.text = bp_name
	name_lbl.add_theme_font_size_override("font_size", 13)
	name_lbl.add_theme_color_override("font_color", COLOR_TEXT)
	name_lbl.clip_text = true
	info_box.add_child(name_lbl)

	var b_word := "machine" if b_count == 1 else "machines"
	var w_word := "belt" if w_count == 1 else "belts"
	var meta_lbl := Label.new()
	meta_lbl.text = "%dx%d · %d %s · %d %s" % [w, h, b_count, b_word, w_count, w_word]
	meta_lbl.add_theme_font_size_override("font_size", 11)
	meta_lbl.add_theme_color_override("font_color", COLOR_MUTED)
	info_box.add_child(meta_lbl)

	var place_btn := Button.new()
	place_btn.text = "Place"
	place_btn.custom_minimum_size = Vector2(78, 32)
	place_btn.focus_mode = Control.FOCUS_NONE
	place_btn.add_theme_font_size_override("font_size", 12)
	_style_btn(place_btn, true, COLOR_CYAN)
	var bp_copy := bp.duplicate(true)
	place_btn.pressed.connect(func():
		blueprint_load_requested.emit(bp_copy)
		close_modal()
	)
	row.add_child(place_btn)

	var del_btn := Button.new()
	del_btn.text = "Delete"
	del_btn.custom_minimum_size = Vector2(72, 32)
	del_btn.focus_mode = Control.FOCUS_NONE
	del_btn.add_theme_font_size_override("font_size", 12)
	_style_btn(del_btn, false, COLOR_RED)
	del_btn.pressed.connect(func():
		var sm := _get_save_manager()
		if sm != null and sm.has_method("delete_blueprint"):
			sm.delete_blueprint(bp_id)
		rebuild()
	)
	row.add_child(del_btn)

	return card


func _make_style(bg: Color, border: Color, radius: int, bw: int, pad: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	return sb


func _style_btn(btn: Button, active: bool = false, accent: Color = COLOR_CYAN) -> void:
	var active_bg := Color(
		lerpf(COLOR_CARD.r, accent.r, 0.22),
		lerpf(COLOR_CARD.g, accent.g, 0.22),
		lerpf(COLOR_CARD.b, accent.b, 0.22),
		0.98
	)
	var bg := active_bg if active else COLOR_CARD
	var hover_bg := active_bg.lightened(0.08) if active else COLOR_CARD_HOVER
	var border := accent if active else COLOR_BORDER
	btn.add_theme_stylebox_override("normal", _make_style(bg, border, 7, 1, 6))
	btn.add_theme_stylebox_override("hover", _make_style(hover_bg, accent, 7, 1, 6))
	btn.add_theme_stylebox_override("pressed", _make_style(bg.darkened(0.15), accent, 7, 1, 6))
	btn.add_theme_stylebox_override("disabled", _make_style(COLOR_CARD_LOCKED, COLOR_DIM, 7, 1, 6))
	btn.add_theme_color_override("font_color", COLOR_TEXT)
	btn.add_theme_color_override("font_disabled_color", COLOR_MUTED)


func _get_save_manager() -> Node:
	if not is_inside_tree():
		return null
	var tree := get_tree()
	if tree != null and tree.root != null:
		return tree.root.get_node_or_null("SaveManager")
	return null
