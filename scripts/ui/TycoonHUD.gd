class_name TycoonHUD
extends CanvasLayer

signal building_tool_selected(def_id: StringName)
signal wire_tool_selected(wire_kind: String, tier: int)
signal delete_tool_selected()
signal speed_selected(speed: float)
signal tech_tree_requested()
signal blueprint_copy_requested()
signal blueprint_paste_requested()
signal save_requested()
signal menu_requested()

# Canonical Mathematical Atelier Palette
const COLOR_BG := Color(0.055, 0.086, 0.149, 0.94) # #0E1626
const COLOR_CARD := Color(0.078, 0.122, 0.200, 0.96) # #141F33
const COLOR_CARD_HOVER := Color(0.110, 0.169, 0.275, 0.98) # #1C2B46
const COLOR_CARD_LOCKED := Color(0.047, 0.071, 0.118, 0.78) # #0C121E
const COLOR_RECESSED := Color(0.043, 0.067, 0.118, 0.95) # #0B111E
const COLOR_BORDER := Color(0.165, 0.231, 0.345, 0.92) # #2A3B58
const COLOR_HIGHLIGHT := Color(0.243, 0.337, 0.494, 0.90) # #3E567E

const COLOR_GOLD := Color(0.957, 0.725, 0.259, 1.0) # #F4B942 Axioms / Proofs
const COLOR_CYAN := Color(0.298, 0.788, 0.941, 1.0) # #4CC9F0 Algebra
const COLOR_MINT := Color(0.180, 0.769, 0.714, 1.0) # #2EC4B6 Streams
const COLOR_AMETHYST := Color(0.702, 0.533, 1.000, 1.0) # #B388FF Synthesizers
const COLOR_IVORY := Color(0.914, 0.847, 0.651, 1.0) # #E9D8A6 Foundations
const COLOR_EMERALD := Color(0.204, 0.827, 0.600, 1.0) # #34D399 Running / Success
const COLOR_AMBER := Color(0.984, 0.749, 0.141, 1.0) # #FBBF24 Warning / Starved
const COLOR_RED := Color(0.973, 0.443, 0.443, 1.0) # #F87171 Error / Dismantle
const COLOR_SENTINEL := Color(0.949, 0.373, 0.361, 1.0) # #F25F5C Defense
const COLOR_TEXT := Color(0.929, 0.949, 0.980, 1.0) # #EDF2FA
const COLOR_MUTED := Color(0.545, 0.608, 0.706, 1.0) # #8B9BB4

const BASE_CATEGORIES: Array[String] = ["Sources", "Operators", "Routing", "Formulas", "Utility", "Wires"]

const CATEGORY_DISPLAY: Dictionary = {
	"Sources": "Axioms",
	"Operators": "Algebra",
	"Routing": "Streams",
	"Formulas": "Synthesizers",
	"Utility": "Foundations",
	"Wires": "Conduits",
	"Defense": "Sentinels",
}

const CATEGORY_COLORS: Dictionary = {
	"Sources": COLOR_GOLD,
	"Operators": COLOR_CYAN,
	"Routing": COLOR_MINT,
	"Formulas": COLOR_AMETHYST,
	"Utility": COLOR_IVORY,
	"Wires": Color(0.220, 0.741, 0.973, 1.0), # #38BDF8
	"Defense": COLOR_SENTINEL,
}

const MACHINE_EMBLEMS: Dictionary = {
	"core": "◈",
	"mine_1": "◈",
	"seq_generator": "ℕ",
	"adder": "+",
	"subtractor": "−",
	"negator": "±",
	"multiplier": "×",
	"divider": "÷",
	"modulo": "%",
	"power_op": "aᵇ",
	"root_op": "√",
	"gcd_op": "gcd",
	"splitter": "⑂",
	"merger": "⑃",
	"filter": "ℙ",
	"buffer": "▤",
	"duplicator": "⧉",
	"formula_mk1": "f₁",
	"formula_mk2": "f₂",
	"formula_mk3": "f₃",
	"compute_gen": "Φ",
	"turret": "◎",
}

var economy_manager: EconomyManager = null
var research_manager: ResearchManager = null
var game_mode: String = "tycoon"
var defense_mode_enabled: bool = false

var active_category: String = "Sources"
var active_tool_key: String = "" # "b:<def_id>", "w:<kind>:<tier>", "delete", or ""
var current_speed: float = 1.0

var _contracts_collapsed: bool = false
var _tray_collapsed: bool = false
var _contracts_dirty: bool = true
var _ui_built: bool = false
var _connected_events: bool = false

# UI refs
var _root: Control
var _mode_panel: PanelContainer
var _mode_badge: Label
var _credits_label: Label
var _compute_label: Label
var _compute_bar: ProgressBar
var _eff_pill: PanelContainer
var _eff_badge: Label
var _speed_buttons: Dictionary = {} # float -> Button
var _research_btn: Button
var _research_label: Label
var _research_bar: ProgressBar
var _bp_copy_btn: Button
var _bp_paste_btn: Button

var _contract_panel: PanelContainer
var _contract_body: VBoxContainer
var _contract_toggle_btn: Button
var _contract_list: VBoxContainer
var _contract_header_label: Label

var _tray_panel: PanelContainer
var _tray_tabs_row: HBoxContainer
var _tray_cards_scroll: ScrollContainer
var _tray_cards_row: HBoxContainer
var _tray_collapse_btn: Button
var _demolish_quick_btn: Button
var _tab_buttons: Dictionary = {} # String -> Button
var _tool_cards: Dictionary = {} # String -> Button

var _toast_stack: VBoxContainer
var _refresh_timer: float = 0.0


func _ready() -> void:
	layer = 10
	_build_ui()


func setup(p_economy: EconomyManager, p_research: ResearchManager, p_mode: String = "tycoon", p_defense_mode: bool = false) -> void:
	economy_manager = p_economy
	research_manager = p_research
	game_mode = p_mode
	defense_mode_enabled = p_defense_mode

	if not _ui_built:
		_build_ui()

	_connect_signals()
	_refresh_mode_badge()
	_rebuild_category_tabs()
	_rebuild_tray_cards()
	refresh_all()


func _process(delta: float) -> void:
	_refresh_timer += delta
	if _refresh_timer >= 0.25:
		_refresh_timer = 0.0
		if _contracts_dirty:
			_contracts_dirty = false
			_refresh_contracts()
		_refresh_research_button()
		_refresh_compute()


func _build_ui() -> void:
	if _ui_built:
		return
	_ui_built = true

	_root = Control.new()
	_root.name = "HUDRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_build_top_bar()
	_build_contract_panel()
	_build_bottom_tray()
	_build_toast_stack()


func _make_panel_style(bg: Color = COLOR_BG, border: Color = COLOR_BORDER, radius: int = 10, border_w: int = 1, pad: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	return sb


func _style_button(btn: Button, active: bool = false, accent: Color = COLOR_CYAN, locked: bool = false) -> void:
	var active_bg := Color(
		lerpf(COLOR_CARD.r, accent.r, 0.22),
		lerpf(COLOR_CARD.g, accent.g, 0.22),
		lerpf(COLOR_CARD.b, accent.b, 0.22),
		0.98
	)
	var bg := COLOR_CARD_LOCKED if locked else (active_bg if active else COLOR_CARD)
	var border := Color(0.14, 0.18, 0.26, 0.65) if locked else (accent if active else COLOR_BORDER)
	var bw := 2 if active else 1

	var normal := _make_panel_style(bg, border, 8, bw, 6)
	var hover_bg := bg if locked else (active_bg.lightened(0.06) if active else COLOR_CARD_HOVER)
	var hover := _make_panel_style(hover_bg, border if locked else accent, 8, bw, 6)
	var pressed := _make_panel_style(bg.darkened(0.16), accent, 8, 2, 6)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", _make_panel_style(COLOR_CARD_LOCKED, Color(0.14, 0.18, 0.26, 0.5), 8, 1, 6))
	btn.add_theme_color_override("font_color", COLOR_MUTED if locked else COLOR_TEXT)
	btn.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))
	btn.add_theme_color_override("font_disabled_color", Color(0.38, 0.44, 0.54))


func _style_tool_card(btn: Button, active: bool, accent: Color, locked: bool) -> void:
	var active_bg := Color(
		lerpf(COLOR_CARD.r, accent.r, 0.20),
		lerpf(COLOR_CARD.g, accent.g, 0.20),
		lerpf(COLOR_CARD.b, accent.b, 0.20),
		0.98
	)
	var bg := COLOR_CARD_LOCKED if locked else (active_bg if active else COLOR_CARD)

	var normal := StyleBoxFlat.new()
	normal.bg_color = bg
	normal.border_color = Color(0.14, 0.18, 0.26, 0.65) if locked else (accent if active else COLOR_BORDER)
	normal.set_border_width_all(2 if active else 1)
	normal.border_width_top = 3 if not locked else 1
	normal.set_corner_radius_all(9)
	normal.content_margin_left = 8
	normal.content_margin_right = 8
	normal.content_margin_top = 6
	normal.content_margin_bottom = 6

	var hover := normal.duplicate() as StyleBoxFlat
	if not locked:
		hover.bg_color = active_bg.lightened(0.06) if active else COLOR_CARD_HOVER
		hover.border_color = accent
		hover.set_border_width_all(2)
		hover.border_width_top = 3

	var pressed := hover.duplicate() as StyleBoxFlat
	pressed.bg_color = bg.darkened(0.14)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)


func _build_top_bar() -> void:
	var bar := PanelContainer.new()
	bar.name = "TopBar"
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.custom_minimum_size = Vector2(0, 52)
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	var bar_sb := StyleBoxFlat.new()
	bar_sb.bg_color = COLOR_BG
	bar_sb.border_color = COLOR_BORDER
	bar_sb.border_width_bottom = 1
	bar_sb.border_width_top = 1
	bar_sb.content_margin_left = 12
	bar_sb.content_margin_right = 12
	bar_sb.content_margin_top = 7
	bar_sb.content_margin_bottom = 7
	bar.add_theme_stylebox_override("panel", bar_sb)
	_root.add_child(bar)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
	bar.add_child(hbox)

	# Atelier Mode Pill
	_mode_panel = PanelContainer.new()
	_mode_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.10, 0.16, 0.26, 0.96), COLOR_GOLD, 8, 1, 6))
	hbox.add_child(_mode_panel)
	_mode_badge = Label.new()
	_mode_badge.text = "ATELIER (TYCOON)"
	_mode_badge.add_theme_font_size_override("font_size", 12)
	_mode_badge.add_theme_color_override("font_color", COLOR_GOLD)
	_mode_panel.add_child(_mode_badge)

	# Proofs Currency Pill (◈ Proofs)
	var proof_panel := PanelContainer.new()
	proof_panel.add_theme_stylebox_override("panel", _make_panel_style(COLOR_RECESSED, Color(0.957, 0.725, 0.259, 0.45), 8, 1, 6))
	hbox.add_child(proof_panel)
	_credits_label = Label.new()
	_credits_label.text = "◈ 100.0"
	_credits_label.add_theme_font_size_override("font_size", 16)
	_credits_label.add_theme_color_override("font_color", COLOR_GOLD)
	_credits_label.custom_minimum_size = Vector2(88, 0)
	proof_panel.add_child(_credits_label)

	# Logic Flux Meter (Φ)
	var flux_panel := PanelContainer.new()
	flux_panel.add_theme_stylebox_override("panel", _make_panel_style(COLOR_RECESSED, COLOR_BORDER, 8, 1, 5))
	hbox.add_child(flux_panel)

	var cu_box := HBoxContainer.new()
	cu_box.add_theme_constant_override("separation", 7)
	flux_panel.add_child(cu_box)

	_compute_label = Label.new()
	_compute_label.text = "Φ 0 / 50"
	_compute_label.add_theme_font_size_override("font_size", 12)
	_compute_label.add_theme_color_override("font_color", COLOR_IVORY)
	cu_box.add_child(_compute_label)

	_compute_bar = ProgressBar.new()
	_compute_bar.custom_minimum_size = Vector2(78, 11)
	_compute_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_compute_bar.show_percentage = false
	_compute_bar.max_value = 50.0
	_compute_bar.value = 0.0
	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = Color(0.08, 0.12, 0.20, 1.0)
	bar_bg.set_corner_radius_all(4)
	_compute_bar.add_theme_stylebox_override("background", bar_bg)
	cu_box.add_child(_compute_bar)

	_eff_pill = PanelContainer.new()
	_eff_pill.add_theme_stylebox_override("panel", _make_panel_style(Color(0.07, 0.22, 0.17), COLOR_EMERALD, 6, 1, 3))
	cu_box.add_child(_eff_pill)

	_eff_badge = Label.new()
	_eff_badge.text = "100%"
	_eff_badge.add_theme_font_size_override("font_size", 11)
	_eff_badge.add_theme_color_override("font_color", COLOR_EMERALD)
	_eff_pill.add_child(_eff_badge)

	# Speed pills
	var spd_box := HBoxContainer.new()
	spd_box.add_theme_constant_override("separation", 4)
	hbox.add_child(spd_box)
	var speeds := [
		[0.0, "⏸"],
		[1.0, "1×"],
		[2.0, "2×"],
		[4.0, "4×"],
	]
	for entry in speeds:
		var spd: float = float(entry[0])
		var lbl: String = str(entry[1])
		var btn := Button.new()
		btn.text = lbl
		btn.custom_minimum_size = Vector2(38, 34)
		btn.add_theme_font_size_override("font_size", 13)
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(_on_speed_btn_pressed.bind(spd))
		spd_box.add_child(btn)
		_speed_buttons[spd] = btn
	_update_speed_buttons()

	# Luminous Codex [T] Button with embedded progress bar
	_research_btn = Button.new()
	_research_btn.text = ""
	_research_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_research_btn.custom_minimum_size = Vector2(180, 34)
	_research_btn.focus_mode = Control.FOCUS_NONE
	_style_button(_research_btn, false, COLOR_CYAN)
	_research_btn.pressed.connect(func(): tech_tree_requested.emit())
	hbox.add_child(_research_btn)

	var res_margin := MarginContainer.new()
	res_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	res_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	res_margin.add_theme_constant_override("margin_left", 10)
	res_margin.add_theme_constant_override("margin_right", 10)
	res_margin.add_theme_constant_override("margin_top", 4)
	res_margin.add_theme_constant_override("margin_bottom", 4)
	_research_btn.add_child(res_margin)

	var res_vbox := VBoxContainer.new()
	res_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	res_vbox.add_theme_constant_override("separation", 3)
	res_margin.add_child(res_vbox)

	_research_label = Label.new()
	_research_label.text = "★ Codex [T] · Select Theorem"
	_research_label.add_theme_font_size_override("font_size", 12)
	_research_label.add_theme_color_override("font_color", COLOR_TEXT)
	_research_label.clip_text = true
	_research_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	res_vbox.add_child(_research_label)

	_research_bar = ProgressBar.new()
	_research_bar.custom_minimum_size = Vector2(0, 4)
	_research_bar.show_percentage = false
	_research_bar.max_value = 1.0
	_research_bar.value = 0.0
	_research_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rbar_bg := StyleBoxFlat.new()
	rbar_bg.bg_color = Color(0.06, 0.09, 0.16, 0.9)
	rbar_bg.set_corner_radius_all(2)
	_research_bar.add_theme_stylebox_override("background", rbar_bg)
	var rbar_fill := StyleBoxFlat.new()
	rbar_fill.bg_color = COLOR_CYAN
	rbar_fill.set_corner_radius_all(2)
	_research_bar.add_theme_stylebox_override("fill", rbar_fill)
	res_vbox.add_child(_research_bar)

	# Blueprint Copy / Paste
	_bp_copy_btn = Button.new()
	_bp_copy_btn.text = "Copy"
	_bp_copy_btn.tooltip_text = "Copy selected machine blueprint (Ctrl+C)"
	_bp_copy_btn.custom_minimum_size = Vector2(54, 34)
	_bp_copy_btn.add_theme_font_size_override("font_size", 12)
	_bp_copy_btn.focus_mode = Control.FOCUS_NONE
	_style_button(_bp_copy_btn, false, COLOR_HIGHLIGHT)
	_bp_copy_btn.pressed.connect(func(): blueprint_copy_requested.emit())
	hbox.add_child(_bp_copy_btn)

	_bp_paste_btn = Button.new()
	_bp_paste_btn.text = "Paste"
	_bp_paste_btn.tooltip_text = "Paste copied blueprint (Ctrl+V)"
	_bp_paste_btn.custom_minimum_size = Vector2(58, 34)
	_bp_paste_btn.add_theme_font_size_override("font_size", 12)
	_bp_paste_btn.focus_mode = Control.FOCUS_NONE
	_bp_paste_btn.disabled = true
	_style_button(_bp_paste_btn, false, COLOR_GOLD)
	_bp_paste_btn.pressed.connect(func(): blueprint_paste_requested.emit())
	hbox.add_child(_bp_paste_btn)

	# Archive (Save) button
	var save_btn := Button.new()
	save_btn.text = "Archive"
	save_btn.tooltip_text = "Archive atelier to slot_1 (Ctrl+S)"
	save_btn.custom_minimum_size = Vector2(68, 34)
	save_btn.add_theme_font_size_override("font_size", 12)
	save_btn.focus_mode = Control.FOCUS_NONE
	_style_button(save_btn, false, COLOR_MINT)
	save_btn.pressed.connect(func(): save_requested.emit())
	hbox.add_child(save_btn)

	# Menu button
	var menu_btn := Button.new()
	menu_btn.text = "Menu"
	menu_btn.custom_minimum_size = Vector2(56, 34)
	menu_btn.add_theme_font_size_override("font_size", 12)
	menu_btn.focus_mode = Control.FOCUS_NONE
	_style_button(menu_btn, false, COLOR_HIGHLIGHT)
	menu_btn.pressed.connect(func(): menu_requested.emit())
	hbox.add_child(menu_btn)


func _build_contract_panel() -> void:
	_contract_panel = PanelContainer.new()
	_contract_panel.name = "ContractPanel"
	_contract_panel.anchor_left = 0.0
	_contract_panel.anchor_top = 0.0
	_contract_panel.anchor_right = 0.0
	_contract_panel.anchor_bottom = 0.0
	_contract_panel.offset_left = 12.0
	_contract_panel.offset_top = 66.0
	_contract_panel.offset_right = 296.0
	_contract_panel.offset_bottom = 416.0
	_contract_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var c_sb := _make_panel_style(COLOR_BG, COLOR_BORDER, 10, 1, 10)
	c_sb.border_width_top = 2
	_contract_panel.add_theme_stylebox_override("panel", c_sb)
	_root.add_child(_contract_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	_contract_panel.add_child(vbox)

	var hdr := HBoxContainer.new()
	vbox.add_child(hdr)

	_contract_header_label = Label.new()
	_contract_header_label.text = "COMMISSIONS"
	_contract_header_label.add_theme_font_size_override("font_size", 12)
	_contract_header_label.add_theme_color_override("font_color", COLOR_GOLD)
	_contract_header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(_contract_header_label)

	_contract_toggle_btn = Button.new()
	_contract_toggle_btn.text = "−"
	_contract_toggle_btn.custom_minimum_size = Vector2(26, 22)
	_contract_toggle_btn.focus_mode = Control.FOCUS_NONE
	_style_button(_contract_toggle_btn, false, COLOR_HIGHLIGHT)
	_contract_toggle_btn.pressed.connect(_toggle_contracts_collapsed)
	hdr.add_child(_contract_toggle_btn)

	_contract_body = VBoxContainer.new()
	_contract_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(_contract_body)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_contract_body.add_child(scroll)

	_contract_list = VBoxContainer.new()
	_contract_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_contract_list.add_theme_constant_override("separation", 7)
	scroll.add_child(_contract_list)


func _build_bottom_tray() -> void:
	_tray_panel = PanelContainer.new()
	_tray_panel.name = "BottomTray"
	_tray_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_tray_panel.offset_left = 10.0
	_tray_panel.offset_right = -10.0
	_tray_panel.offset_top = -142.0
	_tray_panel.offset_bottom = -8.0
	_tray_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var t_sb := _make_panel_style(COLOR_BG, COLOR_BORDER, 10, 1, 8)
	t_sb.border_width_top = 2
	_tray_panel.add_theme_stylebox_override("panel", t_sb)
	_root.add_child(_tray_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 7)
	_tray_panel.add_child(vbox)

	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 6)
	vbox.add_child(header_row)

	_tray_tabs_row = HBoxContainer.new()
	_tray_tabs_row.add_theme_constant_override("separation", 5)
	_tray_tabs_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_row.add_child(_tray_tabs_row)

	_demolish_quick_btn = Button.new()
	_demolish_quick_btn.text = "✕ Dismantle"
	_demolish_quick_btn.custom_minimum_size = Vector2(96, 28)
	_demolish_quick_btn.add_theme_font_size_override("font_size", 12)
	_demolish_quick_btn.focus_mode = Control.FOCUS_NONE
	_style_button(_demolish_quick_btn, false, COLOR_RED)
	_demolish_quick_btn.pressed.connect(func(): delete_tool_selected.emit())
	header_row.add_child(_demolish_quick_btn)

	_tray_collapse_btn = Button.new()
	_tray_collapse_btn.text = "▼"
	_tray_collapse_btn.custom_minimum_size = Vector2(30, 28)
	_tray_collapse_btn.focus_mode = Control.FOCUS_NONE
	_style_button(_tray_collapse_btn, false, COLOR_HIGHLIGHT)
	_tray_collapse_btn.pressed.connect(_toggle_tray_collapsed)
	header_row.add_child(_tray_collapse_btn)

	_tray_cards_scroll = ScrollContainer.new()
	_tray_cards_scroll.custom_minimum_size = Vector2(0, 88)
	_tray_cards_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(_tray_cards_scroll)

	_tray_cards_row = HBoxContainer.new()
	_tray_cards_row.add_theme_constant_override("separation", 8)
	_tray_cards_scroll.add_child(_tray_cards_row)


func _build_toast_stack() -> void:
	_toast_stack = VBoxContainer.new()
	_toast_stack.name = "ToastStack"
	_toast_stack.anchor_left = 0.5
	_toast_stack.anchor_right = 0.5
	_toast_stack.anchor_top = 0.0
	_toast_stack.anchor_bottom = 0.0
	_toast_stack.offset_left = -220.0
	_toast_stack.offset_right = 220.0
	_toast_stack.offset_top = 62.0
	_toast_stack.offset_bottom = 280.0
	_toast_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_stack.add_theme_constant_override("separation", 6)
	_root.add_child(_toast_stack)


func _connect_signals() -> void:
	if _connected_events:
		return
	_connected_events = true

	var events := _get_events()
	if events != null:
		events.credits_changed.connect(_on_credits_changed)
		events.compute_changed.connect(_on_compute_changed)
		events.contract_updated.connect(_on_contract_updated)
		events.contract_completed.connect(_on_contract_completed)
		events.research_progress_changed.connect(_on_research_progress_changed)
		events.tech_unlocked.connect(_on_tech_unlocked)
		events.game_speed_changed.connect(_on_game_speed_changed)
		events.defense_mode_changed.connect(_on_defense_mode_changed)
		events.notification_posted.connect(push_toast)

	if research_manager != null and not research_manager.active_tech_changed.is_connected(_on_active_tech_changed):
		research_manager.active_tech_changed.connect(_on_active_tech_changed)


func refresh_all() -> void:
	_refresh_mode_badge()
	_refresh_credits()
	_refresh_compute()
	_refresh_contracts()
	_refresh_research_button()
	_rebuild_tray_cards()
	_update_speed_buttons()


func set_active_tool(tool_key: String) -> void:
	active_tool_key = tool_key
	for k in _tool_cards.keys():
		var btn: Button = _tool_cards[k] as Button
		if is_instance_valid(btn):
			var is_locked := bool(btn.get_meta("locked", false))
			var accent: Color = btn.get_meta("accent", COLOR_CYAN)
			_style_tool_card(btn, k == active_tool_key, accent, is_locked)
	if is_instance_valid(_demolish_quick_btn):
		_style_button(_demolish_quick_btn, active_tool_key == "delete", COLOR_RED)


func set_blueprint_available(has_bp: bool, bp_label: String = "") -> void:
	if not is_instance_valid(_bp_paste_btn):
		return
	_bp_paste_btn.disabled = not has_bp
	_bp_paste_btn.text = "Paste" if not has_bp else ("Paste: %s" % bp_label.left(9))
	_style_button(_bp_paste_btn, has_bp, COLOR_GOLD)


func _refresh_mode_badge() -> void:
	if not is_instance_valid(_mode_badge):
		return
	if game_mode == "sandbox":
		_mode_badge.text = "FREE SANDBOX"
		_mode_badge.add_theme_color_override("font_color", COLOR_MINT)
		if is_instance_valid(_mode_panel):
			_mode_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.07, 0.19, 0.20, 0.96), COLOR_MINT, 8, 1, 6))
	else:
		_mode_badge.text = "ATELIER (TYCOON)"
		_mode_badge.add_theme_color_override("font_color", COLOR_GOLD)
		if is_instance_valid(_mode_panel):
			_mode_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.11, 0.16, 0.26, 0.96), COLOR_GOLD, 8, 1, 6))


func _refresh_credits() -> void:
	if economy_manager == null or not is_instance_valid(_credits_label):
		return
	if economy_manager.sandbox_free_mode:
		_credits_label.text = "◈ ∞ (%.0f)" % economy_manager.credits
	else:
		_credits_label.text = "◈ %.1f" % economy_manager.credits


func _refresh_compute() -> void:
	if economy_manager == null or not is_instance_valid(_compute_label):
		return
	var used: float = economy_manager.compute_used
	var cap: float = economy_manager.get_compute_capacity()
	var eff: float = economy_manager.get_compute_efficiency()
	_compute_label.text = "Φ %.0f / %.0f" % [used, cap]
	_compute_bar.max_value = maxf(1.0, cap)
	_compute_bar.value = minf(used, cap)
	_eff_badge.text = "%d%%" % int(round(eff * 100.0))

	var col := COLOR_EMERALD
	if eff < 0.7:
		col = COLOR_RED
	elif used > cap * 0.85:
		col = COLOR_AMBER

	var fill := StyleBoxFlat.new()
	fill.bg_color = col
	fill.set_corner_radius_all(4)
	_compute_bar.add_theme_stylebox_override("fill", fill)
	_eff_badge.add_theme_color_override("font_color", col)
	if is_instance_valid(_eff_pill):
		_eff_pill.add_theme_stylebox_override("panel", _make_panel_style(col.darkened(0.76), col, 6, 1, 3))


func _refresh_research_button() -> void:
	if not is_instance_valid(_research_btn) or not is_instance_valid(_research_label):
		return
	var rbar_fill := StyleBoxFlat.new()
	rbar_fill.set_corner_radius_all(2)

	if research_manager == null:
		_research_label.text = "★ Codex of Theorems [T]"
		_research_bar.value = 0.0
		return
	if research_manager.sandbox_unlocked:
		_research_label.text = "★ Codex [T] · All Theorems Proved"
		_research_bar.value = 1.0
		rbar_fill.bg_color = COLOR_MINT
		_research_bar.add_theme_stylebox_override("fill", rbar_fill)
		_style_button(_research_btn, false, COLOR_MINT)
		return

	var active_id: StringName = research_manager.active_tech_id
	if active_id == &"":
		_research_label.text = "★ Codex [T] · Select Theorem to Study"
		_research_bar.value = 0.0
		rbar_fill.bg_color = COLOR_GOLD
		_research_bar.add_theme_stylebox_override("fill", rbar_fill)
		_style_button(_research_btn, false, COLOR_GOLD)
		return

	var node: TechNode = research_manager.get_tech(active_id)
	if node == null:
		_research_label.text = "★ Codex [T]"
		_research_bar.value = 0.0
		return

	var can_done: bool = research_manager.can_complete_tech(active_id, economy_manager)
	if can_done:
		_research_label.text = "★ PROVE READY: %s (◈ %.0f) [T]" % [node.title, node.credit_cost]
		_research_bar.value = 1.0
		rbar_fill.bg_color = COLOR_EMERALD
		_research_bar.add_theme_stylebox_override("fill", rbar_fill)
		_style_button(_research_btn, true, COLOR_EMERALD)
		return

	var prog_parts: Array[String] = []
	var counts: Array[int] = research_manager.get_tech_progress(active_id)
	var sum_ratio := 0.0
	var req_count := node.number_requirements.size()
	for i in range(req_count):
		var req: Dictionary = node.number_requirements[i]
		var lbl := str(req.get("label", req.get("target", "#")))
		var need := maxi(1, int(req.get("count", 1)))
		var have := counts[i] if i < counts.size() else 0
		sum_ratio += clampf(float(have) / float(need), 0.0, 1.0)
		prog_parts.append("%s %d/%d" % [lbl, have, need])

	var ratio := (sum_ratio / float(req_count)) if req_count > 0 else 0.0
	var detail := ", ".join(prog_parts) if not prog_parts.is_empty() else "◈ %.0f" % node.credit_cost
	_research_label.text = "Codex [T] · %s (%s)" % [node.title, detail]
	_research_bar.value = ratio
	rbar_fill.bg_color = COLOR_CYAN
	_research_bar.add_theme_stylebox_override("fill", rbar_fill)
	_style_button(_research_btn, true, COLOR_CYAN)


func _refresh_contracts() -> void:
	if economy_manager == null or not is_instance_valid(_contract_list):
		return
	for child in _contract_list.get_children():
		child.queue_free()

	_contract_header_label.text = "COMMISSIONS  (%d proved)" % economy_manager.completed_contracts_count

	for c in economy_manager.active_contracts:
		if c == null:
			continue
		_contract_list.add_child(_create_contract_card(c, false))

	if not economy_manager.standing_orders.is_empty():
		var st_lbl := Label.new()
		st_lbl.text = "STANDING PROOFS"
		st_lbl.add_theme_font_size_override("font_size", 11)
		st_lbl.add_theme_color_override("font_color", COLOR_GOLD)
		_contract_list.add_child(st_lbl)
		for s in economy_manager.standing_orders:
			if s == null:
				continue
			_contract_list.add_child(_create_contract_card(s, true))


func _create_contract_card(c: ContractData, is_standing: bool) -> Control:
	var badge_text := "QUOTA"
	var accent := COLOR_CYAN
	if is_standing or c.kind == "standing":
		badge_text = "STANDING"
		accent = COLOR_GOLD
	elif c.kind == "rate":
		badge_text = "RATE"
		accent = COLOR_MINT
	elif c.kind == "predicate":
		badge_text = "THEOREM"
		accent = COLOR_AMETHYST

	var card := PanelContainer.new()
	var sb := _make_panel_style(COLOR_CARD, COLOR_BORDER, 8, 1, 8)
	sb.border_width_left = 3
	sb.border_color = accent
	card.add_theme_stylebox_override("panel", sb)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	card.add_child(vbox)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	vbox.add_child(top)

	var title := Label.new()
	title.text = c.title
	title.add_theme_font_size_override("font_size", 12)
	title.add_theme_color_override("font_color", COLOR_TEXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	top.add_child(title)

	var reward := Label.new()
	if is_standing:
		reward.text = "◈ %.0f/ea" % c.per_item_credits
		reward.add_theme_color_override("font_color", COLOR_GOLD)
	else:
		reward.text = "+◈ %.0f" % c.reward_credits
		reward.add_theme_color_override("font_color", COLOR_GOLD)
	reward.add_theme_font_size_override("font_size", 12)
	top.add_child(reward)

	var sub := HBoxContainer.new()
	sub.add_theme_constant_override("separation", 6)
	vbox.add_child(sub)

	var badge_pill := PanelContainer.new()
	badge_pill.add_theme_stylebox_override("panel", _make_panel_style(accent.darkened(0.76), accent, 5, 1, 3))
	sub.add_child(badge_pill)

	var kind_lbl := Label.new()
	kind_lbl.text = badge_text
	kind_lbl.add_theme_font_size_override("font_size", 9)
	kind_lbl.add_theme_color_override("font_color", accent)
	badge_pill.add_child(kind_lbl)

	var prog_lbl := Label.new()
	prog_lbl.text = c.get_progress_text()
	prog_lbl.add_theme_font_size_override("font_size", 11)
	prog_lbl.add_theme_color_override("font_color", COLOR_MUTED)
	prog_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	prog_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub.add_child(prog_lbl)

	if not is_standing:
		var pb := ProgressBar.new()
		pb.custom_minimum_size = Vector2(0, 6)
		pb.show_percentage = false
		pb.max_value = 1.0
		pb.value = c.get_progress_ratio()
		var pbg := StyleBoxFlat.new()
		pbg.bg_color = COLOR_RECESSED
		pbg.set_corner_radius_all(3)
		pb.add_theme_stylebox_override("background", pbg)
		var fill := StyleBoxFlat.new()
		fill.bg_color = accent
		fill.set_corner_radius_all(3)
		pb.add_theme_stylebox_override("fill", fill)
		vbox.add_child(pb)

	return card


func _get_category_display(cat: String) -> String:
	return str(CATEGORY_DISPLAY.get(cat, cat))


func _get_category_color(cat: String) -> Color:
	var col: Color = CATEGORY_COLORS.get(cat, COLOR_CYAN)
	return col


func _rebuild_category_tabs() -> void:
	if not is_instance_valid(_tray_tabs_row):
		return
	for child in _tray_tabs_row.get_children():
		child.queue_free()
	_tab_buttons.clear()

	var cats: Array[String] = BASE_CATEGORIES.duplicate()
	if defense_mode_enabled:
		cats.append("Defense")
	if not (active_category in cats):
		active_category = "Sources"

	for cat in cats:
		var btn := Button.new()
		btn.text = _get_category_display(cat)
		btn.custom_minimum_size = Vector2(88, 28)
		btn.add_theme_font_size_override("font_size", 12)
		btn.focus_mode = Control.FOCUS_NONE
		var cat_col := _get_category_color(cat)
		_style_button(btn, cat == active_category, cat_col)
		btn.pressed.connect(_on_category_selected.bind(cat))
		_tray_tabs_row.add_child(btn)
		_tab_buttons[cat] = btn


func _on_category_selected(cat: String) -> void:
	active_category = cat
	for k in _tab_buttons.keys():
		var btn: Button = _tab_buttons[k] as Button
		if is_instance_valid(btn):
			_style_button(btn, k == active_category, _get_category_color(String(k)))
	if _tray_collapsed:
		_toggle_tray_collapsed()
	_rebuild_tray_cards()


func _populate_tool_card(btn: Button, emblem: String, title: String, bottom_left: String, bottom_right: String, top_right: String, accent: Color, locked: bool) -> void:
	btn.text = ""
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 9)
	margin.add_theme_constant_override("margin_right", 9)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 6)
	btn.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 3)
	margin.add_child(vbox)

	var stripe := ColorRect.new()
	stripe.custom_minimum_size = Vector2(0, 2)
	stripe.color = Color(0.18, 0.22, 0.30, 0.55) if locked else Color(accent.r, accent.g, accent.b, 0.85)
	stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(stripe)

	var top_row := HBoxContainer.new()
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(top_row)

	var emb_lbl := Label.new()
	emb_lbl.text = emblem
	emb_lbl.add_theme_font_size_override("font_size", 18)
	emb_lbl.add_theme_color_override("font_color", COLOR_MUTED if locked else accent)
	emb_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	emb_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(emb_lbl)

	if not top_right.is_empty():
		var fp_lbl := Label.new()
		fp_lbl.text = top_right
		fp_lbl.add_theme_font_size_override("font_size", 10)
		fp_lbl.add_theme_color_override("font_color", COLOR_MUTED)
		fp_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_row.add_child(fp_lbl)

	var name_lbl := Label.new()
	name_lbl.text = title
	name_lbl.add_theme_font_size_override("font_size", 12)
	name_lbl.add_theme_color_override("font_color", COLOR_MUTED if locked else COLOR_TEXT)
	name_lbl.clip_text = true
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(name_lbl)

	var bot_row := HBoxContainer.new()
	bot_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(bot_row)

	var bl_lbl := Label.new()
	bl_lbl.text = bottom_left
	bl_lbl.add_theme_font_size_override("font_size", 10)
	bl_lbl.add_theme_color_override("font_color", COLOR_MUTED if locked else COLOR_GOLD)
	bl_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bl_lbl.clip_text = true
	bl_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bot_row.add_child(bl_lbl)

	if not bottom_right.is_empty():
		var br_lbl := Label.new()
		br_lbl.text = bottom_right
		br_lbl.add_theme_font_size_override("font_size", 10)
		br_lbl.add_theme_color_override("font_color", COLOR_MUTED if locked else COLOR_CYAN)
		br_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bot_row.add_child(br_lbl)


func _rebuild_tray_cards() -> void:
	if not is_instance_valid(_tray_cards_row):
		return
	for child in _tray_cards_row.get_children():
		child.queue_free()
	_tool_cards.clear()

	if active_category == "Wires":
		_add_wire_card("Conduit Mk I", "⟶", "wire", 1, true, "", "1× flow [W]", Color(0.220, 0.741, 0.973))
		_add_wire_card("Gilded Mk II", "⟹", "wire", 2, _is_unlocked(&"wire_mk2"), "t2_conduits", "2× flow", COLOR_GOLD)
		_add_wire_card("Prismatic Mk III", "⟾", "wire", 3, _is_unlocked(&"wire_mk3"), "t4_quantum_bus", "4× flow", COLOR_AMETHYST)
		_add_wire_card("Orthogonal Bridge", "┼", "crossing", 1, _is_unlocked(&"crossing"), "t1_logistics", "Bridge [X]", COLOR_MINT)
		_add_wire_card("Branch Node", "⑂", "junction", 1, true, "", "Split/Merge", COLOR_IVORY)
		_add_delete_card()
		return

	var reg := _get_registry()
	var defs: Array = reg.get_buildings_by_category(active_category) if reg != null else []
	var cat_accent := _get_category_color(active_category)

	for d in defs:
		if not (d is BuildingDefinition):
			continue
		var def: BuildingDefinition = d as BuildingDefinition
		if def.id == &"core":
			continue
		var unlocked := _is_building_def_unlocked(def)
		var tool_key := "b:%s" % String(def.id)
		var emblem := str(MACHINE_EMBLEMS.get(String(def.id), "◇"))

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(146, 80)
		btn.focus_mode = Control.FOCUS_NONE
		btn.set_meta("locked", not unlocked)
		btn.set_meta("accent", cat_accent)

		var cost_str := "FREE" if (economy_manager != null and economy_manager.sandbox_free_mode) else "◈ %.0f" % def.build_cost_credits
		var flux_str := "+%.0f Φ" % (-def.compute_draw) if def.compute_draw < 0.0 else "Φ %.1f" % def.compute_draw
		var fp_str := "%d×%d" % [def.footprint.x, def.footprint.y]

		if unlocked:
			_populate_tool_card(btn, emblem, def.display_name, cost_str, flux_str, fp_str, cat_accent, false)
			btn.tooltip_text = "%s\n%s" % [def.display_name, def.description]
			btn.pressed.connect(func(): building_tool_selected.emit(def.id))
		else:
			var req_name := _get_tech_title(def.required_tech)
			_populate_tool_card(btn, "🔒", def.display_name, req_name, "", fp_str, cat_accent, true)
			btn.tooltip_text = "Requires Theorem: %s\n%s" % [req_name, def.description]
			btn.pressed.connect(func():
				push_toast("Prove '%s' in the Codex [T]" % req_name, "warning")
			)

		_style_tool_card(btn, tool_key == active_tool_key, cat_accent, not unlocked)
		_tray_cards_row.add_child(btn)
		_tool_cards[tool_key] = btn


func _add_wire_card(label: String, emblem: String, kind: String, tier: int, unlocked: bool, req_tech_id: String, subtitle: String, accent: Color) -> void:
	var tool_key := "w:%s:%d" % [kind, tier]
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(140, 80)
	btn.focus_mode = Control.FOCUS_NONE
	btn.set_meta("locked", not unlocked)
	btn.set_meta("accent", accent)
	if unlocked:
		_populate_tool_card(btn, emblem, label, "Free", subtitle, "T%d" % tier, accent, false)
		btn.pressed.connect(func(): wire_tool_selected.emit(kind, tier))
	else:
		var req_title := _get_tech_title(StringName(req_tech_id))
		_populate_tool_card(btn, "🔒", label, req_title, "", "T%d" % tier, accent, true)
		btn.pressed.connect(func():
			push_toast("Prove '%s' in the Codex [T]" % req_title, "warning")
		)
	_style_tool_card(btn, tool_key == active_tool_key, accent, not unlocked)
	_tray_cards_row.add_child(btn)
	_tool_cards[tool_key] = btn


func _add_delete_card() -> void:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(132, 80)
	btn.focus_mode = Control.FOCUS_NONE
	btn.set_meta("locked", false)
	btn.set_meta("accent", COLOR_RED)
	_populate_tool_card(btn, "✕", "Dismantle", "75% ◈ refund", "Del", "", COLOR_RED, false)
	btn.pressed.connect(func(): delete_tool_selected.emit())
	_style_tool_card(btn, active_tool_key == "delete", COLOR_RED, false)
	_tray_cards_row.add_child(btn)
	_tool_cards["delete"] = btn


func _is_unlocked(item_id: StringName) -> bool:
	if research_manager == null:
		return true
	return research_manager.is_building_unlocked(item_id)


func _is_building_def_unlocked(def: BuildingDefinition) -> bool:
	if research_manager == null:
		return true
	if research_manager.sandbox_unlocked:
		return true
	if def.required_tech == &"":
		return true
	return research_manager.is_building_unlocked(def.id) or research_manager.is_tech_unlocked(def.required_tech)


func _get_tech_title(tech_id: StringName) -> String:
	if research_manager != null and tech_id != &"":
		var t: TechNode = research_manager.get_tech(tech_id)
		if t != null:
			return t.title
	return String(tech_id)


func _toggle_contracts_collapsed() -> void:
	_contracts_collapsed = not _contracts_collapsed
	_contract_body.visible = not _contracts_collapsed
	_contract_toggle_btn.text = "+" if _contracts_collapsed else "−"
	_contract_panel.offset_bottom = 104.0 if _contracts_collapsed else 420.0


func _toggle_tray_collapsed() -> void:
	_tray_collapsed = not _tray_collapsed
	_tray_cards_scroll.visible = not _tray_collapsed
	_tray_collapse_btn.text = "▲" if _tray_collapsed else "▼"
	_tray_panel.offset_top = -52.0 if _tray_collapsed else -142.0


func _on_speed_btn_pressed(spd: float) -> void:
	current_speed = spd
	_update_speed_buttons()
	speed_selected.emit(spd)


func _update_speed_buttons() -> void:
	for spd in _speed_buttons.keys():
		var btn: Button = _speed_buttons[spd] as Button
		if is_instance_valid(btn):
			var is_cur := is_equal_approx(float(spd), current_speed)
			var accent := COLOR_GOLD if is_zero_approx(float(spd)) else COLOR_CYAN
			_style_button(btn, is_cur, accent)


func push_toast(text: String, level: String = "info") -> void:
	if not is_instance_valid(_toast_stack):
		return
	while _toast_stack.get_child_count() >= 5:
		_toast_stack.get_child(0).queue_free()

	var accent := COLOR_CYAN
	var glyph := "◈"
	match level:
		"success":
			accent = COLOR_EMERALD
			glyph = "✓"
		"warning":
			accent = COLOR_GOLD
			glyph = "★"
		"error":
			accent = COLOR_RED
			glyph = "∅"

	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := _make_panel_style(Color(0.055, 0.086, 0.149, 0.96), COLOR_BORDER, 8, 1, 9)
	sb.border_width_left = 4
	sb.border_color = accent
	panel.add_theme_stylebox_override("panel", sb)

	var hbox := HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_theme_constant_override("separation", 8)
	panel.add_child(hbox)

	var icon := Label.new()
	icon.text = glyph
	icon.add_theme_font_size_override("font_size", 14)
	icon.add_theme_color_override("font_color", accent)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(icon)

	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", COLOR_TEXT)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(lbl)

	panel.modulate.a = 0.0
	_toast_stack.add_child(panel)

	var tw := create_tween()
	tw.tween_property(panel, "modulate:a", 1.0, 0.18)
	tw.tween_interval(2.9)
	tw.tween_property(panel, "modulate:a", 0.0, 0.45)
	tw.tween_callback(panel.queue_free)


func _on_credits_changed(_credits: float, _delta: float) -> void:
	_refresh_credits()


func _on_compute_changed(_used: float, _cap: float) -> void:
	_refresh_compute()


func _on_contract_updated(_contract_id: String) -> void:
	_contracts_dirty = true


func _on_contract_completed(_contract_id: String, reward: float) -> void:
	_contracts_dirty = true
	push_toast("Commission Proved! +◈ %.0f Proofs" % reward, "success")


func _on_research_progress_changed(_tech_id: StringName) -> void:
	_refresh_research_button()


func _on_active_tech_changed(_tech_id: StringName) -> void:
	_refresh_research_button()


func _on_tech_unlocked(tech_id: StringName) -> void:
	var title := _get_tech_title(tech_id)
	push_toast("Theorem Proved: %s" % title, "success")
	_refresh_research_button()
	_rebuild_tray_cards()
	_refresh_compute()
	_contracts_dirty = true


func _on_game_speed_changed(spd: float) -> void:
	current_speed = spd
	_update_speed_buttons()


func _on_defense_mode_changed(enabled: bool) -> void:
	defense_mode_enabled = enabled
	_rebuild_category_tabs()
	_rebuild_tray_cards()


func _get_events() -> Node:
	var tree := get_tree()
	if tree != null and tree.root != null:
		return tree.root.get_node_or_null("GameEvents")
	return null


func _get_registry() -> Node:
	var tree := get_tree()
	if tree != null and tree.root != null:
		return tree.root.get_node_or_null("GameRegistry")
	return null
