class_name BuildingInspector
extends PanelContainer

signal rotate_requested(building: BuildingBase)
signal demolish_requested(building: BuildingBase)
signal blueprint_copy_requested(building: BuildingBase)
signal closed()

# Canonical Mathematical Atelier Palette
const COLOR_BG := Color(0.055, 0.086, 0.149, 0.95) # #0E1626
const COLOR_CARD := Color(0.078, 0.122, 0.200, 0.96) # #141F33
const COLOR_CARD_HOVER := Color(0.110, 0.169, 0.275, 0.98) # #1C2B46
const COLOR_RECESSED := Color(0.043, 0.067, 0.118, 0.98) # #0B111E
const COLOR_BORDER := Color(0.165, 0.231, 0.345, 0.92) # #2A3B58
const COLOR_HIGHLIGHT := Color(0.243, 0.337, 0.494, 0.90) # #3E567E

const COLOR_GOLD := Color(0.957, 0.725, 0.259, 1.0) # #F4B942
const COLOR_CYAN := Color(0.298, 0.788, 0.941, 1.0) # #4CC9F0
const COLOR_MINT := Color(0.180, 0.769, 0.714, 1.0) # #2EC4B6
const COLOR_AMETHYST := Color(0.702, 0.533, 1.000, 1.0) # #B388FF
const COLOR_IVORY := Color(0.914, 0.847, 0.651, 1.0) # #E9D8A6
const COLOR_EMERALD := Color(0.204, 0.827, 0.600, 1.0) # #34D399
const COLOR_AMBER := Color(0.984, 0.749, 0.141, 1.0) # #FBBF24
const COLOR_ORANGE := Color(0.984, 0.573, 0.235, 1.0) # #FB923C
const COLOR_RED := Color(0.973, 0.443, 0.443, 1.0) # #F87171
const COLOR_TEXT := Color(0.929, 0.949, 0.980, 1.0) # #EDF2FA
const COLOR_MUTED := Color(0.545, 0.608, 0.706, 1.0) # #8B9BB4

const CATEGORY_DISPLAY: Dictionary = {
	"Sources": "AXIOMS",
	"Operators": "ALGEBRA",
	"Routing": "STREAMS",
	"Formulas": "SYNTHESIZERS",
	"Utility": "FOUNDATIONS",
	"Wires": "CONDUITS",
	"Defense": "SENTINELS",
}

const CATEGORY_COLORS: Dictionary = {
	"Sources": COLOR_GOLD,
	"Operators": COLOR_CYAN,
	"Routing": COLOR_MINT,
	"Formulas": COLOR_AMETHYST,
	"Utility": COLOR_IVORY,
	"Wires": Color(0.220, 0.741, 0.973, 1.0),
	"Defense": Color(0.949, 0.373, 0.361, 1.0),
}

const OP_DISPLAY_LABELS: Dictionary = {
	"+": "+",
	"-": "−",
	"*": "×",
	"/": "÷",
	"%": "%",
	"^": "^",
	"sqrt": "√",
	"pi": "π",
	"e": "e",
	"abs": "|x|",
	"floor": "⌊x⌋",
	"ceil": "⌈x⌉",
}

const ALL_DIGITS: Array[int] = [-1, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9]

var economy_manager: EconomyManager = null
var research_manager: ResearchManager = null
var selected_building: BuildingBase = null

var _ui_built: bool = false
var _connected_events: bool = false
var _poll_timer: float = 0.0

# Header widgets
var _header_strip: ColorRect
var _category_label: Label
var _title_label: Label
var _status_pill: PanelContainer
var _status_label: Label
var _status_msg_label: Label
var _in_stat_label: Label
var _out_stat_label: Label
var _flux_stat_label: Label
var _rotate_btn: Button
var _copy_btn: Button
var _demolish_btn: Button
var _body_box: VBoxContainer

# Dynamic live-updated refs (rebound when contextual panel builds)
var _ports_summary_label: Label = null
var _formula_edit: LineEdit = null
var _formula_status_label: Label = null
var _formula_caret_label: Label = null
var _formula_complexity_bar: ProgressBar = null
var _formula_preview_label: Label = null
var _formula_resume_btn: Button = null
var _core_summary_label: Label = null
var _core_inventory_box: VBoxContainer = null
var _turret_stats_label: Label = null
var _operator_last_label: Label = null
var _source_last_label: Label = null


func _ready() -> void:
	_build_shell()
	visible = false


func setup(p_economy: EconomyManager, p_research: ResearchManager) -> void:
	economy_manager = p_economy
	research_manager = p_research
	if not _ui_built:
		_build_shell()
	if not _connected_events:
		var events := _get_events()
		if events != null:
			_connected_events = true
			events.building_selected.connect(_on_building_selected)
			events.building_removed.connect(_on_building_removed)
			events.tech_unlocked.connect(_on_tech_unlocked)


func _process(delta: float) -> void:
	if not visible:
		return
	if selected_building == null or not is_instance_valid(selected_building):
		inspect_building(null)
		return
	_poll_timer += delta
	if _poll_timer >= 0.2:
		_poll_timer = 0.0
		_update_live_telemetry()


func inspect_building(b: BuildingBase) -> void:
	if selected_building != null and is_instance_valid(selected_building):
		selected_building.set_selected(false)
	selected_building = b
	if selected_building == null or not is_instance_valid(selected_building):
		visible = false
		return
	selected_building.set_selected(true)
	visible = true
	_rebuild_for_building()
	_update_live_telemetry()


func _build_shell() -> void:
	if _ui_built:
		return
	_ui_built = true

	name = "BuildingInspector"
	anchor_left = 1.0
	anchor_right = 1.0
	anchor_top = 0.0
	anchor_bottom = 1.0
	offset_left = -364.0
	offset_right = -12.0
	offset_top = 64.0
	offset_bottom = -120.0
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", _make_style(COLOR_BG, COLOR_BORDER, 10, 1, 10))

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 6)
	add_child(root_vbox)

	# Category-colored header strip
	_header_strip = ColorRect.new()
	_header_strip.custom_minimum_size = Vector2(0, 3)
	_header_strip.color = COLOR_CYAN
	_header_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vbox.add_child(_header_strip)

	# Title row
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 8)
	root_vbox.add_child(title_row)

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 1)
	title_row.add_child(title_col)

	_category_label = Label.new()
	_category_label.text = "ATELIER INSPECTOR"
	_category_label.add_theme_font_size_override("font_size", 10)
	_category_label.add_theme_color_override("font_color", COLOR_CYAN)
	title_col.add_child(_category_label)

	_title_label = Label.new()
	_title_label.text = "Machine"
	_title_label.add_theme_font_size_override("font_size", 17)
	_title_label.add_theme_color_override("font_color", COLOR_TEXT)
	title_col.add_child(_title_label)

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(28, 28)
	close_btn.focus_mode = Control.FOCUS_NONE
	_style_btn(close_btn, false, COLOR_HIGHLIGHT)
	close_btn.pressed.connect(func():
		inspect_building(null)
		closed.emit()
	)
	title_row.add_child(close_btn)

	# Status pill row
	var status_row := HBoxContainer.new()
	status_row.add_theme_constant_override("separation", 8)
	root_vbox.add_child(status_row)

	_status_pill = PanelContainer.new()
	_status_pill.add_theme_stylebox_override("panel", _make_style(Color(0.06, 0.22, 0.16), COLOR_EMERALD, 8, 1, 4))
	status_row.add_child(_status_pill)

	_status_label = Label.new()
	_status_label.text = "FLOWING"
	_status_label.add_theme_font_size_override("font_size", 10)
	_status_label.add_theme_color_override("font_color", COLOR_EMERALD)
	_status_pill.add_child(_status_label)

	_status_msg_label = Label.new()
	_status_msg_label.text = ""
	_status_msg_label.add_theme_font_size_override("font_size", 11)
	_status_msg_label.add_theme_color_override("font_color", COLOR_MUTED)
	_status_msg_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_msg_label.clip_text = true
	status_row.add_child(_status_msg_label)

	# Recessed Live Telemetry Bar (In/s | Out/s | Φ Flux)
	var stat_panel := PanelContainer.new()
	stat_panel.add_theme_stylebox_override("panel", _make_style(COLOR_RECESSED, COLOR_BORDER, 8, 1, 7))
	root_vbox.add_child(stat_panel)

	var stat_row := HBoxContainer.new()
	stat_row.add_theme_constant_override("separation", 6)
	stat_panel.add_child(stat_row)

	_in_stat_label = Label.new()
	_in_stat_label.text = "In 0.0/s"
	_in_stat_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_in_stat_label.add_theme_font_size_override("font_size", 11)
	_in_stat_label.add_theme_color_override("font_color", COLOR_MINT)
	stat_row.add_child(_in_stat_label)

	_out_stat_label = Label.new()
	_out_stat_label.text = "Out 0.0/s"
	_out_stat_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_out_stat_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_out_stat_label.add_theme_font_size_override("font_size", 11)
	_out_stat_label.add_theme_color_override("font_color", COLOR_GOLD)
	stat_row.add_child(_out_stat_label)

	_flux_stat_label = Label.new()
	_flux_stat_label.text = "Φ 1.0"
	_flux_stat_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_flux_stat_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_flux_stat_label.add_theme_font_size_override("font_size", 11)
	_flux_stat_label.add_theme_color_override("font_color", COLOR_IVORY)
	stat_row.add_child(_flux_stat_label)

	# Action buttons
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	root_vbox.add_child(actions)

	_rotate_btn = Button.new()
	_rotate_btn.text = "Rotate [R]"
	_rotate_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rotate_btn.add_theme_font_size_override("font_size", 11)
	_rotate_btn.focus_mode = Control.FOCUS_NONE
	_style_btn(_rotate_btn, false, COLOR_CYAN)
	_rotate_btn.pressed.connect(func():
		if selected_building != null and is_instance_valid(selected_building):
			rotate_requested.emit(selected_building)
	)
	actions.add_child(_rotate_btn)

	_copy_btn = Button.new()
	_copy_btn.text = "Blueprint"
	_copy_btn.custom_minimum_size = Vector2(74, 0)
	_copy_btn.add_theme_font_size_override("font_size", 11)
	_copy_btn.focus_mode = Control.FOCUS_NONE
	_style_btn(_copy_btn, false, COLOR_GOLD)
	_copy_btn.pressed.connect(func():
		if selected_building != null and is_instance_valid(selected_building):
			blueprint_copy_requested.emit(selected_building)
	)
	actions.add_child(_copy_btn)

	_demolish_btn = Button.new()
	_demolish_btn.text = "Dismantle"
	_demolish_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_demolish_btn.add_theme_font_size_override("font_size", 11)
	_demolish_btn.focus_mode = Control.FOCUS_NONE
	_style_btn(_demolish_btn, false, COLOR_RED)
	_demolish_btn.pressed.connect(func():
		if selected_building != null and is_instance_valid(selected_building):
			demolish_requested.emit(selected_building)
	)
	actions.add_child(_demolish_btn)

	root_vbox.add_child(HSeparator.new())

	# Scrollable body
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vbox.add_child(scroll)

	_body_box = VBoxContainer.new()
	_body_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_box.add_theme_constant_override("separation", 6)
	scroll.add_child(_body_box)


func _clear_body() -> void:
	_ports_summary_label = null
	_formula_edit = null
	_formula_status_label = null
	_formula_caret_label = null
	_formula_complexity_bar = null
	_formula_preview_label = null
	_formula_resume_btn = null
	_core_summary_label = null
	_core_inventory_box = null
	_turret_stats_label = null
	_operator_last_label = null
	_source_last_label = null

	for child in _body_box.get_children():
		child.queue_free()


func _rebuild_for_building() -> void:
	_clear_body()
	if selected_building == null or not is_instance_valid(selected_building):
		return

	var def: BuildingDefinition = selected_building.definition
	var cat_key := def.category if def != null else "Utility"
	var cat_col: Color = CATEGORY_COLORS.get(cat_key, COLOR_CYAN)
	var cat_name := str(CATEGORY_DISPLAY.get(cat_key, cat_key.to_upper()))

	if is_instance_valid(_header_strip):
		_header_strip.color = cat_col
	if is_instance_valid(_category_label):
		_category_label.text = cat_name
		_category_label.add_theme_color_override("font_color", cat_col)
	add_theme_stylebox_override("panel", _make_style(COLOR_BG, Color(cat_col.r, cat_col.g, cat_col.b, 0.55), 10, 1, 12))

	_title_label.text = def.display_name if def != null else selected_building.name

	var is_core: bool = def != null and def.id == &"core"
	_rotate_btn.disabled = def == null or not def.rotatable
	_copy_btn.disabled = is_core
	_demolish_btn.disabled = is_core
	if def != null and not is_core:
		var refund := def.build_cost_credits * def.refund_ratio
		_demolish_btn.text = "Dismantle (+◈ %.0f)" % refund
	else:
		_demolish_btn.text = "Nexus Protected"

	if def != null and not def.description.is_empty():
		var desc := Label.new()
		desc.text = def.description
		desc.add_theme_font_size_override("font_size", 11)
		desc.add_theme_color_override("font_color", COLOR_MUTED)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_body_box.add_child(desc)

	if selected_building is SourceMachine:
		_build_source_editor(selected_building as SourceMachine)
	elif selected_building is OperatorMachine:
		_build_operator_editor(selected_building as OperatorMachine)
	elif selected_building is RoutingMachine:
		_build_routing_editor(selected_building as RoutingMachine)
	elif selected_building is FormulaMachine:
		_build_formula_editor(selected_building as FormulaMachine)
	elif selected_building is CoreBuilding:
		_build_core_inspector(selected_building as CoreBuilding)
	elif selected_building is ComputeGenerator:
		var cg := selected_building as ComputeGenerator
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _make_style(COLOR_CARD, COLOR_IVORY, 8, 1, 10))
		var lbl := Label.new()
		lbl.text = "Expands workshop Logic Flux capacity by +%.0f Φ." % cg.compute_capacity
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", COLOR_IVORY)
		card.add_child(lbl)
		_body_box.add_child(card)
	elif selected_building is TurretMachine:
		_turret_stats_label = Label.new()
		_turret_stats_label.add_theme_font_size_override("font_size", 12)
		_turret_stats_label.add_theme_color_override("font_color", COLOR_TEXT)
		_turret_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_body_box.add_child(_turret_stats_label)

	# Port buffers section (except Core which has 8 ports & own summary)
	if not is_core and def != null and not def.ports.is_empty():
		_body_box.add_child(HSeparator.new())
		_body_box.add_child(_add_section_label("CONDUIT PORT BUFFERS", cat_col))

		var p_card := PanelContainer.new()
		p_card.add_theme_stylebox_override("panel", _make_style(COLOR_RECESSED, COLOR_BORDER, 7, 1, 7))
		_body_box.add_child(p_card)

		_ports_summary_label = Label.new()
		_ports_summary_label.add_theme_font_size_override("font_size", 11)
		_ports_summary_label.add_theme_color_override("font_color", COLOR_TEXT)
		_ports_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		p_card.add_child(_ports_summary_label)


func _build_source_editor(src: SourceMachine) -> void:
	_body_box.add_child(_add_section_label("AXIOM CONFIGURATION", COLOR_GOLD))

	var seq_unlocked := true
	if research_manager != null and not research_manager.sandbox_unlocked:
		seq_unlocked = research_manager.is_building_unlocked(&"seq_generator") or (src.definition != null and src.definition.id == &"seq_generator")

	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 6)
	_body_box.add_child(mode_row)

	var const_btn := Button.new()
	const_btn.text = "Constant Axiom"
	const_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	const_btn.focus_mode = Control.FOCUS_NONE
	_style_btn(const_btn, src.mode == "constant", COLOR_GOLD)
	const_btn.pressed.connect(func():
		src.set_constant_value(src.constant_value)
		_rebuild_for_building()
	)
	mode_row.add_child(const_btn)

	var seq_btn := Button.new()
	seq_btn.text = "Series Loom" if seq_unlocked else "Series [Locked]"
	seq_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seq_btn.disabled = not seq_unlocked
	seq_btn.focus_mode = Control.FOCUS_NONE
	_style_btn(seq_btn, src.mode == "sequence", COLOR_GOLD)
	seq_btn.pressed.connect(func():
		src.set_sequence_type(src.sequence_type)
		_rebuild_for_building()
	)
	mode_row.add_child(seq_btn)

	if src.mode == "constant":
		var hint := Label.new()
		hint.text = "Select Fundamental Constant:"
		hint.add_theme_font_size_override("font_size", 11)
		hint.add_theme_color_override("font_color", COLOR_MUTED)
		_body_box.add_child(hint)

		var grid := GridContainer.new()
		grid.columns = 4
		grid.add_theme_constant_override("h_separation", 6)
		grid.add_theme_constant_override("v_separation", 6)
		_body_box.add_child(grid)

		for d in ALL_DIGITS:
			var unlocked := true
			if research_manager != null and not research_manager.sandbox_unlocked:
				unlocked = research_manager.is_digit_unlocked(d)
			var btn := Button.new()
			btn.text = "−1" if d == -1 else str(d)
			btn.custom_minimum_size = Vector2(72, 32)
			btn.disabled = not unlocked
			btn.focus_mode = Control.FOCUS_NONE
			_style_btn(btn, src.constant_value == d, COLOR_GOLD)
			if unlocked:
				btn.pressed.connect(func():
					src.set_constant_value(d)
					_rebuild_for_building()
				)
			else:
				btn.tooltip_text = "Prove the required Theorem in the Codex [T]"
			grid.add_child(btn)
	else:
		var hint := Label.new()
		hint.text = "Select Infinite Progression:"
		hint.add_theme_font_size_override("font_size", 11)
		hint.add_theme_color_override("font_color", COLOR_MUTED)
		_body_box.add_child(hint)

		var seq_labels := {
			"naturals": "ℕ · Naturals (1, 2, 3, …)",
			"evens": "2n · Evens (2, 4, 6, …)",
			"primes": "ℙ · Primes (2, 3, 5, 7, …)",
			"fibonacci": "Fₙ · Fibonacci (1, 1, 2, 3, 5, …)",
		}
		for st in SourceMachine.SEQUENCE_TYPES:
			var btn := Button.new()
			btn.text = str(seq_labels.get(st, st.capitalize()))
			btn.focus_mode = Control.FOCUS_NONE
			_style_btn(btn, src.sequence_type == st, COLOR_GOLD)
			btn.pressed.connect(func():
				src.set_sequence_type(st)
				_rebuild_for_building()
			)
			_body_box.add_child(btn)

		var reset_btn := Button.new()
		reset_btn.text = "Reset Series Counter"
		reset_btn.focus_mode = Control.FOCUS_NONE
		_style_btn(reset_btn, false, COLOR_AMBER)
		reset_btn.pressed.connect(func():
			src.reset_sequence()
			_update_live_telemetry()
		)
		_body_box.add_child(reset_btn)

	_source_last_label = Label.new()
	_source_last_label.add_theme_font_size_override("font_size", 12)
	_source_last_label.add_theme_color_override("font_color", COLOR_GOLD)
	_body_box.add_child(_source_last_label)


func _build_operator_editor(op_m: OperatorMachine) -> void:
	_body_box.add_child(_add_section_label("ALGEBRAIC OPERATOR", COLOR_CYAN))

	var op_lbl := Label.new()
	op_lbl.text = "Operation: %s" % op_m.op
	op_lbl.add_theme_font_size_override("font_size", 13)
	op_lbl.add_theme_color_override("font_color", COLOR_TEXT)
	_body_box.add_child(op_lbl)

	if op_m.op == "DIV":
		var mode_lbl := Label.new()
		mode_lbl.text = "Quotient Mode:"
		mode_lbl.add_theme_font_size_override("font_size", 11)
		mode_lbl.add_theme_color_override("font_color", COLOR_MUTED)
		_body_box.add_child(mode_lbl)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		_body_box.add_child(row)

		var rat_btn := Button.new()
		rat_btn.text = "Exact Rational (a/b)"
		rat_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rat_btn.focus_mode = Control.FOCUS_NONE
		_style_btn(rat_btn, op_m.div_mode == "rational", COLOR_MINT)
		rat_btn.pressed.connect(func():
			op_m.set_div_mode("rational")
			_rebuild_for_building()
		)
		row.add_child(rat_btn)

		var dm_btn := Button.new()
		dm_btn.text = "Euclidean (Q & R)"
		dm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dm_btn.focus_mode = Control.FOCUS_NONE
		_style_btn(dm_btn, op_m.div_mode == "divmod", COLOR_CYAN)
		dm_btn.pressed.connect(func():
			op_m.set_div_mode("divmod")
			_rebuild_for_building()
		)
		row.add_child(dm_btn)

	_operator_last_label = Label.new()
	_operator_last_label.add_theme_font_size_override("font_size", 12)
	_operator_last_label.add_theme_color_override("font_color", COLOR_CYAN)
	_body_box.add_child(_operator_last_label)


func _build_routing_editor(rm: RoutingMachine) -> void:
	_body_box.add_child(_add_section_label("STREAM ROUTING · %s" % rm.route_mode, COLOR_MINT))

	if rm.route_mode == "SPLITTER":
		var preset_lbl := Label.new()
		preset_lbl.text = "Bifurcation Ratio (Out 1 : Out 2):"
		preset_lbl.add_theme_font_size_override("font_size", 11)
		preset_lbl.add_theme_color_override("font_color", COLOR_MUTED)
		_body_box.add_child(preset_lbl)

		var presets := [[1, 1, "1:1 Even"], [2, 1, "2:1"], [3, 1, "3:1"], [1, 2, "1:2"]]
		var p_row := HBoxContainer.new()
		p_row.add_theme_constant_override("separation", 4)
		_body_box.add_child(p_row)
		for p in presets:
			var a: int = int(p[0])
			var b: int = int(p[1])
			var btn := Button.new()
			btn.text = str(p[2])
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.add_theme_font_size_override("font_size", 11)
			btn.focus_mode = Control.FOCUS_NONE
			_style_btn(btn, rm.ratio_a == a and rm.ratio_b == b, COLOR_MINT)
			btn.pressed.connect(func():
				rm.set_split_ratio(a, b)
				_rebuild_for_building()
			)
			p_row.add_child(btn)

		var spin_row := HBoxContainer.new()
		spin_row.add_theme_constant_override("separation", 8)
		_body_box.add_child(spin_row)

		var spin_a := SpinBox.new()
		spin_a.min_value = 1
		spin_a.max_value = 16
		spin_a.value = rm.ratio_a
		spin_a.prefix = "Out 1: "
		spin_a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		spin_row.add_child(spin_a)

		var spin_b := SpinBox.new()
		spin_b.min_value = 1
		spin_b.max_value = 16
		spin_b.value = rm.ratio_b
		spin_b.prefix = "Out 2: "
		spin_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		spin_row.add_child(spin_b)

		spin_a.value_changed.connect(func(v: float): rm.set_split_ratio(int(v), int(spin_b.value)))
		spin_b.value_changed.connect(func(v: float): rm.set_split_ratio(int(spin_a.value), int(v)))

	elif rm.route_mode == "FILTER":
		var pred_lbl := Label.new()
		pred_lbl.text = "Predicate Sieve (⊤ True -> Port T, ⊥ False -> Port F):"
		pred_lbl.add_theme_font_size_override("font_size", 11)
		pred_lbl.add_theme_color_override("font_color", COLOR_MUTED)
		_body_box.add_child(pred_lbl)

		var pred_opt := OptionButton.new()
		var sel_idx := 0
		for i in range(RoutingMachine.VALID_PREDICATES.size()):
			var p: String = RoutingMachine.VALID_PREDICATES[i]
			pred_opt.add_item(p, i)
			if p == rm.predicate:
				sel_idx = i
		pred_opt.select(sel_idx)
		_body_box.add_child(pred_opt)

		var val_row := HBoxContainer.new()
		val_row.add_theme_constant_override("separation", 6)
		_body_box.add_child(val_row)

		var cmp_lbl := Label.new()
		cmp_lbl.text = "Threshold:"
		cmp_lbl.add_theme_font_size_override("font_size", 12)
		val_row.add_child(cmp_lbl)

		var cmp_edit := LineEdit.new()
		cmp_edit.text = rm.compare_value_str
		cmp_edit.placeholder_text = "e.g. 10 or 3/4"
		cmp_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cmp_edit.editable = not rm.predicate.begins_with("is_")
		_style_line_edit(cmp_edit, COLOR_MINT)
		val_row.add_child(cmp_edit)

		pred_opt.item_selected.connect(func(idx: int):
			var chosen: String = RoutingMachine.VALID_PREDICATES[idx]
			cmp_edit.editable = not chosen.begins_with("is_")
			rm.set_filter(chosen, cmp_edit.text)
		)
		cmp_edit.text_changed.connect(func(new_txt: String):
			var chosen: String = RoutingMachine.VALID_PREDICATES[pred_opt.selected]
			rm.set_filter(chosen, new_txt)
		)
	else:
		var info_lbl := Label.new()
		match rm.route_mode:
			"MERGER":
				info_lbl.text = "Interleaves Input 1 and Input 2 fairly onto a single stream."
			"BUFFER":
				info_lbl.text = "32-item FIFO Accumulator Vault for smoothing bursts."
			"DUPLICATOR":
				info_lbl.text = "Clones each incoming value identically to both outputs."
		info_lbl.add_theme_font_size_override("font_size", 12)
		info_lbl.add_theme_color_override("font_color", COLOR_MUTED)
		info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_body_box.add_child(info_lbl)


func _build_formula_editor(fm: FormulaMachine) -> void:
	var roman: String = str(["", "I", "II", "III"][clampi(fm.tier, 1, 3)])
	_body_box.add_child(_add_section_label("FORMULA SYNTHESIZER · TIER %s" % roman, COLOR_AMETHYST))

	# Preset recipe selector
	var reg := _get_registry()
	var recipes: Array = reg.get_all_recipes() if reg != null else []
	if not recipes.is_empty():
		var preset_row := HBoxContainer.new()
		preset_row.add_theme_constant_override("separation", 6)
		_body_box.add_child(preset_row)

		var p_lbl := Label.new()
		p_lbl.text = "Recipe:"
		p_lbl.add_theme_font_size_override("font_size", 11)
		p_lbl.add_theme_color_override("font_color", COLOR_MUTED)
		preset_row.add_child(p_lbl)

		var preset_opt := OptionButton.new()
		preset_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		preset_opt.fit_to_longest_item = false
		preset_opt.clip_text = true
		preset_opt.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		preset_opt.add_item("— Select Preset Formula —", 0)
		for i in range(recipes.size()):
			var r = recipes[i]
			var r_title := str(r.get("title"))
			var r_expr := str(r.get("expression"))
			var r_tier := int(r.get("required_tier"))
			preset_opt.add_item("%s: %s (T%d)" % [r_title, r_expr, r_tier], i + 1)
		preset_opt.item_selected.connect(func(idx: int):
			if idx <= 0:
				return
			var rec = recipes[idx - 1]
			var expr := str(rec.get("expression"))
			if is_instance_valid(_formula_edit):
				_formula_edit.text = expr
			fm.compile_expression(expr)
			_update_formula_feedback(fm)
		)
		preset_row.add_child(preset_opt)

	# Expression Input Box
	_formula_edit = LineEdit.new()
	_formula_edit.text = fm.expression
	_formula_edit.placeholder_text = "e.g. sqrt(a^2 + b^2)"
	_formula_edit.add_theme_font_size_override("font_size", 15)
	_style_line_edit(_formula_edit, COLOR_AMETHYST)
	_formula_edit.text_changed.connect(func(new_text: String):
		fm.compile_expression(new_text)
		_update_formula_feedback(fm)
	)
	_body_box.add_child(_formula_edit)

	_formula_caret_label = Label.new()
	_formula_caret_label.add_theme_font_size_override("font_size", 11)
	_formula_caret_label.add_theme_color_override("font_color", COLOR_RED)
	_formula_caret_label.visible = false
	_body_box.add_child(_formula_caret_label)

	# Complexity & Cycle meter card
	var meter_card := PanelContainer.new()
	meter_card.add_theme_stylebox_override("panel", _make_style(COLOR_RECESSED, COLOR_BORDER, 7, 1, 7))
	_body_box.add_child(meter_card)

	var meter_vbox := VBoxContainer.new()
	meter_vbox.add_theme_constant_override("separation", 4)
	meter_card.add_child(meter_vbox)

	_formula_status_label = Label.new()
	_formula_status_label.add_theme_font_size_override("font_size", 11)
	_formula_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	meter_vbox.add_child(_formula_status_label)

	_formula_complexity_bar = ProgressBar.new()
	_formula_complexity_bar.custom_minimum_size = Vector2(0, 6)
	_formula_complexity_bar.show_percentage = false
	var cbg := StyleBoxFlat.new()
	cbg.bg_color = Color(0.08, 0.12, 0.20, 1.0)
	cbg.set_corner_radius_all(3)
	_formula_complexity_bar.add_theme_stylebox_override("background", cbg)
	meter_vbox.add_child(_formula_complexity_bar)

	# Clickable Variable Pills (a, b, c, d)
	var var_row := HBoxContainer.new()
	var_row.add_theme_constant_override("separation", 5)
	_body_box.add_child(var_row)
	var var_lbl := Label.new()
	var_lbl.text = "Inputs:"
	var_lbl.add_theme_font_size_override("font_size", 11)
	var_lbl.add_theme_color_override("font_color", COLOR_MUTED)
	var_row.add_child(var_lbl)

	var var_names := ["a", "b", "c", "d"]
	for i in range(fm.max_vars):
		var vname: String = var_names[i]
		var chip := Button.new()
		chip.text = vname
		chip.custom_minimum_size = Vector2(36, 26)
		chip.add_theme_font_size_override("font_size", 12)
		chip.focus_mode = Control.FOCUS_NONE
		_style_btn(chip, true, COLOR_MINT)
		chip.pressed.connect(_insert_formula_snippet.bind(fm, vname))
		var_row.add_child(chip)

	# Unlocked operator / function chips
	var ops_grid := GridContainer.new()
	ops_grid.columns = 5
	ops_grid.add_theme_constant_override("h_separation", 4)
	ops_grid.add_theme_constant_override("v_separation", 4)
	_body_box.add_child(ops_grid)

	var unlocked_ops: Array[StringName] = []
	if research_manager != null:
		unlocked_ops = research_manager.get_unlocked_formula_ops()
	if unlocked_ops.is_empty():
		unlocked_ops = [&"+", &"-", &"*", &"/", &"%"]

	var func_names := ["sqrt", "abs", "floor", "ceil", "round", "min", "max", "gcd", "lcm", "pow", "log", "ln", "exp", "sin", "cos", "if"]
	for op_sn in unlocked_ops:
		var op_s := String(op_sn)
		var snippet := (op_s + "(") if (op_s in func_names) else op_s
		var chip := Button.new()
		chip.text = str(OP_DISPLAY_LABELS.get(op_s, op_s))
		chip.tooltip_text = "Insert '%s'" % snippet
		chip.custom_minimum_size = Vector2(56, 26)
		chip.add_theme_font_size_override("font_size", 11)
		chip.focus_mode = Control.FOCUS_NONE
		var chip_accent := COLOR_GOLD if (op_s == "pi" or op_s == "e") else COLOR_AMETHYST
		_style_btn(chip, false, chip_accent)
		chip.pressed.connect(_insert_formula_snippet.bind(fm, snippet))
		ops_grid.add_child(chip)

	# Live Evaluation Preview Card
	var prev_panel := PanelContainer.new()
	var prev_sb := _make_style(COLOR_CARD, COLOR_AMETHYST, 8, 1, 9)
	prev_sb.border_width_left = 3
	prev_panel.add_theme_stylebox_override("panel", prev_sb)
	_body_box.add_child(prev_panel)

	_formula_preview_label = Label.new()
	_formula_preview_label.add_theme_font_size_override("font_size", 13)
	_formula_preview_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prev_panel.add_child(_formula_preview_label)

	# Error policy toggle
	var err_lbl := Label.new()
	err_lbl.text = "Domain Error Policy:"
	err_lbl.add_theme_font_size_override("font_size", 11)
	err_lbl.add_theme_color_override("font_color", COLOR_MUTED)
	_body_box.add_child(err_lbl)

	var pol_row := HBoxContainer.new()
	pol_row.add_theme_constant_override("separation", 6)
	_body_box.add_child(pol_row)

	var emit_btn := Button.new()
	emit_btn.text = "Emit ∅ ERR"
	emit_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	emit_btn.focus_mode = Control.FOCUS_NONE
	_style_btn(emit_btn, fm.error_policy == FormulaMachine.POLICY_EMIT_ERROR, COLOR_AMBER)
	emit_btn.pressed.connect(func():
		fm.set_error_policy(FormulaMachine.POLICY_EMIT_ERROR)
		_rebuild_for_building()
	)
	pol_row.add_child(emit_btn)

	var halt_btn := Button.new()
	halt_btn.text = "Halt Engine"
	halt_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	halt_btn.focus_mode = Control.FOCUS_NONE
	_style_btn(halt_btn, fm.error_policy == FormulaMachine.POLICY_HALT, COLOR_RED)
	halt_btn.pressed.connect(func():
		fm.set_error_policy(FormulaMachine.POLICY_HALT)
		_rebuild_for_building()
	)
	pol_row.add_child(halt_btn)

	_formula_resume_btn = Button.new()
	_formula_resume_btn.text = "Clear Error Halt & Resume"
	_formula_resume_btn.focus_mode = Control.FOCUS_NONE
	_style_btn(_formula_resume_btn, true, COLOR_EMERALD)
	_formula_resume_btn.visible = fm._halted_on_error
	_formula_resume_btn.pressed.connect(func():
		fm.clear_halt()
		_update_live_telemetry()
	)
	_body_box.add_child(_formula_resume_btn)

	_update_formula_feedback(fm)


func _insert_formula_snippet(fm: FormulaMachine, snippet: String) -> void:
	if not is_instance_valid(_formula_edit):
		return
	var col := _formula_edit.caret_column
	var txt := _formula_edit.text
	var next_txt := txt.substr(0, col) + snippet + txt.substr(col)
	_formula_edit.text = next_txt
	_formula_edit.caret_column = col + snippet.length()
	fm.compile_expression(next_txt)
	_update_formula_feedback(fm)


func _update_formula_feedback(fm: FormulaMachine) -> void:
	if not is_instance_valid(_formula_status_label):
		return
	var prog: FormulaProgram = fm.program
	var eff_cap := fm.max_complexity
	if research_manager != null and not research_manager.sandbox_unlocked:
		var rm_cap := research_manager.get_formula_complexity_cap()
		if rm_cap > 0:
			eff_cap = mini(eff_cap, rm_cap)

	if prog == null or not prog.is_valid:
		var msg := prog.error_message if prog != null else "Invalid expression"
		var col := prog.error_column if prog != null else -1
		_formula_status_label.text = "Syntax Error (col %d): %s" % [col + 1, msg] if col >= 0 else "Syntax Error: %s" % msg
		_formula_status_label.add_theme_color_override("font_color", COLOR_RED)
		if is_instance_valid(_formula_caret_label):
			if col >= 0:
				_formula_caret_label.text = " ".repeat(mini(col, 32)) + "^ column %d" % (col + 1)
				_formula_caret_label.visible = true
			else:
				_formula_caret_label.visible = false
		if is_instance_valid(_formula_complexity_bar):
			_formula_complexity_bar.max_value = float(maxi(1, eff_cap))
			_formula_complexity_bar.value = 0.0
	else:
		var port_names: Array[String] = []
		var labels := ["a", "b", "c", "d"]
		for i in range(4):
			if (prog.used_vars_mask & (1 << i)) != 0:
				port_names.append(labels[i])
		var ports_str := ",".join(port_names) if not port_names.is_empty() else "const"
		_formula_status_label.text = "Complexity %d / %d  ·  Cycle %dt  ·  Ports: %s" % [
			prog.complexity, eff_cap, fm.get_effective_cycle_ticks(), ports_str
		]
		_formula_status_label.add_theme_color_override("font_color", COLOR_EMERALD)
		if is_instance_valid(_formula_caret_label):
			_formula_caret_label.visible = false
		if is_instance_valid(_formula_complexity_bar):
			_formula_complexity_bar.max_value = float(maxi(1, eff_cap))
			_formula_complexity_bar.value = float(mini(prog.complexity, eff_cap))
			var ratio := float(prog.complexity) / float(maxi(1, eff_cap))
			var fill := StyleBoxFlat.new()
			fill.set_corner_radius_all(3)
			fill.bg_color = COLOR_AMBER if ratio > 0.85 else COLOR_AMETHYST
			_formula_complexity_bar.add_theme_stylebox_override("fill", fill)

	if is_instance_valid(_formula_preview_label):
		var prev: Dictionary = fm.get_live_preview()
		if bool(prev.get("valid", false)):
			var tag := "LIVE BUFFER" if bool(prev.get("using_buffered", false)) else "SAMPLE"
			var inp := str(prev.get("inputs_text", ""))
			var res := str(prev.get("result_text", ""))
			var lhs := inp if not inp.is_empty() else "const"
			_formula_preview_label.text = "[%s]  %s  ⇒  %s" % [tag, lhs, res]
			_formula_preview_label.add_theme_color_override("font_color", COLOR_RED if bool(prev.get("is_error", false)) else COLOR_GOLD)
		else:
			_formula_preview_label.text = "Live evaluation unavailable"
			_formula_preview_label.add_theme_color_override("font_color", COLOR_MUTED)

	if is_instance_valid(_formula_resume_btn):
		_formula_resume_btn.visible = fm._halted_on_error


func _build_core_inspector(_core: CoreBuilding) -> void:
	_body_box.add_child(_add_section_label("ORIGIN NEXUS ARCHIVE", COLOR_GOLD))

	_core_summary_label = Label.new()
	_core_summary_label.add_theme_font_size_override("font_size", 12)
	_core_summary_label.add_theme_color_override("font_color", COLOR_GOLD)
	_body_box.add_child(_core_summary_label)

	var inv_hdr := Label.new()
	inv_hdr.text = "TOP PROVED QUANTITIES (MAX 12)"
	inv_hdr.add_theme_font_size_override("font_size", 10)
	inv_hdr.add_theme_color_override("font_color", COLOR_CYAN)
	_body_box.add_child(inv_hdr)

	var inv_card := PanelContainer.new()
	inv_card.add_theme_stylebox_override("panel", _make_style(COLOR_RECESSED, COLOR_BORDER, 7, 1, 7))
	_body_box.add_child(inv_card)

	_core_inventory_box = VBoxContainer.new()
	_core_inventory_box.add_theme_constant_override("separation", 3)
	inv_card.add_child(_core_inventory_box)

	_body_box.add_child(HSeparator.new())
	var tips := Label.new()
	tips.text = "Proof Valuation Ledger:\n• Primes (ℙ) yield 1.5× · Rationals (ℚ) 1.35× · Squares 1.25×\n• Higher formula complexity multiplies Proof yield\n• Flooding 1 value triggers 60s market saturation\n• Delivering ∅ ERR incurs −◈ 2 disposal fee"
	tips.add_theme_font_size_override("font_size", 11)
	tips.add_theme_color_override("font_color", COLOR_MUTED)
	tips.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_box.add_child(tips)


func _update_live_telemetry() -> void:
	if selected_building == null or not is_instance_valid(selected_building):
		return

	var info: Dictionary = selected_building.get_inspector_info()
	var st: int = int(info.get("status", BuildingBase.Status.IDLE))
	var st_col := COLOR_MUTED
	var st_text := "IDLE"
	match st:
		BuildingBase.Status.RUNNING:
			st_col = COLOR_EMERALD
			st_text = "FLOWING"
		BuildingBase.Status.STARVED:
			st_col = COLOR_AMBER
			st_text = "AWAITING INPUT"
		BuildingBase.Status.BLOCKED:
			st_col = COLOR_ORANGE
			st_text = "CONDUIT FULL"
		BuildingBase.Status.ERROR:
			st_col = COLOR_RED
			st_text = "DOMAIN ERROR"

	_status_label.text = st_text
	_status_label.add_theme_color_override("font_color", st_col)
	_status_pill.add_theme_stylebox_override("panel", _make_style(st_col.darkened(0.76), st_col, 8, 1, 4))
	_status_msg_label.text = str(info.get("status_message", ""))

	var cu_draw := float(info.get("compute_draw", 0.0))
	var cu_bonus := float(info.get("compute_bonus", 0.0))
	var flux_str := "+%.0f Φ" % cu_bonus if cu_bonus > 0.0 else "Φ %.1f" % cu_draw
	_in_stat_label.text = "In %.1f/s" % float(info.get("items_in_s", 0.0))
	_out_stat_label.text = "Out %.1f/s" % float(info.get("items_out_s", 0.0))
	_flux_stat_label.text = flux_str

	if is_instance_valid(_ports_summary_label):
		var lines: Array[String] = []
		var ports: Array = info.get("ports", [])
		for p in ports:
			if not (p is Dictionary):
				continue
			var role := str(p.get("role", ""))
			var lbl := str(p.get("label", ""))
			if lbl.is_empty():
				lbl = str(p.get("port_id", ""))
			var front := str(p.get("front", ""))
			var front_s := "  [%s]" % front if not front.is_empty() else ""
			var role_tag := "IN " if role.begins_with("IN") else "OUT"
			lines.append("%s %s: %d/%d%s" % [role_tag, lbl, int(p.get("buffered", 0)), int(p.get("max_buffer", 4)), front_s])
		_ports_summary_label.text = "\n".join(lines)

	if selected_building is FormulaMachine:
		_update_formula_feedback(selected_building as FormulaMachine)
	elif selected_building is SourceMachine and is_instance_valid(_source_last_label):
		_source_last_label.text = "Last emitted: %s" % str(info.get("last_emitted", ""))
	elif selected_building is OperatorMachine and is_instance_valid(_operator_last_label):
		var lr := str(info.get("last_result", ""))
		_operator_last_label.text = "Last output: %s" % (lr if not lr.is_empty() else "—")
	elif selected_building is TurretMachine and is_instance_valid(_turret_stats_label):
		var tm := selected_building as TurretMachine
		_turret_stats_label.text = "Sentinels Mode: %s\nCharge: %d\nImpulse Buff: +%.1f\nCadence Buff: +%.2fs\nRadius: %.0f px" % [
			"ACTIVE" if tm.defense_mode_enabled else "STANDBY",
			tm.ammo, tm.damage_buff, tm.fire_rate_buff, tm.attack_range
		]
	elif selected_building is CoreBuilding and is_instance_valid(_core_summary_label):
		var core := selected_building as CoreBuilding
		var cred := economy_manager.credits if economy_manager != null else 0.0
		_core_summary_label.text = "Delivered: %d  ·  Proofs: ◈ %.1f" % [core.total_delivered, cred]
		_refresh_core_inventory(core)


func _refresh_core_inventory(core: CoreBuilding) -> void:
	if not is_instance_valid(_core_inventory_box):
		return
	for child in _core_inventory_box.get_children():
		child.queue_free()

	var inv: Dictionary = economy_manager.core_inventory if economy_manager != null else core.local_inventory
	if inv.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "No numbers delivered to the Origin Nexus yet."
		empty_lbl.add_theme_font_size_override("font_size", 11)
		empty_lbl.add_theme_color_override("font_color", COLOR_MUTED)
		_core_inventory_box.add_child(empty_lbl)
		return

	var pairs: Array = []
	for k in inv.keys():
		pairs.append([str(k), int(inv[k])])
	pairs.sort_custom(func(a, b): return int(a[1]) > int(b[1]))

	var cap := mini(pairs.size(), 12)
	for i in range(cap):
		var row := HBoxContainer.new()
		var k_lbl := Label.new()
		k_lbl.text = str(pairs[i][0])
		k_lbl.add_theme_font_size_override("font_size", 12)
		k_lbl.add_theme_color_override("font_color", COLOR_CYAN)
		k_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(k_lbl)

		var c_lbl := Label.new()
		c_lbl.text = "×%d" % int(pairs[i][1])
		c_lbl.add_theme_font_size_override("font_size", 12)
		c_lbl.add_theme_color_override("font_color", COLOR_TEXT)
		row.add_child(c_lbl)
		_core_inventory_box.add_child(row)


func _add_section_label(text: String, col: Color = COLOR_CYAN) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.add_theme_color_override("font_color", col)
	return lbl


func _make_style(bg: Color, border: Color, radius: int, bw: int, pad: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	return sb


func _style_line_edit(le: LineEdit, focus_accent: Color) -> void:
	var norm := _make_style(COLOR_RECESSED, COLOR_BORDER, 7, 1, 7)
	var foc := _make_style(COLOR_RECESSED, focus_accent, 7, 2, 7)
	le.add_theme_stylebox_override("normal", norm)
	le.add_theme_stylebox_override("focus", foc)
	le.add_theme_color_override("font_color", COLOR_TEXT)
	le.add_theme_color_override("font_placeholder_color", COLOR_MUTED)
	le.add_theme_color_override("caret_color", focus_accent)


func _style_btn(btn: Button, active: bool = false, accent: Color = COLOR_CYAN) -> void:
	var active_bg := Color(
		lerpf(COLOR_CARD.r, accent.r, 0.22),
		lerpf(COLOR_CARD.g, accent.g, 0.22),
		lerpf(COLOR_CARD.b, accent.b, 0.22),
		0.98
	)
	var bg := active_bg if active else COLOR_CARD
	var border := accent if active else COLOR_BORDER
	btn.add_theme_stylebox_override("normal", _make_style(bg, border, 7, 2 if active else 1, 6))
	btn.add_theme_stylebox_override("hover", _make_style(bg.lightened(0.08), accent, 7, 2 if active else 1, 6))
	btn.add_theme_stylebox_override("pressed", _make_style(bg.darkened(0.15), accent, 7, 2, 6))
	btn.add_theme_stylebox_override("disabled", _make_style(Color(0.047, 0.071, 0.118, 0.75), Color(0.14, 0.18, 0.26, 0.5), 7, 1, 6))
	btn.add_theme_color_override("font_color", COLOR_TEXT)
	btn.add_theme_color_override("font_disabled_color", Color(0.40, 0.45, 0.55))


func _on_building_selected(building: Node) -> void:
	if building is BuildingBase:
		inspect_building(building as BuildingBase)
	else:
		inspect_building(null)


func _on_building_removed(building_id: int, _def_id: StringName) -> void:
	if selected_building != null and is_instance_valid(selected_building) and selected_building.building_id == building_id:
		inspect_building(null)


func _on_tech_unlocked(_tech_id: StringName) -> void:
	if visible and selected_building != null and is_instance_valid(selected_building):
		_rebuild_for_building()


func _get_events() -> Node:
	if not is_inside_tree():
		return null
	var tree := get_tree()
	if tree != null and tree.root != null:
		return tree.root.get_node_or_null("GameEvents")
	return null


func _get_registry() -> Node:
	if not is_inside_tree():
		return null
	var tree := get_tree()
	if tree != null and tree.root != null:
		return tree.root.get_node_or_null("GameRegistry")
	return null
