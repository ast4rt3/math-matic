class_name BuildingInspector
extends PanelContainer

signal rotate_requested(building: BuildingBase)
signal demolish_requested(building: BuildingBase)
signal blueprint_copy_requested(building: BuildingBase)
signal closed()

const COLOR_BG := Color(0.08, 0.10, 0.14, 0.96)
const COLOR_CARD := Color(0.12, 0.15, 0.21, 0.96)
const COLOR_BORDER := Color(0.26, 0.33, 0.44, 0.92)
const COLOR_CYAN := Color(0.22, 0.86, 0.98, 1.0)
const COLOR_EMERALD := Color(0.22, 0.86, 0.56, 1.0)
const COLOR_AMBER := Color(0.96, 0.72, 0.24, 1.0)
const COLOR_ORANGE := Color(0.96, 0.52, 0.20, 1.0)
const COLOR_RED := Color(0.94, 0.34, 0.38, 1.0)
const COLOR_TEXT := Color(0.92, 0.95, 0.99, 1.0)
const COLOR_MUTED := Color(0.60, 0.67, 0.78, 1.0)

const ALL_DIGITS: Array[int] = [-1, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9]

var economy_manager: EconomyManager = null
var research_manager: ResearchManager = null
var selected_building: BuildingBase = null

var _ui_built: bool = false
var _connected_events: bool = false
var _poll_timer: float = 0.0

# Header widgets
var _title_label: Label
var _status_pill: PanelContainer
var _status_label: Label
var _status_msg_label: Label
var _stats_label: Label
var _rotate_btn: Button
var _copy_btn: Button
var _demolish_btn: Button
var _body_box: VBoxContainer

# Dynamic live-updated refs (rebound when contextual panel builds)
var _ports_summary_label: Label = null
var _formula_edit: LineEdit = null
var _formula_status_label: Label = null
var _formula_caret_label: Label = null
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
	offset_left = -362.0
	offset_right = -10.0
	offset_top = 56.0
	offset_bottom = -140.0
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", _make_style(COLOR_BG, COLOR_CYAN, 8, 2, 10))

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 8)
	add_child(root_vbox)

	# Title row
	var title_row := HBoxContainer.new()
	root_vbox.add_child(title_row)

	_title_label = Label.new()
	_title_label.text = "Building"
	_title_label.add_theme_font_size_override("font_size", 17)
	_title_label.add_theme_color_override("font_color", COLOR_TEXT)
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(_title_label)

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(28, 26)
	close_btn.focus_mode = Control.FOCUS_NONE
	_style_btn(close_btn)
	close_btn.pressed.connect(func():
		inspect_building(null)
		closed.emit()
	)
	title_row.add_child(close_btn)

	# Status LED row
	var status_row := HBoxContainer.new()
	status_row.add_theme_constant_override("separation", 8)
	root_vbox.add_child(status_row)

	_status_pill = PanelContainer.new()
	_status_pill.add_theme_stylebox_override("panel", _make_style(Color(0.10, 0.28, 0.20), COLOR_EMERALD, 10, 1, 4))
	status_row.add_child(_status_pill)

	_status_label = Label.new()
	_status_label.text = "RUNNING"
	_status_label.add_theme_font_size_override("font_size", 11)
	_status_label.add_theme_color_override("font_color", COLOR_EMERALD)
	_status_pill.add_child(_status_label)

	_status_msg_label = Label.new()
	_status_msg_label.text = ""
	_status_msg_label.add_theme_font_size_override("font_size", 11)
	_status_msg_label.add_theme_color_override("font_color", COLOR_MUTED)
	_status_msg_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_msg_label.clip_text = true
	status_row.add_child(_status_msg_label)

	# Throughput + Compute stats
	_stats_label = Label.new()
	_stats_label.text = "In: 0.0/s  •  Out: 0.0/s  •  1.0 CU"
	_stats_label.add_theme_font_size_override("font_size", 12)
	_stats_label.add_theme_color_override("font_color", COLOR_TEXT)
	root_vbox.add_child(_stats_label)

	# Action buttons
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	root_vbox.add_child(actions)

	_rotate_btn = Button.new()
	_rotate_btn.text = "Rotate [R]"
	_rotate_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rotate_btn.add_theme_font_size_override("font_size", 12)
	_rotate_btn.focus_mode = Control.FOCUS_NONE
	_style_btn(_rotate_btn)
	_rotate_btn.pressed.connect(func():
		if selected_building != null and is_instance_valid(selected_building):
			rotate_requested.emit(selected_building)
	)
	actions.add_child(_rotate_btn)

	_copy_btn = Button.new()
	_copy_btn.text = "Copy"
	_copy_btn.custom_minimum_size = Vector2(62, 0)
	_copy_btn.add_theme_font_size_override("font_size", 12)
	_copy_btn.focus_mode = Control.FOCUS_NONE
	_style_btn(_copy_btn, false, COLOR_AMBER)
	_copy_btn.pressed.connect(func():
		if selected_building != null and is_instance_valid(selected_building):
			blueprint_copy_requested.emit(selected_building)
	)
	actions.add_child(_copy_btn)

	_demolish_btn = Button.new()
	_demolish_btn.text = "Demolish"
	_demolish_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_demolish_btn.add_theme_font_size_override("font_size", 12)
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
	_body_box.add_theme_constant_override("separation", 10)
	scroll.add_child(_body_box)


func _clear_body() -> void:
	_ports_summary_label = null
	_formula_edit = null
	_formula_status_label = null
	_formula_caret_label = null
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
	_title_label.text = def.display_name if def != null else selected_building.name

	var is_core: bool = def != null and def.id == &"core"
	_rotate_btn.disabled = def == null or not def.rotatable
	_copy_btn.disabled = is_core
	_demolish_btn.disabled = is_core
	if def != null and not is_core:
		var refund := def.build_cost_credits * def.refund_ratio
		_demolish_btn.text = "Demolish (+$%.0f)" % refund
	else:
		_demolish_btn.text = "Core Protected"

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
		var lbl := Label.new()
		lbl.text = "Provides +%.0f Compute Capacity (CU) to your factory." % cg.compute_capacity
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", COLOR_EMERALD)
		_body_box.add_child(lbl)
	elif selected_building is TurretMachine:
		_turret_stats_label = Label.new()
		_turret_stats_label.add_theme_font_size_override("font_size", 12)
		_turret_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_body_box.add_child(_turret_stats_label)

	# Port buffers section (except Core which has 8 ports & own summary)
	if not is_core and def != null and not def.ports.is_empty():
		_body_box.add_child(HSeparator.new())
		var p_hdr := Label.new()
		p_hdr.text = "PORT BUFFERS"
		p_hdr.add_theme_font_size_override("font_size", 11)
		p_hdr.add_theme_color_override("font_color", COLOR_CYAN)
		_body_box.add_child(p_hdr)

		_ports_summary_label = Label.new()
		_ports_summary_label.add_theme_font_size_override("font_size", 11)
		_ports_summary_label.add_theme_color_override("font_color", COLOR_TEXT)
		_ports_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_body_box.add_child(_ports_summary_label)


func _build_source_editor(src: SourceMachine) -> void:
	var sec := _add_section_label("SOURCE CONFIGURATION")
	_body_box.add_child(sec)

	var seq_unlocked := true
	if research_manager != null and not research_manager.sandbox_unlocked:
		seq_unlocked = research_manager.is_building_unlocked(&"seq_generator") or (src.definition != null and src.definition.id == &"seq_generator")

	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 6)
	_body_box.add_child(mode_row)

	var const_btn := Button.new()
	const_btn.text = "Constant Digit"
	const_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	const_btn.focus_mode = Control.FOCUS_NONE
	_style_btn(const_btn, src.mode == "constant", COLOR_CYAN)
	const_btn.pressed.connect(func():
		src.set_constant_value(src.constant_value)
		_rebuild_for_building()
	)
	mode_row.add_child(const_btn)

	var seq_btn := Button.new()
	seq_btn.text = "Sequence" if seq_unlocked else "Sequence [Locked]"
	seq_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seq_btn.disabled = not seq_unlocked
	seq_btn.focus_mode = Control.FOCUS_NONE
	_style_btn(seq_btn, src.mode == "sequence", COLOR_CYAN)
	seq_btn.pressed.connect(func():
		src.set_sequence_type(src.sequence_type)
		_rebuild_for_building()
	)
	mode_row.add_child(seq_btn)

	if src.mode == "constant":
		var hint := Label.new()
		hint.text = "Select Output Digit / Constant:"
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
			btn.text = str(d)
			btn.custom_minimum_size = Vector2(68, 32)
			btn.disabled = not unlocked
			btn.focus_mode = Control.FOCUS_NONE
			_style_btn(btn, src.constant_value == d, COLOR_EMERALD)
			if unlocked:
				btn.pressed.connect(func():
					src.set_constant_value(d)
					_rebuild_for_building()
				)
			else:
				btn.tooltip_text = "Unlock this digit in the Tech Tree [T]"
			grid.add_child(btn)
	else:
		var hint := Label.new()
		hint.text = "Select Mathematical Sequence:"
		hint.add_theme_font_size_override("font_size", 11)
		hint.add_theme_color_override("font_color", COLOR_MUTED)
		_body_box.add_child(hint)

		var seq_labels := {
			"naturals": "Naturals (1, 2, 3, ...)",
			"evens": "Evens (2, 4, 6, ...)",
			"primes": "Primes (2, 3, 5, 7, ...)",
			"fibonacci": "Fibonacci (1, 1, 2, 3, 5, ...)",
		}
		for st in SourceMachine.SEQUENCE_TYPES:
			var btn := Button.new()
			btn.text = str(seq_labels.get(st, st.capitalize()))
			btn.focus_mode = Control.FOCUS_NONE
			_style_btn(btn, src.sequence_type == st, COLOR_EMERALD)
			btn.pressed.connect(func():
				src.set_sequence_type(st)
				_rebuild_for_building()
			)
			_body_box.add_child(btn)

		var reset_btn := Button.new()
		reset_btn.text = "Reset Sequence Counter"
		reset_btn.focus_mode = Control.FOCUS_NONE
		_style_btn(reset_btn, false, COLOR_AMBER)
		reset_btn.pressed.connect(func():
			src.reset_sequence()
			_update_live_telemetry()
		)
		_body_box.add_child(reset_btn)

	_source_last_label = Label.new()
	_source_last_label.add_theme_font_size_override("font_size", 12)
	_source_last_label.add_theme_color_override("font_color", COLOR_CYAN)
	_body_box.add_child(_source_last_label)


func _build_operator_editor(op_m: OperatorMachine) -> void:
	_body_box.add_child(_add_section_label("OPERATOR"))

	var op_lbl := Label.new()
	op_lbl.text = "Operation: %s" % op_m.op
	op_lbl.add_theme_font_size_override("font_size", 13)
	_body_box.add_child(op_lbl)

	if op_m.op == "DIV":
		var mode_lbl := Label.new()
		mode_lbl.text = "Division Mode:"
		mode_lbl.add_theme_font_size_override("font_size", 11)
		mode_lbl.add_theme_color_override("font_color", COLOR_MUTED)
		_body_box.add_child(mode_lbl)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		_body_box.add_child(row)

		var rat_btn := Button.new()
		rat_btn.text = "Exact Rational (A/B)"
		rat_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rat_btn.focus_mode = Control.FOCUS_NONE
		_style_btn(rat_btn, op_m.div_mode == "rational", COLOR_EMERALD)
		rat_btn.pressed.connect(func():
			op_m.set_div_mode("rational")
			_rebuild_for_building()
		)
		row.add_child(rat_btn)

		var dm_btn := Button.new()
		dm_btn.text = "Euclidean DivMod (Q+R)"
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
	_body_box.add_child(_add_section_label("ROUTING: %s" % rm.route_mode))

	if rm.route_mode == "SPLITTER":
		var preset_lbl := Label.new()
		preset_lbl.text = "Split Mode / Ratio (Port 1 : Port 2):"
		preset_lbl.add_theme_font_size_override("font_size", 11)
		preset_lbl.add_theme_color_override("font_color", COLOR_MUTED)
		_body_box.add_child(preset_lbl)

		var presets := [[1, 1, "1:1 (Round-Robin)"], [2, 1, "2:1"], [3, 1, "3:1"], [1, 2, "1:2"]]
		var p_row := HBoxContainer.new()
		p_row.add_theme_constant_override("separation", 4)
		_body_box.add_child(p_row)
		for p in presets:
			var a: int = int(p[0])
			var b: int = int(p[1])
			var btn := Button.new()
			btn.text = str(p[2])
			btn.add_theme_font_size_override("font_size", 11)
			btn.focus_mode = Control.FOCUS_NONE
			_style_btn(btn, rm.ratio_a == a and rm.ratio_b == b, COLOR_CYAN)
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
		spin_a.prefix = "Out1: "
		spin_a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		spin_row.add_child(spin_a)

		var spin_b := SpinBox.new()
		spin_b.min_value = 1
		spin_b.max_value = 16
		spin_b.value = rm.ratio_b
		spin_b.prefix = "Out2: "
		spin_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		spin_row.add_child(spin_b)

		spin_a.value_changed.connect(func(v: float): rm.set_split_ratio(int(v), int(spin_b.value)))
		spin_b.value_changed.connect(func(v: float): rm.set_split_ratio(int(spin_a.value), int(v)))

	elif rm.route_mode == "FILTER":
		var pred_lbl := Label.new()
		pred_lbl.text = "Match Predicate (True -> Port T, False -> Port F):"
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
		cmp_lbl.text = "Compare Value:"
		cmp_lbl.add_theme_font_size_override("font_size", 12)
		val_row.add_child(cmp_lbl)

		var cmp_edit := LineEdit.new()
		cmp_edit.text = rm.compare_value_str
		cmp_edit.placeholder_text = "e.g. 10 or 3/4"
		cmp_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cmp_edit.editable = not rm.predicate.begins_with("is_")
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
				info_lbl.text = "Alternates fairly between Input 1 and Input 2."
			"BUFFER":
				info_lbl.text = "32-item FIFO smoothing tank."
			"DUPLICATOR":
				info_lbl.text = "Clones each incoming item to both Output 1 and Output 2."
		info_lbl.add_theme_font_size_override("font_size", 12)
		info_lbl.add_theme_color_override("font_color", COLOR_MUTED)
		info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_body_box.add_child(info_lbl)


func _build_formula_editor(fm: FormulaMachine) -> void:
	_body_box.add_child(_add_section_label("FORMULA PROGRAM (MK%d)" % fm.tier))

	# Preset selector
	var reg := _get_registry()
	var recipes: Array = reg.get_all_recipes() if reg != null else []
	if not recipes.is_empty():
		var preset_row := HBoxContainer.new()
		preset_row.add_theme_constant_override("separation", 6)
		_body_box.add_child(preset_row)

		var p_lbl := Label.new()
		p_lbl.text = "Preset:"
		p_lbl.add_theme_font_size_override("font_size", 11)
		p_lbl.add_theme_color_override("font_color", COLOR_MUTED)
		preset_row.add_child(p_lbl)

		var preset_opt := OptionButton.new()
		preset_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		preset_opt.add_item("— Select Recipe —", 0)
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

	# Expression LineEdit
	_formula_edit = LineEdit.new()
	_formula_edit.text = fm.expression
	_formula_edit.placeholder_text = "e.g. 2 * a + b"
	_formula_edit.add_theme_font_size_override("font_size", 14)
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

	_formula_status_label = Label.new()
	_formula_status_label.add_theme_font_size_override("font_size", 11)
	_formula_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_box.add_child(_formula_status_label)

	# Variable chips
	var var_row := HBoxContainer.new()
	var_row.add_theme_constant_override("separation", 4)
	_body_box.add_child(var_row)
	var var_lbl := Label.new()
	var_lbl.text = "Vars:"
	var_lbl.add_theme_font_size_override("font_size", 11)
	var_lbl.add_theme_color_override("font_color", COLOR_MUTED)
	var_row.add_child(var_lbl)

	var var_names := ["a", "b", "c", "d"]
	for i in range(fm.max_vars):
		var vname: String = var_names[i]
		var chip := Button.new()
		chip.text = vname
		chip.custom_minimum_size = Vector2(34, 24)
		chip.add_theme_font_size_override("font_size", 11)
		chip.focus_mode = Control.FOCUS_NONE
		_style_btn(chip, false, COLOR_CYAN)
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
		chip.text = op_s
		chip.custom_minimum_size = Vector2(54, 24)
		chip.add_theme_font_size_override("font_size", 11)
		chip.focus_mode = Control.FOCUS_NONE
		_style_btn(chip, false, COLOR_BORDER)
		chip.pressed.connect(_insert_formula_snippet.bind(fm, snippet))
		ops_grid.add_child(chip)

	# Live preview panel
	var prev_panel := PanelContainer.new()
	prev_panel.add_theme_stylebox_override("panel", _make_style(COLOR_CARD, COLOR_BORDER, 6, 1, 6))
	_body_box.add_child(prev_panel)

	_formula_preview_label = Label.new()
	_formula_preview_label.add_theme_font_size_override("font_size", 12)
	_formula_preview_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prev_panel.add_child(_formula_preview_label)

	# Error policy toggle
	var err_lbl := Label.new()
	err_lbl.text = "Error Policy:"
	err_lbl.add_theme_font_size_override("font_size", 11)
	err_lbl.add_theme_color_override("font_color", COLOR_MUTED)
	_body_box.add_child(err_lbl)

	var pol_row := HBoxContainer.new()
	pol_row.add_theme_constant_override("separation", 6)
	_body_box.add_child(pol_row)

	var emit_btn := Button.new()
	emit_btn.text = "Emit ERR"
	emit_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	emit_btn.focus_mode = Control.FOCUS_NONE
	_style_btn(emit_btn, fm.error_policy == FormulaMachine.POLICY_EMIT_ERROR, COLOR_AMBER)
	emit_btn.pressed.connect(func():
		fm.set_error_policy(FormulaMachine.POLICY_EMIT_ERROR)
		_rebuild_for_building()
	)
	pol_row.add_child(emit_btn)

	var halt_btn := Button.new()
	halt_btn.text = "Halt Machine"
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
	if prog == null or not prog.is_valid:
		var msg := prog.error_message if prog != null else "Invalid expression"
		var col := prog.error_column if prog != null else -1
		_formula_status_label.text = "Error (col %d): %s" % [col + 1, msg] if col >= 0 else "Error: %s" % msg
		_formula_status_label.add_theme_color_override("font_color", COLOR_RED)
		if is_instance_valid(_formula_caret_label):
			if col >= 0:
				_formula_caret_label.text = " ".repeat(mini(col, 32)) + "^ column %d" % (col + 1)
				_formula_caret_label.visible = true
			else:
				_formula_caret_label.visible = false
	else:
		var port_names: Array[String] = []
		var labels := ["A", "B", "C", "D"]
		for i in range(4):
			if (prog.used_vars_mask & (1 << i)) != 0:
				port_names.append(labels[i])
		var ports_str := ",".join(port_names) if not port_names.is_empty() else "Const"
		var eff_cap := fm.max_complexity
		if research_manager != null and not research_manager.sandbox_unlocked:
			var rm_cap := research_manager.get_formula_complexity_cap()
			if rm_cap > 0:
				eff_cap = mini(eff_cap, rm_cap)
		_formula_status_label.text = "Complexity %d/%d  •  Cycle %dt  •  Ports: %s" % [
			prog.complexity, eff_cap, fm.get_effective_cycle_ticks(), ports_str
		]
		_formula_status_label.add_theme_color_override("font_color", COLOR_EMERALD)
		if is_instance_valid(_formula_caret_label):
			_formula_caret_label.visible = false

	if is_instance_valid(_formula_preview_label):
		var prev: Dictionary = fm.get_live_preview()
		if bool(prev.get("valid", false)):
			var tag := "(buffered)" if bool(prev.get("using_buffered", false)) else "(sample)"
			var inp := str(prev.get("inputs_text", ""))
			var res := str(prev.get("result_text", ""))
			_formula_preview_label.text = "Preview %s:\n%s  →  %s" % [tag, inp if not inp.is_empty() else "const", res]
			_formula_preview_label.add_theme_color_override("font_color", COLOR_RED if bool(prev.get("is_error", false)) else COLOR_CYAN)
		else:
			_formula_preview_label.text = "Preview unavailable"
			_formula_preview_label.add_theme_color_override("font_color", COLOR_MUTED)

	if is_instance_valid(_formula_resume_btn):
		_formula_resume_btn.visible = fm._halted_on_error


func _build_core_inspector(_core: CoreBuilding) -> void:
	_body_box.add_child(_add_section_label("CORE DELIVERY SUMMARY"))

	_core_summary_label = Label.new()
	_core_summary_label.add_theme_font_size_override("font_size", 12)
	_core_summary_label.add_theme_color_override("font_color", COLOR_TEXT)
	_body_box.add_child(_core_summary_label)

	var inv_hdr := Label.new()
	inv_hdr.text = "TOP STORED NUMBERS (MAX 12)"
	inv_hdr.add_theme_font_size_override("font_size", 11)
	inv_hdr.add_theme_color_override("font_color", COLOR_CYAN)
	_body_box.add_child(inv_hdr)

	_core_inventory_box = VBoxContainer.new()
	_core_inventory_box.add_theme_constant_override("separation", 3)
	_body_box.add_child(_core_inventory_box)

	_body_box.add_child(HSeparator.new())
	var tips := Label.new()
	tips.text = "Spot Market Tips:\n• Primes pay 1.5× • Fractions 1.35× • Squares 1.25×\n• Higher formula complexity boosts sale price\n• Spamming 1 value triggers 60s oversupply decay\n• Delivering ERR items incurs -$2 disposal fee"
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
			st_text = "RUNNING"
		BuildingBase.Status.STARVED:
			st_col = COLOR_AMBER
			st_text = "STARVED"
		BuildingBase.Status.BLOCKED:
			st_col = COLOR_ORANGE
			st_text = "BLOCKED"
		BuildingBase.Status.ERROR:
			st_col = COLOR_RED
			st_text = "ERROR"

	_status_label.text = st_text
	_status_label.add_theme_color_override("font_color", st_col)
	_status_pill.add_theme_stylebox_override("panel", _make_style(st_col.darkened(0.75), st_col, 10, 1, 4))
	_status_msg_label.text = str(info.get("status_message", ""))

	var cu_draw := float(info.get("compute_draw", 0.0))
	var cu_bonus := float(info.get("compute_bonus", 0.0))
	var cu_str := "+%.0f CU" % cu_bonus if cu_bonus > 0.0 else "%.1f CU" % cu_draw
	_stats_label.text = "In: %.1f/s  •  Out: %.1f/s  •  %s" % [
		float(info.get("items_in_s", 0.0)),
		float(info.get("items_out_s", 0.0)),
		cu_str,
	]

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
			var front_s := " [%s]" % front if not front.is_empty() else ""
			lines.append("%s %s: %d/%d%s" % [role.left(3), lbl, int(p.get("buffered", 0)), int(p.get("max_buffer", 4)), front_s])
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
		_turret_stats_label.text = "Defense Mode: %s\nAmmo: %d\nDamage Buff: +%.1f\nFire Rate Buff: +%.2fs\nRange: %.0f px" % [
			"ACTIVE" if tm.defense_mode_enabled else "OFF",
			tm.ammo, tm.damage_buff, tm.fire_rate_buff, tm.attack_range
		]
	elif selected_building is CoreBuilding and is_instance_valid(_core_summary_label):
		var core := selected_building as CoreBuilding
		var cred := economy_manager.credits if economy_manager != null else 0.0
		_core_summary_label.text = "Total Delivered: %d  •  Credits: $%.1f" % [core.total_delivered, cred]
		_refresh_core_inventory(core)


func _refresh_core_inventory(core: CoreBuilding) -> void:
	if not is_instance_valid(_core_inventory_box):
		return
	for child in _core_inventory_box.get_children():
		child.queue_free()

	var inv: Dictionary = economy_manager.core_inventory if economy_manager != null else core.local_inventory
	if inv.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "No numbers delivered yet."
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


func _add_section_label(text: String) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", COLOR_CYAN)
	return lbl


func _make_style(bg: Color, border: Color, radius: int, bw: int, pad: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	return sb


func _style_btn(btn: Button, active: bool = false, accent: Color = COLOR_CYAN) -> void:
	var bg := Color(0.11, 0.28, 0.36) if active else COLOR_CARD
	var border := accent if active else COLOR_BORDER
	btn.add_theme_stylebox_override("normal", _make_style(bg, border, 5, 2 if active else 1, 5))
	btn.add_theme_stylebox_override("hover", _make_style(bg.lightened(0.08), accent, 5, 2 if active else 1, 5))
	btn.add_theme_stylebox_override("pressed", _make_style(bg.darkened(0.15), accent, 5, 2, 5))
	btn.add_theme_stylebox_override("disabled", _make_style(Color(0.09, 0.10, 0.13, 0.7), Color(0.20, 0.22, 0.26, 0.5), 5, 1, 5))
	btn.add_theme_color_override("font_color", COLOR_TEXT)
	btn.add_theme_color_override("font_disabled_color", Color(0.45, 0.48, 0.54))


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
