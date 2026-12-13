class_name FieldGuideModal
extends Control

signal closed()

const UiIconScript := preload("res://scripts/ui/UiIcon.gd")

const COLOR_OVERLAY := Color(0.020, 0.031, 0.059, 0.80) # #05080F @ 80%
const COLOR_FLOOR := Color(0.043, 0.067, 0.118, 1.0) # #0B111E
const COLOR_RECESSED := Color(0.035, 0.055, 0.098, 0.96) # #090E19
const COLOR_BG := Color(0.055, 0.086, 0.149, 0.97) # #0E1626
const COLOR_CARD := Color(0.078, 0.122, 0.200, 0.96) # #141F33
const COLOR_CARD_HOVER := Color(0.110, 0.169, 0.275, 0.98) # #1C2B46
const COLOR_CARD_UNLOCKED := Color(0.102, 0.141, 0.212, 0.98)
const COLOR_CARD_LOCKED := Color(0.047, 0.071, 0.118, 0.86) # #0C121E
const COLOR_BORDER := Color(0.165, 0.231, 0.345, 0.92) # #2A3B58
const COLOR_BORDER_SUBTLE := Color(0.118, 0.169, 0.259, 1.0) # #1E2B42
const COLOR_HIGHLIGHT := Color(0.243, 0.337, 0.494, 0.92) # #3E567E

const COLOR_GOLD := Color(0.957, 0.725, 0.259, 1.0) # #F4B942
const COLOR_CYAN := Color(0.298, 0.788, 0.941, 1.0) # #4CC9F0
const COLOR_MINT := Color(0.180, 0.769, 0.714, 1.0) # #2EC4B6
const COLOR_AMETHYST := Color(0.702, 0.533, 1.000, 1.0) # #B388FF
const COLOR_EMERALD := Color(0.204, 0.827, 0.600, 1.0) # #34D399
const COLOR_TEXT := Color(0.929, 0.949, 0.980, 1.0) # #EDF2FA
const COLOR_MUTED := Color(0.545, 0.608, 0.706, 1.0) # #8B9BB4

const STAGE_HINTS: Dictionary = {
	1: "Number Taps & Adders",
	2: "Slices & Leftovers",
	3: "Multipliers & Patterns",
	4: "Recipe Boxes & Powers",
	5: "Flow Sensors & Streams",
	6: "Blenders & Vaults",
}

const STAGE_NAMES: Dictionary = {
	1: "Stage 1 · Garage",
	2: "Stage 2 · Bakery",
	3: "Stage 3 · Workshop",
	4: "Stage 4 · Plant",
	5: "Stage 5 · Flow Mill",
	6: "Stage 6 · Prism Works",
}

var field_guide: Node = null

var _ui_built: bool = false
var _connected_events: bool = false
var _progress_label: Label = null
var _nerdy_check: CheckButton = null
var _grid: GridContainer = null


func _ready() -> void:
	_build_shell()
	visible = false


func setup(p_field_guide: Node) -> void:
	field_guide = p_field_guide
	if not _ui_built:
		_build_shell()
	if not _connected_events:
		var events := _get_events()
		if events != null:
			_connected_events = true
			if events.has_signal("aha_sticker_unlocked"):
				events.connect("aha_sticker_unlocked", _on_sticker_unlocked)
			if events.has_signal("nerdy_mode_changed"):
				events.connect("nerdy_mode_changed", _on_nerdy_mode_changed)
	_sync_nerdy_toggle()


func open_modal() -> void:
	visible = true
	_sync_nerdy_toggle()
	rebuild()


func close_modal() -> void:
	visible = false
	closed.emit()


func toggle_modal() -> void:
	if visible:
		close_modal()
	else:
		open_modal()


func _build_shell() -> void:
	if _ui_built:
		return
	_ui_built = true

	name = "FieldGuideModal"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = COLOR_OVERLAY
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)

	var frame := PanelContainer.new()
	var frame_sb := _make_style(COLOR_BG, COLOR_BORDER, 12, 1, 16)
	frame_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.52)
	frame_sb.shadow_size = 24
	frame_sb.shadow_offset = Vector2(0, 4)
	frame.add_theme_stylebox_override("panel", frame_sb)
	margin.add_child(frame)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	frame.add_child(vbox)

	# 2px top gold accent hairline
	var top_bar := ColorRect.new()
	top_bar.custom_minimum_size = Vector2(0, 2)
	top_bar.color = COLOR_GOLD
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(top_bar)

	# Header: UiIcon("book") + FIELD GUIDE + compact N / 12 pill + Nerdy Mode toggle + Close
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 12)
	hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(hdr)

	hdr.add_child(UiIconScript.make("book", COLOR_GOLD, 20.0))

	var title := Label.new()
	title.text = "FIELD GUIDE"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", COLOR_GOLD)
	hdr.add_child(title)

	# Compact progress pill
	var prog_pill := PanelContainer.new()
	var prog_sb := _make_style(COLOR_RECESSED, Color(0.957, 0.725, 0.259, 0.55), 6, 1, 6)
	prog_sb.content_margin_left = 10
	prog_sb.content_margin_right = 10
	prog_pill.add_theme_stylebox_override("panel", prog_sb)
	hdr.add_child(prog_pill)

	_progress_label = Label.new()
	_progress_label.text = "0 / 12"
	_progress_label.add_theme_font_size_override("font_size", 12)
	_progress_label.add_theme_color_override("font_color", COLOR_GOLD)
	prog_pill.add_child(_progress_label)

	# Live Nerdy Mode toggle
	var nerdy_pill := PanelContainer.new()
	var nerdy_sb := _make_style(COLOR_RECESSED, Color(0.298, 0.788, 0.941, 0.50), 6, 1, 3)
	nerdy_sb.content_margin_left = 8
	nerdy_sb.content_margin_right = 6
	nerdy_pill.add_theme_stylebox_override("panel", nerdy_sb)
	hdr.add_child(nerdy_pill)

	_nerdy_check = CheckButton.new()
	_nerdy_check.text = "Nerdy Mode"
	_nerdy_check.tooltip_text = "Show formal mathematical terms and notation"
	_nerdy_check.focus_mode = Control.FOCUS_NONE
	_nerdy_check.add_theme_font_size_override("font_size", 12)
	_nerdy_check.add_theme_color_override("font_color", COLOR_CYAN)
	_nerdy_check.toggled.connect(_on_nerdy_check_toggled)
	nerdy_pill.add_child(_nerdy_check)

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

	# Responsive scrollable 3-column grid
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	var grid_margin := MarginContainer.new()
	grid_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid_margin.add_theme_constant_override("margin_left", 4)
	grid_margin.add_theme_constant_override("margin_right", 8)
	grid_margin.add_theme_constant_override("margin_top", 4)
	grid_margin.add_theme_constant_override("margin_bottom", 8)
	scroll.add_child(grid_margin)

	_grid = GridContainer.new()
	_grid.columns = 3
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 12)
	grid_margin.add_child(_grid)


func rebuild() -> void:
	if not is_instance_valid(_grid):
		return

	for child in _grid.get_children():
		child.queue_free()

	var stickers: Array = []
	var unlocked_count := 0
	var total_count := 0

	if field_guide != null and field_guide.has_method("get_all_stickers"):
		stickers = field_guide.get_all_stickers()
		if field_guide.has_method("get_unlocked_count"):
			unlocked_count = int(field_guide.get_unlocked_count())
		if field_guide.has_method("get_total_count"):
			total_count = int(field_guide.get_total_count())
		else:
			total_count = stickers.size()

	if is_instance_valid(_progress_label):
		_progress_label.text = "%d / %d" % [unlocked_count, total_count]

	if stickers.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "No Field Guide stickers registered yet — start delivering numbers to discover hidden workshop tricks!"
		empty_lbl.add_theme_font_size_override("font_size", 13)
		empty_lbl.add_theme_color_override("font_color", COLOR_MUTED)
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_grid.add_child(empty_lbl)
		return

	for i in range(stickers.size()):
		var entry = stickers[i]
		if not (entry is Dictionary):
			continue
		var card := _create_sticker_card(entry as Dictionary, i + 1)
		_grid.add_child(card)


func _create_sticker_card(s: Dictionary, index_num: int) -> PanelContainer:
	var unlocked: bool = bool(s.get("unlocked", false))
	var title: String = str(s.get("title", "Secret Trick"))
	var math_name: String = str(s.get("math_name", "Mathematics"))
	var stage: int = clampi(int(s.get("stage", 1)), 1, 6)
	var blurb: String = str(s.get("blurb", ""))
	var current: int = int(s.get("current", 0))
	var target: int = maxi(1, int(s.get("target", 1)))

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(260, 148)

	if unlocked:
		var sb := _make_style(COLOR_CARD_UNLOCKED, COLOR_GOLD, 10, 2, 12)
		sb.border_width_top = 3
		sb.shadow_color = Color(0.957, 0.725, 0.259, 0.14)
		sb.shadow_size = 8
		card.add_theme_stylebox_override("panel", sb)
	else:
		var sb := _make_style(COLOR_CARD_LOCKED, COLOR_BORDER, 10, 1, 12)
		card.add_theme_stylebox_override("panel", sb)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 7)
	card.add_child(vbox)

	# Top row: stage tag + status
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 6)
	vbox.add_child(top_row)

	var stage_pill := PanelContainer.new()
	var stage_col := COLOR_GOLD if unlocked else COLOR_MUTED
	stage_pill.add_theme_stylebox_override("panel", _make_style(COLOR_FLOOR, stage_col, 6, 1, 3))
	top_row.add_child(stage_pill)

	var stage_lbl := Label.new()
	stage_lbl.text = str(STAGE_NAMES.get(stage, "Stage %d" % stage))
	stage_lbl.add_theme_font_size_override("font_size", 10)
	stage_lbl.add_theme_color_override("font_color", stage_col)
	stage_pill.add_child(stage_lbl)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(spacer)

	if unlocked:
		var math_pill := PanelContainer.new()
		math_pill.add_theme_stylebox_override("panel", _make_style(COLOR_CYAN.darkened(0.78), COLOR_CYAN, 6, 1, 4))
		top_row.add_child(math_pill)

		var math_lbl := Label.new()
		math_lbl.text = math_name
		math_lbl.add_theme_font_size_override("font_size", 10)
		math_lbl.add_theme_color_override("font_color", COLOR_CYAN)
		math_pill.add_child(math_lbl)
	else:
		var lock_row := HBoxContainer.new()
		lock_row.add_theme_constant_override("separation", 4)
		lock_row.alignment = BoxContainer.ALIGNMENT_CENTER
		top_row.add_child(lock_row)

		lock_row.add_child(UiIconScript.make("lock", COLOR_MUTED, 12.0))

		var lock_lbl := Label.new()
		lock_lbl.text = "#%d" % index_num
		lock_lbl.add_theme_font_size_override("font_size", 11)
		lock_lbl.add_theme_color_override("font_color", COLOR_MUTED)
		lock_row.add_child(lock_lbl)

	if unlocked:
		var title_row := HBoxContainer.new()
		title_row.add_theme_constant_override("separation", 6)
		title_row.alignment = BoxContainer.ALIGNMENT_CENTER
		vbox.add_child(title_row)

		title_row.add_child(UiIconScript.make("upgrade", COLOR_GOLD, 14.0))

		var title_lbl := Label.new()
		title_lbl.text = title
		title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_lbl.add_theme_font_size_override("font_size", 14)
		title_lbl.add_theme_color_override("font_color", COLOR_GOLD)
		title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		title_row.add_child(title_lbl)

		var blurb_lbl := Label.new()
		blurb_lbl.text = blurb
		blurb_lbl.add_theme_font_size_override("font_size", 11)
		blurb_lbl.add_theme_color_override("font_color", COLOR_TEXT)
		blurb_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		blurb_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
		vbox.add_child(blurb_lbl)
	else:
		var trigger_hint: String = str(s.get("cozy_trigger", ""))
		var hint_area: String = str(s.get("hint", STAGE_HINTS.get(stage, "new workshop contraptions")))
		var title_lbl := Label.new()
		title_lbl.text = "Secret Trick #%d" % index_num
		title_lbl.add_theme_font_size_override("font_size", 13)
		title_lbl.add_theme_color_override("font_color", COLOR_MUTED)
		vbox.add_child(title_lbl)

		var mystery_lbl := Label.new()
		if not trigger_hint.is_empty():
			mystery_lbl.text = "%s to uncover!" % trigger_hint
		else:
			mystery_lbl.text = "Keep building with %s to uncover!" % hint_area
		mystery_lbl.add_theme_font_size_override("font_size", 11)
		mystery_lbl.add_theme_color_override("font_color", Color(0.50, 0.58, 0.70, 0.90))
		mystery_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		mystery_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
		vbox.add_child(mystery_lbl)

		var prog_row := HBoxContainer.new()
		prog_row.add_theme_constant_override("separation", 8)
		vbox.add_child(prog_row)

		var pb := ProgressBar.new()
		pb.custom_minimum_size = Vector2(0, 6)
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pb.show_percentage = false
		pb.max_value = float(target)
		pb.value = float(mini(current, target))
		var pbg := StyleBoxFlat.new()
		pbg.bg_color = COLOR_RECESSED
		pbg.set_corner_radius_all(3)
		pb.add_theme_stylebox_override("background", pbg)
		var fill := StyleBoxFlat.new()
		fill.bg_color = COLOR_CYAN
		fill.set_corner_radius_all(3)
		pb.add_theme_stylebox_override("fill", fill)
		prog_row.add_child(pb)

		var count_lbl := Label.new()
		count_lbl.text = "%d / %d" % [mini(current, target), target]
		count_lbl.add_theme_font_size_override("font_size", 10)
		count_lbl.add_theme_color_override("font_color", COLOR_MUTED)
		prog_row.add_child(count_lbl)

	return card


func _sync_nerdy_toggle() -> void:
	if not is_instance_valid(_nerdy_check):
		return
	var sm := _get_save_manager()
	var enabled := bool(sm.get("nerdy_mode")) if (sm != null and sm.get("nerdy_mode") != null) else false
	_nerdy_check.set_pressed_no_signal(enabled)


func _on_nerdy_check_toggled(pressed: bool) -> void:
	var sm := _get_save_manager()
	if sm != null:
		if sm.has_method("set_nerdy_mode"):
			sm.set_nerdy_mode(pressed)
		elif sm.get("nerdy_mode") != null:
			sm.set("nerdy_mode", pressed)


func _on_nerdy_mode_changed(_enabled: bool) -> void:
	_sync_nerdy_toggle()
	if visible:
		rebuild()


func _on_sticker_unlocked(_id: StringName, _title: String, _math_name: String, _blurb: String) -> void:
	if visible:
		rebuild()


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
	btn.add_theme_color_override("font_color", COLOR_TEXT)


func _get_events() -> Node:
	if not is_inside_tree():
		return null
	var tree := get_tree()
	if tree != null and tree.root != null:
		return tree.root.get_node_or_null("GameEvents")
	return null


func _get_save_manager() -> Node:
	if not is_inside_tree():
		return null
	var tree := get_tree()
	if tree != null and tree.root != null:
		return tree.root.get_node_or_null("SaveManager")
	return null
