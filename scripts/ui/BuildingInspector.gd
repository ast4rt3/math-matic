class_name BuildingInspector
extends PanelContainer

signal rotate_requested(building: BuildingBase)
signal demolish_requested(building: BuildingBase)
signal blueprint_copy_requested(building: BuildingBase)
signal closed()

const UiIconScript := preload("res://scripts/ui/UiIcon.gd")

# Canonical Mathematical Atelier Palette
const COLOR_BG := Color(0.055, 0.086, 0.149, 0.92) # #0E1626 @ 92%
const COLOR_CARD := Color(0.078, 0.122, 0.200, 0.96) # #141F33
const COLOR_CARD_HOVER := Color(0.110, 0.169, 0.275, 0.98) # #1C2B46
const COLOR_RECESSED := Color(0.035, 0.055, 0.098, 0.96) # #090E19
const COLOR_BORDER := Color(0.165, 0.231, 0.345, 0.92) # #2A3B58
const COLOR_BORDER_SUBTLE := Color(0.118, 0.169, 0.259, 1.0) # #1E2B42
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

const CATEGORY_DISPLAY_COZY: Dictionary = {
	"Sources": "MAKERS",
	"Operators": "MACHINES",
	"Routing": "SORTING",
	"Formulas": "RECIPES",
	"Utility": "FACTORY",
	"Wires": "BELTS",
	"Defense": "DEFENSE",
}

const CATEGORY_DISPLAY_NERDY: Dictionary = {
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
var _nerdy_subtitle_label: Label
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
var _formula_blocks_preview: Label = null
var _formula_cards_preview: Label = null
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
var _stream_last_label: Label = null
var _blender_last_label: Label = null

# Per-building 3-Step Formula Ramp state
var _formula_tab_by_bid: Dictionary = {} # int -> "cards" | "blocks" | "type"
var _easy_card_state_by_bid: Dictionary = {} # int -> {"card": int, "k": int, "b": int}
var _snap_tokens_by_bid: Dictionary = {} # int -> Array[String]

# Cached live telemetry styles & values (avoid redundant relayouts/allocations every 0.2s)
var _panel_style: StyleBoxFlat = null
var _status_pill_style: StyleBoxFlat = null
var _formula_bar_fill: StyleBoxFlat = null
var _last_status_key: String = ""
var _last_status_msg: String = ""
var _last_in_stat: String = ""
var _last_out_stat: String = ""
var _last_flux_stat: String = ""
var _last_ports_text: String = ""
var _last_machine_detail_text: String = ""
var _last_formula_status_text: String = ""
var _last_formula_status_is_err: int = -1
var _last_formula_caret_text: String = ""
var _last_formula_preview_text: String = ""
var _last_formula_preview_state: int = -1
var _last_formula_bar_col: Color = Color(-1.0, -1.0, -1.0, 1.0)
var _last_core_inv_sig: String = ""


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
			if events.has_signal("nerdy_mode_changed"):
				events.connect("nerdy_mode_changed", _on_nerdy_mode_changed)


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
	offset_left = -336.0
	offset_right = -12.0
	offset_top = 66.0
	offset_bottom = -142.0
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_panel_style = _make_style(COLOR_BG, COLOR_BORDER, 10, 1, 8)
	_panel_style.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	_panel_style.shadow_size = 14
	_panel_style.shadow_offset = Vector2(0, 4)
	add_theme_stylebox_override("panel", _panel_style)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 5)
	add_child(root_vbox)

	# 2px Category-colored header strip
	_header_strip = ColorRect.new()
	_header_strip.custom_minimum_size = Vector2(0, 2)
	_header_strip.color = COLOR_CYAN
	_header_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vbox.add_child(_header_strip)

	# Title row (~32px)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 6)
	title_row.alignment = BoxContainer.ALIGNMENT_CENTER
	root_vbox.add_child(title_row)

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 0)
	title_row.add_child(title_col)

	_category_label = Label.new()
	_category_label.text = "WORKSHOP INSPECTOR"
	_category_label.add_theme_font_size_override("font_size", 9)
	_category_label.add_theme_color_override("font_color", COLOR_CYAN)
	title_col.add_child(_category_label)

	_title_label = Label.new()
	_title_label.text = "Machine"
	_title_label.add_theme_font_size_override("font_size", 16)
	_title_label.add_theme_color_override("font_color", COLOR_TEXT)
	_title_label.clip_text = true
	title_col.add_child(_title_label)

	_nerdy_subtitle_label = Label.new()
	_nerdy_subtitle_label.text = ""
	_nerdy_subtitle_label.add_theme_font_size_override("font_size", 10)
	_nerdy_subtitle_label.add_theme_color_override("font_color", COLOR_CYAN)
	_nerdy_subtitle_label.clip_text = true
	_nerdy_subtitle_label.visible = false
	title_col.add_child(_nerdy_subtitle_label)

	var close_btn := Button.new()
	close_btn.text = ""
	close_btn.tooltip_text = "Close (Esc)"
	close_btn.custom_minimum_size = Vector2(26, 26)
	close_btn.focus_mode = Control.FOCUS_NONE
	_style_btn(close_btn, false, COLOR_HIGHLIGHT)
	var close_center := CenterContainer.new()
	close_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	close_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	close_center.add_child(UiIconScript.make("close", COLOR_TEXT, 11.0))
	close_btn.add_child(close_center)
	close_btn.pressed.connect(func():
		inspect_building(null)
		closed.emit()
	)
	title_row.add_child(close_btn)

	# Status pill row (~22px)
	var status_row := HBoxContainer.new()
	status_row.add_theme_constant_override("separation", 6)
	status_row.alignment = BoxContainer.ALIGNMENT_CENTER
	root_vbox.add_child(status_row)

	_status_pill = PanelContainer.new()
	_status_pill_style = _make_style_hv(Color(0.06, 0.22, 0.16), COLOR_EMERALD, 6, 1, 6, 2)
	_status_pill.add_theme_stylebox_override("panel", _status_pill_style)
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

	# Recessed Live Telemetry Well (~26px: In/s | Out/s | Power/Flux)
	var stat_panel := PanelContainer.new()
	stat_panel.add_theme_stylebox_override("panel", _make_style_hv(COLOR_RECESSED, COLOR_BORDER_SUBTLE, 6, 1, 8, 4))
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
	_flux_stat_label.text = "Power 1.0"
	_flux_stat_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_flux_stat_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_flux_stat_label.add_theme_font_size_override("font_size", 11)
	_flux_stat_label.add_theme_color_override("font_color", COLOR_IVORY)
	stat_row.add_child(_flux_stat_label)

	# Compact Action Buttons (~26px)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 5)
	root_vbox.add_child(actions)

	_rotate_btn = Button.new()
	_rotate_btn.text = "Rotate"
	_rotate_btn.tooltip_text = "Rotate (R)"
	_rotate_btn.custom_minimum_size = Vector2(0, 26)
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
	_copy_btn.tooltip_text = "Copy machine as blueprint"
	_copy_btn.custom_minimum_size = Vector2(0, 26)
	_copy_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_copy_btn.add_theme_font_size_override("font_size", 11)
	_copy_btn.focus_mode = Control.FOCUS_NONE
	_style_btn(_copy_btn, false, COLOR_GOLD)
	_copy_btn.pressed.connect(func():
		if selected_building != null and is_instance_valid(selected_building):
			blueprint_copy_requested.emit(selected_building)
	)
	actions.add_child(_copy_btn)

	_demolish_btn = Button.new()
	_demolish_btn.text = "Delete"
	_demolish_btn.tooltip_text = "Delete machine"
	_demolish_btn.custom_minimum_size = Vector2(0, 26)
	_demolish_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_demolish_btn.add_theme_font_size_override("font_size", 11)
	_demolish_btn.focus_mode = Control.FOCUS_NONE
	_style_btn(_demolish_btn, false, COLOR_RED)
	_demolish_btn.pressed.connect(func():
		if selected_building != null and is_instance_valid(selected_building):
			demolish_requested.emit(selected_building)
	)
	actions.add_child(_demolish_btn)

	var divider := ColorRect.new()
	divider.custom_minimum_size = Vector2(0, 1)
	divider.color = COLOR_BORDER_SUBTLE
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vbox.add_child(divider)

	# Scrollable body
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vbox.add_child(scroll)

	_body_box = VBoxContainer.new()
	_body_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_box.add_theme_constant_override("separation", 4)
	scroll.add_child(_body_box)


func _clear_body() -> void:
	_ports_summary_label = null
	_formula_edit = null
	_formula_blocks_preview = null
	_formula_cards_preview = null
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
	_stream_last_label = null
	_blender_last_label = null
	_formula_bar_fill = null
	_last_status_key = ""
	_last_status_msg = ""
	_last_in_stat = ""
	_last_out_stat = ""
	_last_flux_stat = ""
	_last_ports_text = ""
	_last_machine_detail_text = ""
	_last_formula_status_text = ""
	_last_formula_status_is_err = -1
	_last_formula_caret_text = ""
	_last_formula_preview_text = ""
	_last_formula_preview_state = -1
	_last_formula_bar_col = Color(-1.0, -1.0, -1.0, 1.0)
	_last_core_inv_sig = ""

	for child in _body_box.get_children():
		child.queue_free()


func _rebuild_for_building() -> void:
	_clear_body()
	if selected_building == null or not is_instance_valid(selected_building):
		return

	var nerdy := _is_nerdy_mode()
	var def: BuildingDefinition = selected_building.definition
	var cat_key := def.category if def != null else "Utility"
	var cat_col: Color = CATEGORY_COLORS.get(cat_key, COLOR_CYAN)
	var cat_name := MathTheme.get_category_display_name(cat_key, nerdy).to_upper()

	if is_instance_valid(_header_strip):
		_header_strip.color = cat_col
	if is_instance_valid(_category_label):
		_category_label.text = cat_name
		_category_label.add_theme_color_override("font_color", cat_col)
	if _panel_style != null:
		_panel_style.border_color = Color(cat_col.r, cat_col.g, cat_col.b, 0.55)

	_title_label.text = def.display_name if def != null else selected_building.name
	if is_instance_valid(_nerdy_subtitle_label):
		var nn: Variant = def.get("nerdy_name") if def != null else ""
		var nn_str := str(nn) if nn != null else ""
		_nerdy_subtitle_label.visible = nerdy and not nn_str.is_empty()
		_nerdy_subtitle_label.text = nn_str

	var is_core: bool = def != null and def.id == &"core"
	_rotate_btn.disabled = def == null or not def.rotatable
	_copy_btn.disabled = is_core
	_copy_btn.text = "Blueprint"
	_demolish_btn.disabled = is_core
	var coin_unit := "Proofs" if nerdy else "Coins"
	if def != null and not is_core:
		var refund := def.build_cost_credits * def.refund_ratio
		_demolish_btn.text = "Delete"
		_demolish_btn.tooltip_text = "Delete (+%.0f %s refund)" % [refund, coin_unit]
	else:
		_demolish_btn.text = "Protected"
		_demolish_btn.tooltip_text = "Origin Nexus cannot be deleted" if nerdy else "Delivery Hub cannot be deleted"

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
	elif selected_building is StreamMachine:
		_build_stream_editor(selected_building as StreamMachine)
	elif selected_building is MatrixBlenderMachine:
		_build_blender_editor(selected_building as MatrixBlenderMachine)
	elif selected_building is CoreBuilding:
		_build_core_inspector(selected_building as CoreBuilding)
	elif selected_building is ComputeGenerator:
		var cg := selected_building as ComputeGenerator
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _make_style(COLOR_CARD, COLOR_IVORY, 8, 1, 8))
		var lbl := Label.new()
		if nerdy:
			lbl.text = "Expands workshop Logic Flux capacity by +%.0f Flux." % cg.compute_capacity
		else:
			lbl.text = "Boosts workshop Power capacity by +%.0f Power so machines keep running at 100%% speed." % cg.compute_capacity
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_size_override("font_size", 11)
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
		_body_box.add_child(_add_section_label("CONDUIT PORT BUFFERS" if nerdy else "BELT PORT BUFFERS", cat_col))

		var p_card := PanelContainer.new()
		p_card.add_theme_stylebox_override("panel", _make_style(COLOR_RECESSED, COLOR_BORDER, 7, 1, 7))
		_body_box.add_child(p_card)

		_ports_summary_label = Label.new()
		_ports_summary_label.add_theme_font_size_override("font_size", 11)
		_ports_summary_label.add_theme_color_override("font_color", COLOR_TEXT)
		_ports_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		p_card.add_child(_ports_summary_label)


func _build_source_editor(src: SourceMachine) -> void:
	var nerdy := _is_nerdy_mode()
	_body_box.add_child(_add_section_label("AXIOM CONFIGURATION" if nerdy else "NUMBER MAKER", COLOR_GOLD))

	var seq_unlocked := true
	if research_manager != null and not research_manager.sandbox_unlocked:
		seq_unlocked = research_manager.is_building_unlocked(&"seq_generator") or (src.definition != null and src.definition.id == &"seq_generator")

	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 6)
	_body_box.add_child(mode_row)

	var const_btn := Button.new()
	const_btn.text = "Constant Axiom" if nerdy else "Fixed Number"
	const_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	const_btn.focus_mode = Control.FOCUS_NONE
	_style_btn(const_btn, src.mode == "constant", COLOR_GOLD)
	const_btn.pressed.connect(func():
		src.set_constant_value(src.constant_value)
		_rebuild_for_building()
	)
	mode_row.add_child(const_btn)

	var seq_btn := Button.new()
	var seq_name := "Series Loom" if nerdy else "Pattern Maker"
	seq_btn.text = seq_name if seq_unlocked else ("%s (Locked)" % ("Series" if nerdy else "Pattern"))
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
		hint.text = "Select Fundamental Constant:" if nerdy else "Pick Starting Number:"
		hint.add_theme_font_size_override("font_size", 11)
		hint.add_theme_color_override("font_color", COLOR_MUTED)
		_body_box.add_child(hint)

		var grid := GridContainer.new()
		grid.columns = 4
		grid.add_theme_constant_override("h_separation", 5)
		grid.add_theme_constant_override("v_separation", 5)
		_body_box.add_child(grid)

		for d in ALL_DIGITS:
			var unlocked := true
			if research_manager != null and not research_manager.sandbox_unlocked:
				unlocked = research_manager.is_digit_unlocked(d)
			var btn := Button.new()
			btn.text = "−1" if d == -1 else str(d)
			btn.custom_minimum_size = Vector2(0, 30)
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.disabled = not unlocked
			btn.focus_mode = Control.FOCUS_NONE
			_style_btn(btn, src.constant_value == d, COLOR_GOLD)
			if unlocked:
				btn.pressed.connect(func():
					src.set_constant_value(d)
					_rebuild_for_building()
				)
			else:
				btn.tooltip_text = "Prove the required Theorem in the Codex (T)" if nerdy else "Unlock in Upgrades (T)"
			grid.add_child(btn)
	else:
		var hint := Label.new()
		hint.text = "Select Infinite Progression:" if nerdy else "Pick Number Pattern:"
		hint.add_theme_font_size_override("font_size", 11)
		hint.add_theme_color_override("font_color", COLOR_MUTED)
		_body_box.add_child(hint)

		var seq_labels_nerdy := {
			"naturals": "ℕ · Naturals (1, 2, 3, …)",
			"evens": "2n · Evens (2, 4, 6, …)",
			"primes": "ℙ · Primes (2, 3, 5, 7, …)",
			"fibonacci": "Fₙ · Fibonacci (1, 1, 2, 3, 5, …)",
		}
		var seq_labels_cozy := {
			"naturals": "Counter (1, 2, 3…)",
			"evens": "Evens (2, 4, 6…)",
			"primes": "Unbreakables (2, 3, 5, 7…)",
			"fibonacci": "Spiral Steps (1, 1, 2, 3, 5…)",
		}
		var seq_labels := seq_labels_nerdy if nerdy else seq_labels_cozy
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
		reset_btn.text = "Reset Series Counter" if nerdy else "Restart Pattern"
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
	var nerdy := _is_nerdy_mode()
	_body_box.add_child(_add_section_label("ALGEBRAIC OPERATOR" if nerdy else "MACHINE ACTION", COLOR_CYAN))

	var op_names := {
		"ADD": "Add (A + B)",
		"SUB": "Subtract (A − B)",
		"NEG": "Flip Sign (−A)",
		"MUL": "Multiply (A × B)",
		"DIV": "Divide (A ÷ B)",
		"MOD": "Leftover (A mod B)",
		"POW": "Boost (A ^ B)",
		"SQRT": "Un-Square (√A)",
		"GCD": "Common Fit (gcd)" if nerdy else "Common Fit",
	}
	var op_lbl := Label.new()
	op_lbl.text = "Action: %s" % str(op_names.get(op_m.op, op_m.op))
	op_lbl.add_theme_font_size_override("font_size", 13)
	op_lbl.add_theme_color_override("font_color", COLOR_TEXT)
	_body_box.add_child(op_lbl)

	if op_m.op == "GCD":
		var hint_card := PanelContainer.new()
		hint_card.add_theme_stylebox_override("panel", _make_style(COLOR_RECESSED, COLOR_CYAN, 7, 1, 7))
		var hint_lbl := Label.new()
		hint_lbl.text = "Example: 12 & 18 -> 6"
		hint_lbl.add_theme_font_size_override("font_size", 12)
		hint_lbl.add_theme_color_override("font_color", COLOR_CYAN)
		hint_card.add_child(hint_lbl)
		_body_box.add_child(hint_card)

	if op_m.op == "DIV":
		var mode_lbl := Label.new()
		mode_lbl.text = "Quotient Mode:" if nerdy else "Divider Style:"
		mode_lbl.add_theme_font_size_override("font_size", 11)
		mode_lbl.add_theme_color_override("font_color", COLOR_MUTED)
		_body_box.add_child(mode_lbl)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		_body_box.add_child(row)

		var rat_btn := Button.new()
		rat_btn.text = "Exact Rational (a/b)" if nerdy else "Exact Slice (3/4)"
		rat_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rat_btn.add_theme_font_size_override("font_size", 11)
		rat_btn.focus_mode = Control.FOCUS_NONE
		_style_btn(rat_btn, op_m.div_mode == "rational", COLOR_MINT)
		rat_btn.pressed.connect(func():
			op_m.set_div_mode("rational")
			_rebuild_for_building()
		)
		row.add_child(rat_btn)

		var dm_btn := Button.new()
		dm_btn.text = "Euclidean (Q & R)" if nerdy else "Packs & Leftovers (Q & R)"
		dm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dm_btn.add_theme_font_size_override("font_size", 11)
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
	var nerdy := _is_nerdy_mode()
	_body_box.add_child(_add_section_label(("STREAM ROUTING · %s" if nerdy else "BELT SORTING · %s") % rm.route_mode, COLOR_MINT))

	if rm.route_mode == "SPLITTER":
		var preset_lbl := Label.new()
		preset_lbl.text = "Bifurcation Ratio (Out 1 : Out 2):" if nerdy else "Split Ratio (Lane 1 : Lane 2):"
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
		if nerdy:
			pred_lbl.text = "Predicate Sieve (True -> Port T, False -> Port F):"
		else:
			pred_lbl.text = "Sort Rule (Yes -> Top Out, No -> Bottom Out):"
		pred_lbl.add_theme_font_size_override("font_size", 11)
		pred_lbl.add_theme_color_override("font_color", COLOR_MUTED)
		pred_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_body_box.add_child(pred_lbl)

		var out_badges := HBoxContainer.new()
		out_badges.add_theme_constant_override("separation", 6)
		_body_box.add_child(out_badges)
		var yes_pill := PanelContainer.new()
		yes_pill.add_theme_stylebox_override("panel", _make_style_hv(COLOR_EMERALD.darkened(0.76), COLOR_EMERALD, 6, 1, 6, 3))
		var yes_row := HBoxContainer.new()
		yes_row.add_theme_constant_override("separation", 4)
		yes_row.alignment = BoxContainer.ALIGNMENT_CENTER
		yes_row.add_child(UiIconScript.make("check", COLOR_EMERALD, 11.0))
		var yes_lbl := Label.new()
		yes_lbl.text = "True (Port T)" if nerdy else "Yes (Top)"
		yes_lbl.add_theme_font_size_override("font_size", 10)
		yes_lbl.add_theme_color_override("font_color", COLOR_EMERALD)
		yes_row.add_child(yes_lbl)
		yes_pill.add_child(yes_row)
		out_badges.add_child(yes_pill)

		var no_pill := PanelContainer.new()
		no_pill.add_theme_stylebox_override("panel", _make_style_hv(COLOR_RED.darkened(0.76), COLOR_RED, 6, 1, 6, 3))
		var no_row := HBoxContainer.new()
		no_row.add_theme_constant_override("separation", 4)
		no_row.alignment = BoxContainer.ALIGNMENT_CENTER
		no_row.add_child(UiIconScript.make("close", COLOR_RED, 10.0))
		var no_lbl := Label.new()
		no_lbl.text = "False (Port F)" if nerdy else "No (Bottom)"
		no_lbl.add_theme_font_size_override("font_size", 10)
		no_lbl.add_theme_color_override("font_color", COLOR_RED)
		no_row.add_child(no_lbl)
		no_pill.add_child(no_row)
		out_badges.add_child(no_pill)

		var pred_opt := OptionButton.new()
		pred_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pred_opt.fit_to_longest_item = false
		pred_opt.clip_text = true
		pred_opt.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var sel_idx := 0
		var friendly_preds := {
			"is_prime": "is Unbreakable (prime)",
			"is_even": "is Even",
			"is_odd": "is Odd",
			"is_int": "is Whole Number",
			"is_rational": "is Exact Slice (fraction)",
			"is_error": "is Fizzle Scrap",
		}
		for i in range(RoutingMachine.VALID_PREDICATES.size()):
			var p: String = RoutingMachine.VALID_PREDICATES[i]
			var label_p: String = p if nerdy else str(friendly_preds.get(p, p))
			pred_opt.add_item(label_p, i)
			if p == rm.predicate:
				sel_idx = i
		pred_opt.select(sel_idx)
		_body_box.add_child(pred_opt)

		var val_row := HBoxContainer.new()
		val_row.add_theme_constant_override("separation", 6)
		_body_box.add_child(val_row)

		var cmp_lbl := Label.new()
		cmp_lbl.text = "Threshold:" if nerdy else "Compare to:"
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
				info_lbl.text = "Interleaves Input 1 and Input 2 fairly onto a single stream." if nerdy else "Zips Lane 1 and Lane 2 smoothly onto one belt."
			"BUFFER":
				info_lbl.text = "32-item FIFO Accumulator Vault for smoothing bursts." if nerdy else "Holds up to 32 numbers to smooth out rushes."
			"DUPLICATOR":
				info_lbl.text = "Clones each incoming value identically to both outputs." if nerdy else "Copies each arriving number onto two identical belts."
		info_lbl.add_theme_font_size_override("font_size", 12)
		info_lbl.add_theme_color_override("font_color", COLOR_MUTED)
		info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_body_box.add_child(info_lbl)


func _get_formula_tab_mode(fm: FormulaMachine) -> String:
	var bid := fm.building_id
	if _formula_tab_by_bid.has(bid):
		return str(_formula_tab_by_bid[bid])
	var def_mode := "cards"
	if fm.tier == 2:
		def_mode = "blocks"
	elif fm.tier >= 3:
		def_mode = "type"
	_formula_tab_by_bid[bid] = def_mode
	return def_mode


func _get_easy_card_state(fm: FormulaMachine) -> Dictionary:
	var bid := fm.building_id
	if not _easy_card_state_by_bid.has(bid):
		_easy_card_state_by_bid[bid] = {"card": 0, "k": 2, "b": 1}
	return _easy_card_state_by_bid[bid] as Dictionary


func _apply_easy_card_expression(fm: FormulaMachine) -> void:
	var st := _get_easy_card_state(fm)
	var idx: int = int(st.get("card", 0))
	var k: int = int(st.get("k", 2))
	var b: int = int(st.get("b", 1))
	var expr := "a + b"
	var pretty := "A + B"
	match idx:
		0:
			if b == 0:
				expr = "%d * a" % k
				pretty = "%d × A" % k
			elif b > 0:
				expr = "%d * a + %d" % [k, b]
				pretty = "%d × A + %d" % [k, b]
			else:
				expr = "%d * a - %d" % [k, -b]
				pretty = "%d × A − %d" % [k, -b]
		1:
			expr = "a + b"
			pretty = "A + B"
		2:
			expr = "(a + b) / 2"
			pretty = "(A + B) ÷ 2"
		3:
			if b == 0:
				expr = "a * a"
				pretty = "A²"
			elif b > 0:
				expr = "a * a + %d" % b
				pretty = "A² + %d" % b
			else:
				expr = "a * a - %d" % (-b)
				pretty = "A² − %d" % (-b)
	fm.compile_expression(expr)
	if is_instance_valid(_formula_cards_preview):
		_formula_cards_preview.text = "Active Card: %s   (%s)" % [pretty, expr]
	_update_formula_feedback(fm)


func _build_formula_editor(fm: FormulaMachine) -> void:
	var nerdy := _is_nerdy_mode()
	var roman: String = str(["", "I", "II", "III"][clampi(fm.tier, 1, 3)])
	if nerdy:
		_body_box.add_child(_add_section_label("FORMULA SYNTHESIZER · TIER %s" % roman, COLOR_AMETHYST))
	else:
		_body_box.add_child(_add_section_label("RECIPE BOX · TIER %d" % clampi(fm.tier, 1, 3), COLOR_AMETHYST))

	# 3-Step Friendly Ramp Mode Toggle Bar: Easy Cards | Snap Blocks | Type
	var active_tab := _get_formula_tab_mode(fm)
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 4)
	_body_box.add_child(tab_row)

	var tabs := [
		["cards", "Easy Cards"],
		["blocks", "Snap Blocks"],
		["type", "Type"],
	]
	for t in tabs:
		var t_key: String = str(t[0])
		var t_lbl: String = str(t[1])
		var btn := Button.new()
		btn.text = t_lbl
		btn.custom_minimum_size = Vector2(0, 26)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 11)
		btn.focus_mode = Control.FOCUS_NONE
		_style_btn(btn, active_tab == t_key, COLOR_AMETHYST)
		btn.pressed.connect(func():
			_formula_tab_by_bid[fm.building_id] = t_key
			_rebuild_for_building()
		)
		tab_row.add_child(btn)

	if active_tab == "cards":
		_build_formula_easy_cards_panel(fm)
	elif active_tab == "blocks":
		_build_formula_snap_blocks_panel(fm)
	else:
		_build_formula_type_panel(fm)

	# Shared Complexity / Recipe Size meter card (pad 6)
	var meter_card := PanelContainer.new()
	meter_card.add_theme_stylebox_override("panel", _make_style(COLOR_RECESSED, COLOR_BORDER_SUBTLE, 6, 1, 6))
	_body_box.add_child(meter_card)

	var meter_vbox := VBoxContainer.new()
	meter_vbox.add_theme_constant_override("separation", 4)
	meter_card.add_child(meter_vbox)

	_formula_status_label = Label.new()
	_formula_status_label.add_theme_font_size_override("font_size", 11)
	_formula_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	meter_vbox.add_child(_formula_status_label)

	_formula_complexity_bar = ProgressBar.new()
	_formula_complexity_bar.custom_minimum_size = Vector2(0, 5)
	_formula_complexity_bar.show_percentage = false
	var cbg := StyleBoxFlat.new()
	cbg.bg_color = Color(0.08, 0.12, 0.20, 1.0)
	cbg.set_corner_radius_all(3)
	_formula_complexity_bar.add_theme_stylebox_override("background", cbg)
	_formula_bar_fill = StyleBoxFlat.new()
	_formula_bar_fill.set_corner_radius_all(3)
	_formula_bar_fill.bg_color = COLOR_AMETHYST
	_formula_complexity_bar.add_theme_stylebox_override("fill", _formula_bar_fill)
	meter_vbox.add_child(_formula_complexity_bar)

	# Shared Live Evaluation Preview Card (pad 6)
	var prev_panel := PanelContainer.new()
	var prev_sb := _make_style(COLOR_CARD, COLOR_AMETHYST, 6, 1, 6)
	prev_sb.border_width_left = 3
	prev_panel.add_theme_stylebox_override("panel", prev_sb)
	_body_box.add_child(prev_panel)

	_formula_preview_label = Label.new()
	_formula_preview_label.add_theme_font_size_override("font_size", 12)
	_formula_preview_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prev_panel.add_child(_formula_preview_label)

	# Error policy toggle
	var err_lbl := Label.new()
	err_lbl.text = "Domain Error Policy:" if nerdy else "When Stuck:"
	err_lbl.add_theme_font_size_override("font_size", 10)
	err_lbl.add_theme_color_override("font_color", COLOR_MUTED)
	_body_box.add_child(err_lbl)

	var pol_row := HBoxContainer.new()
	pol_row.add_theme_constant_override("separation", 5)
	_body_box.add_child(pol_row)

	var emit_btn := Button.new()
	emit_btn.text = "Emit ERR" if nerdy else "Pop as Scrap"
	emit_btn.custom_minimum_size = Vector2(0, 26)
	emit_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	emit_btn.add_theme_font_size_override("font_size", 11)
	emit_btn.focus_mode = Control.FOCUS_NONE
	_style_btn(emit_btn, fm.error_policy == FormulaMachine.POLICY_EMIT_ERROR, COLOR_AMBER)
	emit_btn.pressed.connect(func():
		fm.set_error_policy(FormulaMachine.POLICY_EMIT_ERROR)
		_rebuild_for_building()
	)
	pol_row.add_child(emit_btn)

	var halt_btn := Button.new()
	halt_btn.text = "Halt Engine" if nerdy else "Pause"
	halt_btn.custom_minimum_size = Vector2(0, 26)
	halt_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	halt_btn.add_theme_font_size_override("font_size", 11)
	halt_btn.focus_mode = Control.FOCUS_NONE
	_style_btn(halt_btn, fm.error_policy == FormulaMachine.POLICY_HALT, COLOR_RED)
	halt_btn.pressed.connect(func():
		fm.set_error_policy(FormulaMachine.POLICY_HALT)
		_rebuild_for_building()
	)
	pol_row.add_child(halt_btn)

	_formula_resume_btn = Button.new()
	_formula_resume_btn.text = "Clear Error Halt & Resume" if nerdy else "Clear Hiccup & Resume"
	_formula_resume_btn.focus_mode = Control.FOCUS_NONE
	_style_btn(_formula_resume_btn, true, COLOR_EMERALD)
	_formula_resume_btn.visible = fm._halted_on_error
	_formula_resume_btn.pressed.connect(func():
		fm.clear_halt()
		_update_live_telemetry()
	)
	_body_box.add_child(_formula_resume_btn)

	_update_formula_feedback(fm)


func _build_formula_easy_cards_panel(fm: FormulaMachine) -> void:
	var st := _get_easy_card_state(fm)
	var cur_idx: int = int(st.get("card", 0))
	var k_val: int = int(st.get("k", 2))
	var b_val: int = int(st.get("b", 1))

	var hint := Label.new()
	hint.text = "Pick a ready-made card & tap − / + (no typing needed!):"
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", COLOR_MUTED)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_box.add_child(hint)

	var cards_grid := GridContainer.new()
	cards_grid.columns = 2
	cards_grid.add_theme_constant_override("h_separation", 4)
	cards_grid.add_theme_constant_override("v_separation", 4)
	_body_box.add_child(cards_grid)

	var card_defs := [
		[0, "k × A + b", "Scale & Shift"],
		[1, "A + B", "Combine 2 Belts"],
		[2, "(A + B) ÷ 2", "Halfway Blend"],
		[3, "A² + b", "Square & Shift"],
	]
	for cd in card_defs:
		var cid: int = int(cd[0])
		var btn := Button.new()
		btn.text = "%s\n%s" % [str(cd[1]), str(cd[2])]
		btn.custom_minimum_size = Vector2(0, 40)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 11)
		btn.focus_mode = Control.FOCUS_NONE
		_style_btn(btn, cur_idx == cid, COLOR_GOLD if cur_idx == cid else COLOR_AMETHYST)
		btn.pressed.connect(func():
			st["card"] = cid
			_apply_easy_card_expression(fm)
			_rebuild_for_building()
		)
		cards_grid.add_child(btn)

	# Big clickable − / + steppers for k and b
	if cur_idx == 0:
		_body_box.add_child(_make_stepper_row("Multiplier  k", k_val, COLOR_GOLD, func(delta_v: int):
			st["k"] = clampi(int(st["k"]) + delta_v, -20, 20)
			_apply_easy_card_expression(fm)
			_rebuild_for_building()
		))
	if cur_idx == 0 or cur_idx == 3:
		_body_box.add_child(_make_stepper_row("Offset  b", b_val, COLOR_CYAN, func(delta_v: int):
			st["b"] = clampi(int(st["b"]) + delta_v, -50, 50)
			_apply_easy_card_expression(fm)
			_rebuild_for_building()
		))

	var card_prev := PanelContainer.new()
	card_prev.add_theme_stylebox_override("panel", _make_style(COLOR_RECESSED, COLOR_AMETHYST, 6, 1, 6))
	_body_box.add_child(card_prev)

	_formula_cards_preview = Label.new()
	_formula_cards_preview.text = "Current Recipe: %s" % fm.expression
	_formula_cards_preview.add_theme_font_size_override("font_size", 11)
	_formula_cards_preview.add_theme_color_override("font_color", COLOR_GOLD)
	_formula_cards_preview.clip_text = true
	card_prev.add_child(_formula_cards_preview)


func _build_formula_snap_blocks_panel(fm: FormulaMachine) -> void:
	var bid := fm.building_id
	if not _snap_tokens_by_bid.has(bid):
		var init_tokens: Array[String] = []
		var trimmed := fm.expression.strip_edges()
		if not trimmed.is_empty():
			for part in trimmed.split(" ", false):
				init_tokens.append(part)
		_snap_tokens_by_bid[bid] = init_tokens

	var prev_card := PanelContainer.new()
	prev_card.add_theme_stylebox_override("panel", _make_style(COLOR_RECESSED, COLOR_AMETHYST, 6, 1, 6))
	_body_box.add_child(prev_card)

	_formula_blocks_preview = Label.new()
	_formula_blocks_preview.text = fm.expression if not fm.expression.strip_edges().is_empty() else "(tap blocks below to snap a recipe)"
	_formula_blocks_preview.add_theme_font_size_override("font_size", 13)
	_formula_blocks_preview.add_theme_color_override("font_color", COLOR_TEXT)
	_formula_blocks_preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prev_card.add_child(_formula_blocks_preview)

	var unlocked_ops: Array[StringName] = []
	if research_manager != null:
		unlocked_ops = research_manager.get_unlocked_formula_ops()
	var sandbox := research_manager == null or research_manager.sandbox_unlocked

	# Belt input blocks row
	var belt_row := HBoxContainer.new()
	belt_row.add_theme_constant_override("separation", 4)
	_body_box.add_child(belt_row)
	var v_names := ["a", "b", "c", "d"]
	var v_labels := ["Belt A", "Belt B", "Belt C", "Belt D"]
	for i in range(fm.max_vars):
		var tok: String = v_names[i]
		var chip := Button.new()
		chip.text = v_labels[i]
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.custom_minimum_size = Vector2(0, 30)
		chip.add_theme_font_size_override("font_size", 11)
		chip.focus_mode = Control.FOCUS_NONE
		_style_btn(chip, true, COLOR_MINT)
		chip.pressed.connect(_append_snap_token.bind(fm, tok))
		belt_row.add_child(chip)

	# Operator & function snap chips
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	_body_box.add_child(grid)

	var block_defs := [
		["+", "+", &"+", COLOR_CYAN],
		["−", "-", &"-", COLOR_CYAN],
		["×", "*", &"*", COLOR_CYAN],
		["÷", "/", &"/", COLOR_CYAN],
		["(", "(", &"", COLOR_HIGHLIGHT],
		[")", ")", &"", COLOR_HIGHLIGHT],
		["Boost ^", "^", &"^", COLOR_AMETHYST],
		["Un-Square √", "sqrt(", &"sqrt", COLOR_AMETHYST],
		["Wave sin", "sin(", &"sin", COLOR_AMETHYST],
		["Shrink log", "log(", &"log", COLOR_AMETHYST],
		["If/Else", "if(", &"if", COLOR_AMETHYST],
		["Comma ,", ",", &"", COLOR_HIGHLIGHT],
		["1", "1", &"", COLOR_GOLD],
		["2", "2", &"", COLOR_GOLD],
		["3", "3", &"", COLOR_GOLD],
		["5", "5", &"", COLOR_GOLD],
	]
	for bd in block_defs:
		var lbl: String = str(bd[0])
		var tok: String = str(bd[1])
		var req_op: StringName = bd[2]
		var acc: Color = bd[3]
		var is_open := sandbox or req_op == &"" or unlocked_ops.is_empty() or (req_op in unlocked_ops)
		var chip := Button.new()
		chip.text = lbl
		chip.custom_minimum_size = Vector2(0, 26)
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.add_theme_font_size_override("font_size", 10)
		chip.disabled = not is_open
		chip.focus_mode = Control.FOCUS_NONE
		_style_btn(chip, false, acc)
		if is_open:
			chip.pressed.connect(_append_snap_token.bind(fm, tok))
		else:
			chip.tooltip_text = "Unlock more Recipe Blocks in Upgrades (T)"
		grid.add_child(chip)

	# Back & Clear controls
	var edit_row := HBoxContainer.new()
	edit_row.add_theme_constant_override("separation", 5)
	_body_box.add_child(edit_row)

	var back_btn := Button.new()
	back_btn.text = "Back"
	back_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	back_btn.custom_minimum_size = Vector2(0, 26)
	back_btn.add_theme_font_size_override("font_size", 11)
	back_btn.focus_mode = Control.FOCUS_NONE
	_style_btn(back_btn, false, COLOR_AMBER)
	back_btn.pressed.connect(_pop_snap_token.bind(fm))
	edit_row.add_child(back_btn)

	var clear_btn := Button.new()
	clear_btn.text = "Clear"
	clear_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clear_btn.custom_minimum_size = Vector2(0, 26)
	clear_btn.add_theme_font_size_override("font_size", 11)
	clear_btn.focus_mode = Control.FOCUS_NONE
	_style_btn(clear_btn, false, COLOR_RED)
	clear_btn.pressed.connect(_clear_snap_tokens.bind(fm))
	edit_row.add_child(clear_btn)


func _compose_snap_expression(tokens: Array) -> String:
	var out := ""
	for i in range(tokens.size()):
		var t: String = str(tokens[i])
		if i == 0:
			out = t
		elif t == ")" or t == ",":
			out += t
		elif out.ends_with("("):
			out += t
		elif out.ends_with(","):
			out += " " + t
		else:
			out += " " + t
	return out


func _append_snap_token(fm: FormulaMachine, tok: String) -> void:
	var bid := fm.building_id
	var toks: Array = _snap_tokens_by_bid.get(bid, [])
	toks.append(tok)
	_snap_tokens_by_bid[bid] = toks
	var expr := _compose_snap_expression(toks)
	fm.compile_expression(expr)
	if is_instance_valid(_formula_blocks_preview):
		_formula_blocks_preview.text = expr
	_update_formula_feedback(fm)


func _pop_snap_token(fm: FormulaMachine) -> void:
	var bid := fm.building_id
	var toks: Array = _snap_tokens_by_bid.get(bid, [])
	if not toks.is_empty():
		toks.pop_back()
	_snap_tokens_by_bid[bid] = toks
	var expr := _compose_snap_expression(toks)
	fm.compile_expression(expr)
	if is_instance_valid(_formula_blocks_preview):
		_formula_blocks_preview.text = expr if not expr.is_empty() else "(tap blocks below to snap a recipe)"
	_update_formula_feedback(fm)


func _clear_snap_tokens(fm: FormulaMachine) -> void:
	_snap_tokens_by_bid[fm.building_id] = []
	fm.compile_expression("")
	if is_instance_valid(_formula_blocks_preview):
		_formula_blocks_preview.text = "(tap blocks below to snap a recipe)"
	_update_formula_feedback(fm)


func _build_formula_type_panel(fm: FormulaMachine) -> void:
	# Preset recipe selector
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
		preset_opt.fit_to_longest_item = false
		preset_opt.clip_text = true
		preset_opt.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		preset_opt.add_item("— Pick Preset Recipe —", 0)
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
	_formula_edit.placeholder_text = "e.g. 2 * a + b"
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
		chip.custom_minimum_size = Vector2(0, 26)
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.add_theme_font_size_override("font_size", 11)
		chip.focus_mode = Control.FOCUS_NONE
		var chip_accent := COLOR_GOLD if (op_s == "pi" or op_s == "e") else COLOR_AMETHYST
		_style_btn(chip, false, chip_accent)
		chip.pressed.connect(_insert_formula_snippet.bind(fm, snippet))
		ops_grid.add_child(chip)


func _build_stream_editor(sm: StreamMachine) -> void:
	var nerdy := _is_nerdy_mode()
	_body_box.add_child(_add_section_label("STREAM DYNAMICS" if nerdy else "FLOW & STREAM MODE", COLOR_CYAN))

	var mode_grid := GridContainer.new()
	mode_grid.columns = 2
	mode_grid.add_theme_constant_override("h_separation", 5)
	mode_grid.add_theme_constant_override("v_separation", 5)
	_body_box.add_child(mode_grid)

	var modes := [
		["delta", "Speed Sensor", "Derivative (Δx)"],
		["integral", "Flow Tank", "Integral (Σx)"],
		["mean", "Rolling Mean", "Rolling Mean (μ)"],
		["max", "Rolling Max", "Rolling Max"],
		["min", "Rolling Min", "Rolling Min"],
		["memory", "Memory Step", "Delay (z⁻¹)"],
	]
	for entry in modes:
		var key: String = str(entry[0])
		var lbl: String = str(entry[2]) if nerdy else str(entry[1])
		var btn := Button.new()
		btn.text = lbl
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 30)
		btn.add_theme_font_size_override("font_size", 11)
		btn.focus_mode = Control.FOCUS_NONE
		_style_btn(btn, sm.stream_mode == key, COLOR_CYAN)
		btn.pressed.connect(func():
			sm.set_stream_mode(key)
			_rebuild_for_building()
		)
		mode_grid.add_child(btn)

	if sm.stream_mode in ["mean", "min", "max"]:
		_body_box.add_child(_make_stepper_row("Window Size", sm.window, COLOR_MINT, func(delta_v: int):
			sm.set_window(sm.window + delta_v)
			_rebuild_for_building()
		))
	elif sm.stream_mode == "memory":
		_body_box.add_child(_make_stepper_row("Start Seed", sm.seed_value, COLOR_GOLD, func(delta_v: int):
			sm.set_seed_value(sm.seed_value + delta_v)
			_rebuild_for_building()
		))

	var reset_btn := Button.new()
	reset_btn.text = "Reset State" if nerdy else "Reset Tank"
	reset_btn.custom_minimum_size = Vector2(0, 32)
	reset_btn.focus_mode = Control.FOCUS_NONE
	_style_btn(reset_btn, false, COLOR_AMBER)
	reset_btn.pressed.connect(func():
		sm.reset_state()
		_update_live_telemetry()
	)
	_body_box.add_child(reset_btn)

	_stream_last_label = Label.new()
	_stream_last_label.add_theme_font_size_override("font_size", 12)
	_stream_last_label.add_theme_color_override("font_color", COLOR_CYAN)
	_body_box.add_child(_stream_last_label)


func _build_blender_editor(mb: MatrixBlenderMachine) -> void:
	var nerdy := _is_nerdy_mode()
	if mb.blender_mode == MatrixBlenderMachine.MODE_MATRIX:
		_body_box.add_child(_add_section_label("2×2 MATRIX TRANSFORM" if nerdy else "2-BELT MIX KNOBS", COLOR_AMETHYST))

		var eq_card := PanelContainer.new()
		eq_card.add_theme_stylebox_override("panel", _make_style(COLOR_RECESSED, COLOR_AMETHYST, 7, 1, 7))
		var eq_lbl := Label.new()
		eq_lbl.text = "U = %d·X + %d·Y\nV = %d·X + %d·Y" % [mb.m00, mb.m01, mb.m10, mb.m11]
		eq_lbl.add_theme_font_size_override("font_size", 12)
		eq_lbl.add_theme_color_override("font_color", COLOR_GOLD)
		eq_card.add_child(eq_lbl)
		_body_box.add_child(eq_card)

		var knob_grid := GridContainer.new()
		knob_grid.columns = 2
		knob_grid.add_theme_constant_override("h_separation", 6)
		knob_grid.add_theme_constant_override("v_separation", 6)
		_body_box.add_child(knob_grid)

		knob_grid.add_child(_make_compact_knob("a", mb.m00, COLOR_CYAN, func(dv: int):
			mb.set_matrix(mb.m00 + dv, mb.m01, mb.m10, mb.m11)
			_rebuild_for_building()
		))
		knob_grid.add_child(_make_compact_knob("b", mb.m01, COLOR_CYAN, func(dv: int):
			mb.set_matrix(mb.m00, mb.m01 + dv, mb.m10, mb.m11)
			_rebuild_for_building()
		))
		knob_grid.add_child(_make_compact_knob("c", mb.m10, COLOR_MINT, func(dv: int):
			mb.set_matrix(mb.m00, mb.m01, mb.m10 + dv, mb.m11)
			_rebuild_for_building()
		))
		knob_grid.add_child(_make_compact_knob("d", mb.m11, COLOR_MINT, func(dv: int):
			mb.set_matrix(mb.m00, mb.m01, mb.m10, mb.m11 + dv)
			_rebuild_for_building()
		))

		var preset_lbl := Label.new()
		preset_lbl.text = "Quick Mix Presets:"
		preset_lbl.add_theme_font_size_override("font_size", 11)
		preset_lbl.add_theme_color_override("font_color", COLOR_MUTED)
		_body_box.add_child(preset_lbl)

		var p_grid := GridContainer.new()
		p_grid.columns = 2
		p_grid.add_theme_constant_override("h_separation", 5)
		p_grid.add_theme_constant_override("v_separation", 5)
		_body_box.add_child(p_grid)

		var presets := [
			["swap", "Swap"],
			["rotate90", "Rotate 90°"],
			["scale2", "Scale 2×"],
			["shear", "Shear"],
		]
		for pr in presets:
			var p_key: String = str(pr[0])
			var btn := Button.new()
			btn.text = str(pr[1])
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.add_theme_font_size_override("font_size", 11)
			btn.focus_mode = Control.FOCUS_NONE
			_style_btn(btn, false, COLOR_AMETHYST)
			btn.pressed.connect(func():
				mb.apply_preset(p_key)
				_rebuild_for_building()
			)
			p_grid.add_child(btn)
	else:
		_body_box.add_child(_add_section_label("MODULAR EXPONENT (aᵇ mod m)" if nerdy else "VAULT LOCK SCRAMBLER", COLOR_GOLD))

		var eq_card := PanelContainer.new()
		eq_card.add_theme_stylebox_override("panel", _make_style(COLOR_RECESSED, COLOR_GOLD, 7, 1, 7))
		var eq_lbl := Label.new()
		eq_lbl.text = "Out = (A ^ B) mod %d" % mb.modulus
		eq_lbl.add_theme_font_size_override("font_size", 13)
		eq_lbl.add_theme_color_override("font_color", COLOR_GOLD)
		eq_card.add_child(eq_lbl)
		_body_box.add_child(eq_card)

		_body_box.add_child(_make_stepper_row("Lock Size (mod m)", mb.modulus, COLOR_GOLD, func(dv: int):
			mb.set_modulus(mb.modulus + dv)
			_rebuild_for_building()
		))

		var q_row := HBoxContainer.new()
		q_row.add_theme_constant_override("separation", 4)
		_body_box.add_child(q_row)
		for m_preset in [7, 13, 17, 23, 97]:
			var mv_int: int = int(m_preset)
			var btn := Button.new()
			btn.text = str(mv_int)
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.add_theme_font_size_override("font_size", 11)
			btn.focus_mode = Control.FOCUS_NONE
			_style_btn(btn, mb.modulus == mv_int, COLOR_GOLD)
			btn.pressed.connect(func():
				mb.set_modulus(mv_int)
				_rebuild_for_building()
			)
			q_row.add_child(btn)

	_blender_last_label = Label.new()
	_blender_last_label.add_theme_font_size_override("font_size", 12)
	_blender_last_label.add_theme_color_override("font_color", COLOR_AMETHYST)
	_body_box.add_child(_blender_last_label)


func _make_stepper_row(label_text: String, cur_val: int, accent: Color, on_delta: Callable) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _make_style_hv(COLOR_CARD, COLOR_BORDER, 6, 1, 6, 4))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(row)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", COLOR_TEXT)
	row.add_child(lbl)

	var minus_btn := Button.new()
	minus_btn.text = "−"
	minus_btn.custom_minimum_size = Vector2(30, 24)
	minus_btn.add_theme_font_size_override("font_size", 13)
	minus_btn.focus_mode = Control.FOCUS_NONE
	_style_btn(minus_btn, false, accent)
	minus_btn.pressed.connect(func(): on_delta.call(-1))
	row.add_child(minus_btn)

	var val_lbl := Label.new()
	val_lbl.text = str(cur_val)
	val_lbl.custom_minimum_size = Vector2(32, 0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	val_lbl.add_theme_font_size_override("font_size", 12)
	val_lbl.add_theme_color_override("font_color", accent)
	row.add_child(val_lbl)

	var plus_btn := Button.new()
	plus_btn.text = "+"
	plus_btn.custom_minimum_size = Vector2(30, 24)
	plus_btn.add_theme_font_size_override("font_size", 13)
	plus_btn.focus_mode = Control.FOCUS_NONE
	_style_btn(plus_btn, false, accent)
	plus_btn.pressed.connect(func(): on_delta.call(1))
	row.add_child(plus_btn)

	return panel


func _make_compact_knob(knob_name: String, cur_val: int, accent: Color, on_delta: Callable) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _make_style(COLOR_CARD, COLOR_BORDER, 7, 1, 5))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	panel.add_child(row)

	var lbl := Label.new()
	lbl.text = "%s:" % knob_name
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", COLOR_MUTED)
	row.add_child(lbl)

	var minus_btn := Button.new()
	minus_btn.text = "−"
	minus_btn.custom_minimum_size = Vector2(26, 26)
	minus_btn.focus_mode = Control.FOCUS_NONE
	_style_btn(minus_btn, false, accent)
	minus_btn.pressed.connect(func(): on_delta.call(-1))
	row.add_child(minus_btn)

	var val_lbl := Label.new()
	val_lbl.text = str(cur_val)
	val_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	val_lbl.add_theme_font_size_override("font_size", 12)
	val_lbl.add_theme_color_override("font_color", accent)
	row.add_child(val_lbl)

	var plus_btn := Button.new()
	plus_btn.text = "+"
	plus_btn.custom_minimum_size = Vector2(26, 26)
	plus_btn.focus_mode = Control.FOCUS_NONE
	_style_btn(plus_btn, false, accent)
	plus_btn.pressed.connect(func(): on_delta.call(1))
	row.add_child(plus_btn)

	return panel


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

	var nerdy := _is_nerdy_mode()
	if prog == null or not prog.is_valid:
		var msg := prog.error_message if prog != null else "Invalid recipe"
		var col := prog.error_column if prog != null else -1
		var status_txt := ""
		if nerdy:
			status_txt = "Syntax Error (col %d): %s" % [col + 1, msg] if col >= 0 else "Syntax Error: %s" % msg
		else:
			status_txt = "Oops! Check recipe: %s" % msg
		if status_txt != _last_formula_status_text:
			_last_formula_status_text = status_txt
			_formula_status_label.text = status_txt
		if _last_formula_status_is_err != 1:
			_last_formula_status_is_err = 1
			_formula_status_label.add_theme_color_override("font_color", COLOR_RED)
		if is_instance_valid(_formula_caret_label):
			if col >= 0:
				var caret_txt := " ".repeat(mini(col, 32)) + "^ column %d" % (col + 1)
				if caret_txt != _last_formula_caret_text:
					_last_formula_caret_text = caret_txt
					_formula_caret_label.text = caret_txt
				if not _formula_caret_label.visible:
					_formula_caret_label.visible = true
			elif _formula_caret_label.visible:
				_formula_caret_label.visible = false
		if is_instance_valid(_formula_complexity_bar):
			var max_v := float(maxi(1, eff_cap))
			if not is_equal_approx(_formula_complexity_bar.max_value, max_v):
				_formula_complexity_bar.max_value = max_v
			if not is_equal_approx(_formula_complexity_bar.value, 0.0):
				_formula_complexity_bar.value = 0.0
	else:
		var port_names: Array[String] = []
		var labels := ["a", "b", "c", "d"] if nerdy else ["A", "B", "C", "D"]
		for i in range(4):
			if (prog.used_vars_mask & (1 << i)) != 0:
				port_names.append(labels[i])
		var ports_str := ",".join(port_names) if not port_names.is_empty() else "const"
		var status_txt := ""
		if nerdy:
			status_txt = "Complexity %d / %d  ·  Cycle %dt  ·  Ports: %s" % [
				prog.complexity, eff_cap, fm.get_effective_cycle_ticks(), ports_str
			]
		else:
			status_txt = "Recipe Size (%d/%d slots)  ·  Belts: %s" % [
				prog.complexity, eff_cap, ports_str
			]
		if status_txt != _last_formula_status_text:
			_last_formula_status_text = status_txt
			_formula_status_label.text = status_txt
		if _last_formula_status_is_err != 0:
			_last_formula_status_is_err = 0
			_formula_status_label.add_theme_color_override("font_color", COLOR_EMERALD)
		if is_instance_valid(_formula_caret_label) and _formula_caret_label.visible:
			_formula_caret_label.visible = false
		if is_instance_valid(_formula_complexity_bar):
			var max_v := float(maxi(1, eff_cap))
			var cur_v := float(mini(prog.complexity, eff_cap))
			if not is_equal_approx(_formula_complexity_bar.max_value, max_v):
				_formula_complexity_bar.max_value = max_v
			if not is_equal_approx(_formula_complexity_bar.value, cur_v):
				_formula_complexity_bar.value = cur_v
			var ratio := float(prog.complexity) / float(maxi(1, eff_cap))
			var bar_col := COLOR_AMBER if ratio > 0.85 else COLOR_AMETHYST
			if bar_col != _last_formula_bar_col:
				_last_formula_bar_col = bar_col
				if _formula_bar_fill != null:
					_formula_bar_fill.bg_color = bar_col

	if is_instance_valid(_formula_preview_label):
		var prev: Dictionary = fm.get_live_preview()
		if bool(prev.get("valid", false)):
			var tag := "LIVE BUFFER" if bool(prev.get("using_buffered", false)) else "SAMPLE"
			var inp := str(prev.get("inputs_text", ""))
			var res := str(prev.get("result_text", ""))
			var lhs := inp if not inp.is_empty() else "const"
			var prev_txt := "%s:  %s  ->  %s" % [tag, lhs, res]
			var prev_state := 2 if bool(prev.get("is_error", false)) else 1
			if prev_txt != _last_formula_preview_text:
				_last_formula_preview_text = prev_txt
				_formula_preview_label.text = prev_txt
			if prev_state != _last_formula_preview_state:
				_last_formula_preview_state = prev_state
				_formula_preview_label.add_theme_color_override("font_color", COLOR_RED if prev_state == 2 else COLOR_GOLD)
		else:
			var prev_txt := "Live evaluation unavailable"
			if prev_txt != _last_formula_preview_text:
				_last_formula_preview_text = prev_txt
				_formula_preview_label.text = prev_txt
			if _last_formula_preview_state != 0:
				_last_formula_preview_state = 0
				_formula_preview_label.add_theme_color_override("font_color", COLOR_MUTED)

	if is_instance_valid(_formula_resume_btn) and _formula_resume_btn.visible != fm._halted_on_error:
		_formula_resume_btn.visible = fm._halted_on_error


func _build_core_inspector(_core: CoreBuilding) -> void:
	var nerdy := _is_nerdy_mode()
	_body_box.add_child(_add_section_label("ORIGIN NEXUS ARCHIVE" if nerdy else "DELIVERY HUB LEDGER", COLOR_GOLD))

	_core_summary_label = Label.new()
	_core_summary_label.add_theme_font_size_override("font_size", 12)
	_core_summary_label.add_theme_color_override("font_color", COLOR_GOLD)
	_body_box.add_child(_core_summary_label)

	var inv_hdr := Label.new()
	inv_hdr.text = "TOP PROVED QUANTITIES (MAX 12)" if nerdy else "TOP SHIPPED NUMBERS (MAX 12)"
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
	if nerdy:
		tips.text = "Proof Valuation Ledger:\n- Primes yield 1.5x · Rationals 1.35x · Squares 1.25x\n- Higher formula complexity multiplies Proof yield\n- Flooding 1 value triggers 60s market saturation\n- Delivering ERR pays +1 Proof Scrap Bin recycling"
	else:
		tips.text = "Workshop Payout Guide:\n- Unbreakables pay 1.5x · Exact Slices 1.35x · Squares 1.25x\n- Multi-step contraptions earn bigger Coin bonuses\n- Even off-order numbers still pay Coins!\n- Fizzle Scrap pays +1 Coin at the Scrap Bin!"
	tips.add_theme_font_size_override("font_size", 11)
	tips.add_theme_color_override("font_color", COLOR_MUTED)
	tips.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_box.add_child(tips)


func _update_live_telemetry() -> void:
	if selected_building == null or not is_instance_valid(selected_building):
		return

	var nerdy := _is_nerdy_mode()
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
			st_text = "STARVED"
		BuildingBase.Status.BLOCKED:
			st_col = COLOR_ORANGE
			st_text = "BLOCKED"
		BuildingBase.Status.ERROR:
			st_col = COLOR_RED
			st_text = "ERROR"

	var status_key := "%d:%s" % [st, st_text]
	if status_key != _last_status_key:
		_last_status_key = status_key
		_status_label.text = st_text
		_status_label.add_theme_color_override("font_color", st_col)
		if _status_pill_style != null:
			_status_pill_style.bg_color = st_col.darkened(0.76)
			_status_pill_style.border_color = st_col

	var status_msg := str(info.get("status_message", ""))
	if status_msg != _last_status_msg:
		_last_status_msg = status_msg
		_status_msg_label.text = status_msg

	var cu_draw := float(info.get("compute_draw", 0.0))
	var cu_bonus := float(info.get("compute_bonus", 0.0))
	var p_unit := "Flux" if nerdy else "Power"
	var flux_str := "+%.0f %s" % [cu_bonus, p_unit] if cu_bonus > 0.0 else ("%s %.1f" % [p_unit, cu_draw])
	var in_str := "In %.1f/s" % float(info.get("items_in_s", 0.0))
	var out_str := "Out %.1f/s" % float(info.get("items_out_s", 0.0))
	if in_str != _last_in_stat:
		_last_in_stat = in_str
		_in_stat_label.text = in_str
	if out_str != _last_out_stat:
		_last_out_stat = out_str
		_out_stat_label.text = out_str
	if flux_str != _last_flux_stat:
		_last_flux_stat = flux_str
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
			var front_s := "  (%s)" % front if not front.is_empty() else ""
			var role_tag := "IN " if role.begins_with("IN") else "OUT"
			lines.append("%s %s: %d/%d%s" % [role_tag, lbl, int(p.get("buffered", 0)), int(p.get("max_buffer", 4)), front_s])
		var ports_txt := "\n".join(lines)
		if ports_txt != _last_ports_text:
			_last_ports_text = ports_txt
			_ports_summary_label.text = ports_txt

	if selected_building is FormulaMachine:
		_update_formula_feedback(selected_building as FormulaMachine)
	elif selected_building is SourceMachine and is_instance_valid(_source_last_label):
		var txt := "Last emitted: %s" % str(info.get("last_emitted", ""))
		if txt != _last_machine_detail_text:
			_last_machine_detail_text = txt
			_source_last_label.text = txt
	elif selected_building is OperatorMachine and is_instance_valid(_operator_last_label):
		var lr := str(info.get("last_result", ""))
		var txt := "Last output: %s" % (lr if not lr.is_empty() else "—")
		if txt != _last_machine_detail_text:
			_last_machine_detail_text = txt
			_operator_last_label.text = txt
	elif selected_building is StreamMachine and is_instance_valid(_stream_last_label):
		var sm := selected_building as StreamMachine
		var lr := sm.last_result_str
		var txt := "Last output: %s" % (lr if not lr.is_empty() else "—")
		if txt != _last_machine_detail_text:
			_last_machine_detail_text = txt
			_stream_last_label.text = txt
	elif selected_building is MatrixBlenderMachine and is_instance_valid(_blender_last_label):
		var mb := selected_building as MatrixBlenderMachine
		var lr := mb.last_result_str
		var txt := "Last output: %s" % (lr if not lr.is_empty() else "—")
		if txt != _last_machine_detail_text:
			_last_machine_detail_text = txt
			_blender_last_label.text = txt
	elif selected_building is TurretMachine and is_instance_valid(_turret_stats_label):
		var tm := selected_building as TurretMachine
		var txt := "Defense Mode: %s\nAmmo: %d\nPower Buff: +%.1f\nSpeed Buff: +%.2fs\nRange: %.0f px" % [
			"ACTIVE" if tm.defense_mode_enabled else "STANDBY",
			tm.ammo, tm.damage_buff, tm.fire_rate_buff, tm.attack_range
		]
		if txt != _last_machine_detail_text:
			_last_machine_detail_text = txt
			_turret_stats_label.text = txt
	elif selected_building is CoreBuilding and is_instance_valid(_core_summary_label):
		var core := selected_building as CoreBuilding
		var cred := economy_manager.credits if economy_manager != null else 0.0
		var txt := ("Delivered: %d  ·  %.1f Proofs" % [core.total_delivered, cred]) if nerdy else ("Shipped: %d  ·  %.1f Coins" % [core.total_delivered, cred])
		if txt != _last_machine_detail_text:
			_last_machine_detail_text = txt
			_core_summary_label.text = txt
		_refresh_core_inventory(core)


func _refresh_core_inventory(core: CoreBuilding) -> void:
	if not is_instance_valid(_core_inventory_box):
		return

	var inv: Dictionary = economy_manager.core_inventory if economy_manager != null else core.local_inventory
	if inv.is_empty():
		if _last_core_inv_sig == "__empty__":
			return
		_last_core_inv_sig = "__empty__"
		for child in _core_inventory_box.get_children():
			child.queue_free()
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
	var sig_parts := PackedStringArray()
	for i in range(cap):
		sig_parts.append("%s=%d" % [str(pairs[i][0]), int(pairs[i][1])])
	var sig := "|".join(sig_parts)
	if sig == _last_core_inv_sig:
		return
	_last_core_inv_sig = sig

	for child in _core_inventory_box.get_children():
		child.queue_free()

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


func _make_style_hv(bg: Color, border: Color, radius: int, bw: int, pad_h: int, pad_v: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


func _style_line_edit(le: LineEdit, focus_accent: Color) -> void:
	var norm := _make_style(COLOR_RECESSED, COLOR_BORDER_SUBTLE, 6, 1, 6)
	var foc := _make_style(COLOR_RECESSED, focus_accent, 6, 2, 6)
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
	var hover_bg := active_bg.lightened(0.08) if active else COLOR_CARD_HOVER
	var border := accent if active else COLOR_BORDER
	btn.add_theme_stylebox_override("normal", _make_style_hv(bg, border, 7, 1, 6, 3))
	btn.add_theme_stylebox_override("hover", _make_style_hv(hover_bg, accent, 7, 1, 6, 3))
	btn.add_theme_stylebox_override("pressed", _make_style_hv(bg.darkened(0.15), accent, 7, 1, 6, 3))
	btn.add_theme_stylebox_override("disabled", _make_style_hv(Color(0.047, 0.071, 0.118, 0.75), Color(0.14, 0.18, 0.26, 0.5), 7, 1, 6, 3))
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


func _on_nerdy_mode_changed(_enabled: bool) -> void:
	if visible and selected_building != null and is_instance_valid(selected_building):
		_rebuild_for_building()
		_update_live_telemetry()


func _is_nerdy_mode() -> bool:
	if not is_inside_tree():
		return false
	var tree := get_tree()
	if tree != null and tree.root != null:
		var sm := tree.root.get_node_or_null("SaveManager")
		if sm != null and sm.get("nerdy_mode") != null:
			return bool(sm.get("nerdy_mode"))
	return false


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
