class_name TycoonHUD
extends CanvasLayer

signal building_tool_selected(def_id: StringName)
signal wire_tool_selected(wire_kind: String, tier: int)
signal delete_tool_selected()
signal speed_selected(speed: float)
signal tech_tree_requested()
signal field_guide_requested()
signal pack_line_requested()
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

const CATEGORY_DISPLAY_COZY: Dictionary = {
	"Sources": "Makers",
	"Operators": "Machines",
	"Routing": "Sorting",
	"Formulas": "Recipes",
	"Utility": "Factory",
	"Wires": "Belts",
	"Defense": "Defense",
}

const CATEGORY_DISPLAY_NERDY: Dictionary = {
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

const MACHINE_EMBLEMS_COZY: Dictionary = {
	"core": "⌂",
	"mine_1": "1",
	"seq_generator": "1·2·3",
	"adder": "+",
	"subtractor": "−",
	"negator": "±",
	"multiplier": "×",
	"divider": "÷",
	"modulo": "%",
	"power_op": "a²",
	"root_op": "√",
	"gcd_op": "⊞",
	"splitter": "⑂",
	"merger": "⑃",
	"filter": "✓/✕",
	"buffer": "▤",
	"duplicator": "⧉",
	"formula_mk1": "[R1]",
	"formula_mk2": "[R2]",
	"formula_mk3": "[R3]",
	"compute_gen": "⚡",
	"turret": "◎",
	"batch_sampler": "≈",
	"speed_sensor": "↗",
	"flow_tank": "∑",
	"memory_step": "⏱",
	"belt_blender": "❖",
	"vault_scrambler": "🔒",
}

const MACHINE_EMBLEMS_NERDY: Dictionary = {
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
	"batch_sampler": "μ",
	"speed_sensor": "Δx",
	"flow_tank": "Σx",
	"memory_step": "z⁻¹",
	"belt_blender": "M₂",
	"vault_scrambler": "mod",
}

const STARTER_TIPS: Array[String] = [
	"Tip: Connect Number Taps into an Adder to ship 2s — wrong numbers still pay 1 Coin!",
	"Tip: Press [W] to draw belts, [R] to rotate machines, and check ★ Upgrades [T] when ready!",
	"Tip: Press [G] anytime to open your Field Guide and collect Aha! Stickers as you invent!",
]

var economy_manager: EconomyManager = null
var research_manager: ResearchManager = null
var field_guide: Node = null
var game_mode: String = "tycoon"
var defense_mode_enabled: bool = false

var active_category: String = "Sources"
var active_tool_key: String = "" # "b:<def_id>", "w:<kind>:<tier>", "delete", or ""
var current_speed: float = 1.0

var _contracts_collapsed: bool = false
var _tray_collapsed: bool = false
var _contracts_dirty: bool = true
var _starter_tip_dismissed: bool = false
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
var _guide_btn: Button
var _bp_copy_btn: Button
var _bp_paste_btn: Button
var _pack_btn: Button
var _save_btn: Button

var _tip_banner: PanelContainer
var _tip_label: Label

var _contract_panel: PanelContainer
var _contract_body: VBoxContainer
var _contract_toggle_btn: Button
var _contract_list: VBoxContainer
var _contract_header_label: Label
var _contract_card_refs: Dictionary = {} # contract_id -> {card, prog_lbl, prog_bar, reward_lbl, contract_ref}
var _last_contract_signature: String = ""
var _last_completed_contracts_count: int = -1
var _order_hint_panel: PanelContainer
var _order_hint_title: Label
var _order_hint_goal: Label
var _order_hint_examples_pill: PanelContainer
var _order_hint_examples: Label
var _order_hint_tip: Label
var _active_hint_contract_id: String = ""

var _compute_bar_fill: StyleBoxFlat = null
var _eff_pill_style: StyleBoxFlat = null
var _last_credits_text: String = ""
var _last_compute_label: String = ""
var _last_eff_text: String = ""
var _last_compute_color: Color = Color(-1.0, -1.0, -1.0, 1.0)

var _research_bar_fill: StyleBoxFlat = null
var _last_research_text: String = ""
var _last_research_ratio: float = -1.0
var _last_research_style_key: String = ""
var _last_research_active_id: StringName = &""
var _last_research_nerdy: bool = false
var _last_research_counts: Array[int] = []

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

	_last_contract_signature = ""
	_last_completed_contracts_count = -1
	_last_research_style_key = ""
	_last_research_active_id = &""
	_last_compute_color = Color(-1.0, -1.0, -1.0, 1.0)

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
	_build_starter_tip_banner()
	_build_contract_panel()
	_build_bottom_tray()
	_build_toast_stack()
	_build_order_hint_panel()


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
	hbox.add_theme_constant_override("separation", 6)
	bar.add_child(hbox)

	# Workshop / Sandbox Mode Pill
	_mode_panel = PanelContainer.new()
	_mode_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.10, 0.16, 0.26, 0.96), COLOR_GOLD, 8, 1, 5))
	hbox.add_child(_mode_panel)
	_mode_badge = Label.new()
	_mode_badge.text = "WORKSHOP"
	_mode_badge.add_theme_font_size_override("font_size", 11)
	_mode_badge.add_theme_color_override("font_color", COLOR_GOLD)
	_mode_panel.add_child(_mode_badge)

	# Coins / Proofs Currency Pill
	var proof_panel := PanelContainer.new()
	proof_panel.add_theme_stylebox_override("panel", _make_panel_style(COLOR_RECESSED, Color(0.957, 0.725, 0.259, 0.45), 8, 1, 5))
	hbox.add_child(proof_panel)
	_credits_label = Label.new()
	_credits_label.text = "◉ 100.0"
	_credits_label.add_theme_font_size_override("font_size", 15)
	_credits_label.add_theme_color_override("font_color", COLOR_GOLD)
	_credits_label.custom_minimum_size = Vector2(78, 0)
	proof_panel.add_child(_credits_label)

	# Power / Logic Flux Meter
	var flux_panel := PanelContainer.new()
	flux_panel.add_theme_stylebox_override("panel", _make_panel_style(COLOR_RECESSED, COLOR_BORDER, 8, 1, 4))
	hbox.add_child(flux_panel)

	var cu_box := HBoxContainer.new()
	cu_box.add_theme_constant_override("separation", 5)
	flux_panel.add_child(cu_box)

	_compute_label = Label.new()
	_compute_label.text = "⚡ 0/50"
	_compute_label.add_theme_font_size_override("font_size", 11)
	_compute_label.add_theme_color_override("font_color", COLOR_IVORY)
	cu_box.add_child(_compute_label)

	_compute_bar = ProgressBar.new()
	_compute_bar.custom_minimum_size = Vector2(56, 10)
	_compute_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_compute_bar.show_percentage = false
	_compute_bar.max_value = 50.0
	_compute_bar.value = 0.0
	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = Color(0.08, 0.12, 0.20, 1.0)
	bar_bg.set_corner_radius_all(4)
	_compute_bar.add_theme_stylebox_override("background", bar_bg)
	_compute_bar_fill = StyleBoxFlat.new()
	_compute_bar_fill.bg_color = COLOR_EMERALD
	_compute_bar_fill.set_corner_radius_all(4)
	_compute_bar.add_theme_stylebox_override("fill", _compute_bar_fill)
	cu_box.add_child(_compute_bar)

	_eff_pill = PanelContainer.new()
	_eff_pill_style = _make_panel_style(Color(0.07, 0.22, 0.17), COLOR_EMERALD, 6, 1, 3)
	_eff_pill.add_theme_stylebox_override("panel", _eff_pill_style)
	cu_box.add_child(_eff_pill)

	_eff_badge = Label.new()
	_eff_badge.text = "100% Speed"
	_eff_badge.add_theme_font_size_override("font_size", 10)
	_eff_badge.add_theme_color_override("font_color", COLOR_EMERALD)
	_eff_pill.add_child(_eff_badge)

	# Speed pills
	var spd_box := HBoxContainer.new()
	spd_box.add_theme_constant_override("separation", 3)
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
		btn.custom_minimum_size = Vector2(34, 34)
		btn.add_theme_font_size_override("font_size", 12)
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(_on_speed_btn_pressed.bind(spd))
		spd_box.add_child(btn)
		_speed_buttons[spd] = btn
	_update_speed_buttons()

	# Upgrades [T] / Codex [T] Button with embedded progress bar
	_research_btn = Button.new()
	_research_btn.text = ""
	_research_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_research_btn.custom_minimum_size = Vector2(148, 34)
	_research_btn.focus_mode = Control.FOCUS_NONE
	_style_button(_research_btn, false, COLOR_CYAN)
	_research_btn.pressed.connect(func(): tech_tree_requested.emit())
	hbox.add_child(_research_btn)

	var res_margin := MarginContainer.new()
	res_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	res_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	res_margin.add_theme_constant_override("margin_left", 8)
	res_margin.add_theme_constant_override("margin_right", 8)
	res_margin.add_theme_constant_override("margin_top", 4)
	res_margin.add_theme_constant_override("margin_bottom", 4)
	_research_btn.add_child(res_margin)

	var res_vbox := VBoxContainer.new()
	res_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	res_vbox.add_theme_constant_override("separation", 3)
	res_margin.add_child(res_vbox)

	_research_label = Label.new()
	_research_label.text = "★ Upgrades [T]"
	_research_label.add_theme_font_size_override("font_size", 11)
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
	_research_bar_fill = StyleBoxFlat.new()
	_research_bar_fill.bg_color = COLOR_CYAN
	_research_bar_fill.set_corner_radius_all(2)
	_research_bar.add_theme_stylebox_override("fill", _research_bar_fill)
	res_vbox.add_child(_research_bar)

	# 💡 Guide [G] Button with Aha! Sticker count badge
	_guide_btn = Button.new()
	_guide_btn.text = "💡 Guide 0/12 [G]"
	_guide_btn.tooltip_text = "Open Inventor's Field Guide & Nerdy Mode toggle (G)"
	_guide_btn.custom_minimum_size = Vector2(114, 34)
	_guide_btn.add_theme_font_size_override("font_size", 11)
	_guide_btn.focus_mode = Control.FOCUS_NONE
	_style_button(_guide_btn, false, COLOR_GOLD)
	_guide_btn.pressed.connect(func(): field_guide_requested.emit())
	hbox.add_child(_guide_btn)

	# Blueprint Copy / Paste / Pack
	_bp_copy_btn = Button.new()
	_bp_copy_btn.text = "Copy"
	_bp_copy_btn.tooltip_text = "Copy selected machine blueprint (Ctrl+C)"
	_bp_copy_btn.custom_minimum_size = Vector2(46, 34)
	_bp_copy_btn.add_theme_font_size_override("font_size", 11)
	_bp_copy_btn.focus_mode = Control.FOCUS_NONE
	_style_button(_bp_copy_btn, false, COLOR_HIGHLIGHT)
	_bp_copy_btn.pressed.connect(func(): blueprint_copy_requested.emit())
	hbox.add_child(_bp_copy_btn)

	_bp_paste_btn = Button.new()
	_bp_paste_btn.text = "Paste"
	_bp_paste_btn.tooltip_text = "Paste copied blueprint (Ctrl+V)"
	_bp_paste_btn.custom_minimum_size = Vector2(50, 34)
	_bp_paste_btn.add_theme_font_size_override("font_size", 11)
	_bp_paste_btn.focus_mode = Control.FOCUS_NONE
	_bp_paste_btn.disabled = true
	_style_button(_bp_paste_btn, false, COLOR_GOLD)
	_bp_paste_btn.pressed.connect(func(): blueprint_paste_requested.emit())
	hbox.add_child(_bp_paste_btn)

	_pack_btn = Button.new()
	_pack_btn.text = "Pack"
	_pack_btn.tooltip_text = "Pack selected machine chain into a Mini Recipe Box (Ctrl+P)"
	_pack_btn.custom_minimum_size = Vector2(48, 34)
	_pack_btn.add_theme_font_size_override("font_size", 11)
	_pack_btn.focus_mode = Control.FOCUS_NONE
	_style_button(_pack_btn, false, COLOR_AMETHYST)
	_pack_btn.pressed.connect(func(): pack_line_requested.emit())
	hbox.add_child(_pack_btn)

	# Save button
	_save_btn = Button.new()
	_save_btn.text = "Save"
	_save_btn.tooltip_text = "Save workshop to slot_1 (Ctrl+S)"
	_save_btn.custom_minimum_size = Vector2(50, 34)
	_save_btn.add_theme_font_size_override("font_size", 11)
	_save_btn.focus_mode = Control.FOCUS_NONE
	_style_button(_save_btn, false, COLOR_MINT)
	_save_btn.pressed.connect(func(): save_requested.emit())
	hbox.add_child(_save_btn)

	# Menu button
	var menu_btn := Button.new()
	menu_btn.text = "Menu"
	menu_btn.custom_minimum_size = Vector2(50, 34)
	menu_btn.add_theme_font_size_override("font_size", 11)
	menu_btn.focus_mode = Control.FOCUS_NONE
	_style_button(menu_btn, false, COLOR_HIGHLIGHT)
	menu_btn.pressed.connect(func(): menu_requested.emit())
	hbox.add_child(menu_btn)


func _build_starter_tip_banner() -> void:
	_tip_banner = PanelContainer.new()
	_tip_banner.name = "StarterTipBanner"
	_tip_banner.anchor_left = 0.5
	_tip_banner.anchor_right = 0.5
	_tip_banner.anchor_top = 0.0
	_tip_banner.anchor_bottom = 0.0
	_tip_banner.offset_left = -280.0
	_tip_banner.offset_right = 280.0
	_tip_banner.offset_top = 58.0
	_tip_banner.offset_bottom = 90.0
	_tip_banner.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := _make_panel_style(Color(0.075, 0.125, 0.210, 0.94), COLOR_GOLD, 14, 1, 5)
	sb.content_margin_left = 12
	sb.content_margin_right = 8
	_tip_banner.add_theme_stylebox_override("panel", sb)
	_root.add_child(_tip_banner)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	_tip_banner.add_child(hbox)

	var lamp := Label.new()
	lamp.text = "💡"
	lamp.add_theme_font_size_override("font_size", 13)
	hbox.add_child(lamp)

	_tip_label = Label.new()
	_tip_label.text = STARTER_TIPS[0]
	_tip_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tip_label.add_theme_font_size_override("font_size", 11)
	_tip_label.add_theme_color_override("font_color", COLOR_TEXT)
	_tip_label.clip_text = true
	hbox.add_child(_tip_label)

	var dismiss_btn := Button.new()
	dismiss_btn.text = "✕"
	dismiss_btn.custom_minimum_size = Vector2(22, 22)
	dismiss_btn.focus_mode = Control.FOCUS_NONE
	dismiss_btn.add_theme_font_size_override("font_size", 10)
	_style_button(dismiss_btn, false, COLOR_HIGHLIGHT)
	dismiss_btn.pressed.connect(func():
		_starter_tip_dismissed = true
		_refresh_starter_tip()
	)
	hbox.add_child(dismiss_btn)
	_tip_banner.visible = false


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
	_contract_header_label.text = "ORDERS"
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
	_demolish_quick_btn.text = "✕ Remove"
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
	_toast_stack.offset_left = -200.0
	_toast_stack.offset_right = 200.0
	_toast_stack.offset_top = 64.0
	_toast_stack.offset_bottom = 200.0
	_toast_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_stack.add_theme_constant_override("separation", 6)
	_root.add_child(_toast_stack)


func _build_order_hint_panel() -> void:
	_order_hint_panel = PanelContainer.new()
	_order_hint_panel.name = "OrderHintPopover"
	_order_hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_order_hint_panel.visible = false
	_order_hint_panel.z_index = 40
	_order_hint_panel.custom_minimum_size = Vector2(276, 0)
	var sb := _make_panel_style(Color(0.055, 0.086, 0.149, 0.97), COLOR_AMETHYST, 10, 1, 12)
	sb.border_width_left = 3
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	sb.shadow_size = 14
	sb.shadow_offset = Vector2(0, 4)
	_order_hint_panel.add_theme_stylebox_override("panel", sb)
	_root.add_child(_order_hint_panel)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 6)
	_order_hint_panel.add_child(vbox)

	_order_hint_title = Label.new()
	_order_hint_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_order_hint_title.add_theme_font_size_override("font_size", 13)
	_order_hint_title.add_theme_color_override("font_color", COLOR_GOLD)
	vbox.add_child(_order_hint_title)

	_order_hint_goal = Label.new()
	_order_hint_goal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_order_hint_goal.add_theme_font_size_override("font_size", 11)
	_order_hint_goal.add_theme_color_override("font_color", COLOR_TEXT)
	_order_hint_goal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_order_hint_goal)

	_order_hint_examples_pill = PanelContainer.new()
	_order_hint_examples_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_order_hint_examples_pill.add_theme_stylebox_override("panel", _make_panel_style(COLOR_RECESSED, Color(0.957, 0.725, 0.259, 0.45), 6, 1, 6))
	vbox.add_child(_order_hint_examples_pill)

	_order_hint_examples = Label.new()
	_order_hint_examples.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_order_hint_examples.add_theme_font_size_override("font_size", 11)
	_order_hint_examples.add_theme_color_override("font_color", COLOR_GOLD)
	_order_hint_examples.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_order_hint_examples_pill.add_child(_order_hint_examples)

	_order_hint_tip = Label.new()
	_order_hint_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_order_hint_tip.add_theme_font_size_override("font_size", 11)
	_order_hint_tip.add_theme_color_override("font_color", COLOR_MINT)
	_order_hint_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_order_hint_tip)


func _show_order_hint(c: ContractData, anchor_ctrl: Control, accent: Color) -> void:
	if not is_instance_valid(_order_hint_panel) or c == null:
		return
	_active_hint_contract_id = c.id
	var nerdy := _is_nerdy_mode()
	var hd: Dictionary = c.get_hint_data(nerdy, research_manager)

	var sb := _make_panel_style(Color(0.055, 0.086, 0.149, 0.97), accent, 10, 1, 12)
	sb.border_width_left = 3
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	sb.shadow_size = 14
	sb.shadow_offset = Vector2(0, 4)
	_order_hint_panel.add_theme_stylebox_override("panel", sb)

	_order_hint_title.text = "ⓘ  %s" % str(hd.get("title", c.title))
	_order_hint_title.add_theme_color_override("font_color", accent.lightened(0.18))
	_order_hint_goal.text = str(hd.get("goal", c.description))

	var ex: String = str(hd.get("examples", ""))
	if ex.is_empty():
		_order_hint_examples_pill.visible = false
	else:
		_order_hint_examples_pill.visible = true
		_order_hint_examples.text = "Works:  %s" % ex

	_order_hint_tip.text = "💡 %s" % str(hd.get("how_to", ""))
	_order_hint_panel.visible = true
	_order_hint_panel.size = Vector2(284, 0)

	var vp_size := get_viewport().get_visible_rect().size
	var pos := Vector2(310.0, 80.0)
	if is_instance_valid(_contract_panel) and is_instance_valid(anchor_ctrl):
		var panel_right := _contract_panel.global_position.x + _contract_panel.size.x
		var anchor_y := anchor_ctrl.global_position.y - 10.0
		pos = Vector2(panel_right + 10.0, anchor_y)
	var min_sz := _order_hint_panel.get_combined_minimum_size()
	var w := maxf(284.0, min_sz.x)
	var h := maxf(108.0, min_sz.y)
	pos.x = clampf(pos.x, 12.0, maxf(12.0, vp_size.x - w - 12.0))
	pos.y = clampf(pos.y, 62.0, maxf(62.0, vp_size.y - h - 12.0))
	_order_hint_panel.position = pos


func _hide_order_hint(contract_id: String = "") -> void:
	if not is_instance_valid(_order_hint_panel):
		return
	if not contract_id.is_empty() and _active_hint_contract_id != contract_id:
		return
	_active_hint_contract_id = ""
	_order_hint_panel.visible = false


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
		if events.has_signal("nerdy_mode_changed"):
			events.connect("nerdy_mode_changed", _on_nerdy_mode_changed)
		if events.has_signal("aha_sticker_unlocked"):
			events.connect("aha_sticker_unlocked", _on_aha_sticker_unlocked)
		if events.has_signal("onboarding_step_changed"):
			events.connect("onboarding_step_changed", _on_onboarding_step_changed)

	if research_manager != null and not research_manager.active_tech_changed.is_connected(_on_active_tech_changed):
		research_manager.active_tech_changed.connect(_on_active_tech_changed)


func set_field_guide(fg: Node) -> void:
	field_guide = fg
	_refresh_guide_button()


func refresh_all() -> void:
	_refresh_mode_badge()
	_refresh_credits()
	_refresh_compute()
	_refresh_contracts()
	_refresh_research_button()
	_refresh_guide_button()
	_refresh_starter_tip()
	_refresh_static_labels()
	_rebuild_category_tabs()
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


func _refresh_static_labels() -> void:
	var nerdy := _is_nerdy_mode()
	if is_instance_valid(_save_btn):
		_save_btn.text = "Archive" if nerdy else "Save"
		_save_btn.tooltip_text = "Archive atelier to slot_1 (Ctrl+S)" if nerdy else "Save workshop to slot_1 (Ctrl+S)"
	if is_instance_valid(_demolish_quick_btn):
		_demolish_quick_btn.text = "✕ Dismantle" if nerdy else "✕ Remove"


func _refresh_guide_button() -> void:
	if not is_instance_valid(_guide_btn):
		return
	var got := 0
	var total := 12
	if field_guide != null:
		if field_guide.has_method("get_unlocked_count"):
			got = int(field_guide.get_unlocked_count())
		if field_guide.has_method("get_total_count"):
			total = int(field_guide.get_total_count())
	_guide_btn.text = "💡 Guide %d/%d [G]" % [got, total]


func _refresh_starter_tip() -> void:
	if not is_instance_valid(_tip_banner) or not is_instance_valid(_tip_label):
		return
	var completed := economy_manager.completed_contracts_count if economy_manager != null else 0
	var show_tip := (not _starter_tip_dismissed) and (game_mode != "sandbox") and (completed < STARTER_TIPS.size())
	_tip_banner.visible = show_tip
	if show_tip:
		_tip_label.text = STARTER_TIPS[clampi(completed, 0, STARTER_TIPS.size() - 1)]
	if is_instance_valid(_toast_stack):
		_toast_stack.offset_top = 96.0 if show_tip else 62.0


func _refresh_mode_badge() -> void:
	if not is_instance_valid(_mode_badge):
		return
	var nerdy := _is_nerdy_mode()
	if game_mode == "sandbox":
		_mode_badge.text = "SANDBOX"
		_mode_badge.add_theme_color_override("font_color", COLOR_MINT)
		if is_instance_valid(_mode_panel):
			_mode_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.07, 0.19, 0.20, 0.96), COLOR_MINT, 8, 1, 5))
	else:
		_mode_badge.text = "ATELIER" if nerdy else "WORKSHOP"
		_mode_badge.add_theme_color_override("font_color", COLOR_GOLD)
		if is_instance_valid(_mode_panel):
			_mode_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.11, 0.16, 0.26, 0.96), COLOR_GOLD, 8, 1, 5))


func _refresh_credits() -> void:
	if economy_manager == null or not is_instance_valid(_credits_label):
		return
	var nerdy := _is_nerdy_mode()
	var sym := "◈" if nerdy else "◉"
	var next_txt := ("%s ∞ (%.0f)" % [sym, economy_manager.credits]) if economy_manager.sandbox_free_mode else ("%s %.1f" % [sym, economy_manager.credits])
	if next_txt != _last_credits_text:
		_last_credits_text = next_txt
		_credits_label.text = next_txt


func _refresh_compute() -> void:
	if economy_manager == null or not is_instance_valid(_compute_label):
		return
	var nerdy := _is_nerdy_mode()
	var used: float = economy_manager.compute_used
	var cap: float = economy_manager.get_compute_capacity()
	var eff: float = economy_manager.get_compute_efficiency()
	var p_sym := "Φ" if nerdy else "⚡"
	var lbl_txt := "%s %.0f/%.0f" % [p_sym, used, cap]
	if lbl_txt != _last_compute_label:
		_last_compute_label = lbl_txt
		_compute_label.text = lbl_txt

	var max_v := maxf(1.0, cap)
	var cur_v := minf(used, cap)
	if not is_equal_approx(_compute_bar.max_value, max_v):
		_compute_bar.max_value = max_v
	if not is_equal_approx(_compute_bar.value, cur_v):
		_compute_bar.value = cur_v

	var pct := int(round(eff * 100.0))
	var eff_txt := ("%d%%" % pct) if nerdy else ("%d%% Speed" % pct)
	if eff_txt != _last_eff_text:
		_last_eff_text = eff_txt
		_eff_badge.text = eff_txt

	var col := COLOR_EMERALD
	if eff < 0.7:
		col = COLOR_RED
	elif used > cap * 0.85:
		col = COLOR_AMBER

	if col != _last_compute_color:
		_last_compute_color = col
		if _compute_bar_fill != null:
			_compute_bar_fill.bg_color = col
		_eff_badge.add_theme_color_override("font_color", col)
		if _eff_pill_style != null:
			_eff_pill_style.bg_color = col.darkened(0.76)
			_eff_pill_style.border_color = col


func _refresh_research_button() -> void:
	if not is_instance_valid(_research_btn) or not is_instance_valid(_research_label):
		return
	var nerdy := _is_nerdy_mode()
	var label_root := "Codex" if nerdy else "Upgrades"
	var coin_sym := "◈" if nerdy else "◉"

	var next_text := ""
	var next_ratio := 0.0
	var next_color := COLOR_CYAN
	var next_active := false
	var style_key := ""

	if research_manager == null:
		next_text = "★ %s [T]" % label_root
		next_ratio = 0.0
		_last_research_active_id = &""
	elif research_manager.sandbox_unlocked:
		next_text = "★ %s [T] · All Unlocked" % label_root
		next_ratio = 1.0
		next_color = COLOR_MINT
		next_active = false
		style_key = "mint:0"
		_last_research_active_id = &""
	else:
		var active_id: StringName = research_manager.active_tech_id
		if active_id == &"":
			next_text = "★ %s [T] · Pick a Goal" % label_root if not nerdy else "★ Codex [T] · Select Theorem"
			next_ratio = 0.0
			next_color = COLOR_GOLD
			next_active = false
			style_key = "gold:0"
			_last_research_active_id = &""
		else:
			var node: TechNode = research_manager.get_tech(active_id)
			if node == null:
				next_text = "★ %s [T]" % label_root
				next_ratio = 0.0
				_last_research_active_id = &""
			else:
				var can_done: bool = research_manager.can_complete_tech(active_id, economy_manager)
				if can_done:
					var verb := "PROVE READY" if nerdy else "UNLOCK READY"
					next_text = "★ %s: %s (%s %.0f) [T]" % [verb, node.title, coin_sym, node.credit_cost]
					next_ratio = 1.0
					next_color = COLOR_EMERALD
					next_active = true
					style_key = "emerald:1"
					_last_research_active_id = &""
				else:
					var counts: Array[int] = research_manager.get_tech_progress(active_id)
					if _last_research_style_key == "cyan:1" and active_id == _last_research_active_id and nerdy == _last_research_nerdy and counts == _last_research_counts:
						return
					_last_research_active_id = active_id
					_last_research_nerdy = nerdy
					_last_research_counts = counts.duplicate()

					var prog_parts: Array[String] = []
					var sum_ratio := 0.0
					var req_count := node.number_requirements.size()
					for i in range(req_count):
						var req: Dictionary = node.number_requirements[i]
						var raw_lbl := str(req.get("label", req.get("target", "#")))
						var short_lbl := raw_lbl.replace("Value ", "")
						var need := maxi(1, int(req.get("count", 1)))
						var have := counts[i] if i < counts.size() else 0
						sum_ratio += clampf(float(have) / float(need), 0.0, 1.0)
						prog_parts.append("%s: %d/%d" % [short_lbl, have, need])

					next_ratio = (sum_ratio / float(req_count)) if req_count > 0 else 0.0
					var detail := ", ".join(prog_parts) if not prog_parts.is_empty() else ("%s %.0f" % [coin_sym, node.credit_cost])
					next_text = "★ %s · %s [T]" % [node.title, detail]
					next_color = COLOR_CYAN
					next_active = true
					style_key = "cyan:1"

	if next_text != _last_research_text:
		_last_research_text = next_text
		_research_label.text = next_text
	if not is_equal_approx(_last_research_ratio, next_ratio):
		_last_research_ratio = next_ratio
		_research_bar.value = next_ratio
	if not style_key.is_empty() and style_key != _last_research_style_key:
		_last_research_style_key = style_key
		if _research_bar_fill != null:
			_research_bar_fill.bg_color = next_color
		_style_button(_research_btn, next_active, next_color)


func _refresh_contracts() -> void:
	if economy_manager == null or not is_instance_valid(_contract_list):
		return

	var nerdy := _is_nerdy_mode()
	var completed_count: int = economy_manager.completed_contracts_count
	var hdr_text := ("COMMISSIONS  (%d proved)" % completed_count) if nerdy else ("ORDERS  (%d done)" % completed_count)
	if _contract_header_label.text != hdr_text:
		_contract_header_label.text = hdr_text

	var sig_parts := PackedStringArray()
	sig_parts.append("1" if nerdy else "0")
	sig_parts.append("|A")
	for c in economy_manager.active_contracts:
		if c != null:
			sig_parts.append(c.id)
	sig_parts.append("|S")
	for s in economy_manager.standing_orders:
		if s != null:
			sig_parts.append(s.id)
	var signature := ",".join(sig_parts)

	if signature == _last_contract_signature:
		# Fast path: ZERO node allocations, ZERO queue_free, ZERO layout reflow
		for c in economy_manager.active_contracts:
			if c == null:
				continue
			var ref: Dictionary = _contract_card_refs.get(c.id, {})
			if ref.is_empty():
				continue
			ref["contract_ref"] = c
			var prog_lbl: Label = ref.get("prog_lbl") as Label
			if is_instance_valid(prog_lbl):
				var ptxt: String = c.get_progress_text()
				if prog_lbl.text != ptxt:
					prog_lbl.text = ptxt
			var prog_bar: ProgressBar = ref.get("prog_bar") as ProgressBar
			if is_instance_valid(prog_bar):
				var ratio: float = c.get_progress_ratio()
				if not is_equal_approx(prog_bar.value, ratio):
					prog_bar.value = ratio

		for s in economy_manager.standing_orders:
			if s == null:
				continue
			var ref: Dictionary = _contract_card_refs.get(s.id, {})
			if ref.is_empty():
				continue
			ref["contract_ref"] = s
			var prog_lbl: Label = ref.get("prog_lbl") as Label
			if is_instance_valid(prog_lbl):
				var ptxt: String = s.get_progress_text()
				if prog_lbl.text != ptxt:
					prog_lbl.text = ptxt

		if completed_count != _last_completed_contracts_count:
			_last_completed_contracts_count = completed_count
			_refresh_starter_tip()
		return

	_last_contract_signature = signature
	_last_completed_contracts_count = completed_count
	_contract_card_refs.clear()
	for child in _contract_list.get_children():
		child.queue_free()

	if not _active_hint_contract_id.is_empty():
		var still_exists := false
		for c_chk in economy_manager.active_contracts:
			if c_chk != null and c_chk.id == _active_hint_contract_id:
				still_exists = true
				break
		if not still_exists:
			for s_chk in economy_manager.standing_orders:
				if s_chk != null and s_chk.id == _active_hint_contract_id:
					still_exists = true
					break
		if not still_exists:
			_hide_order_hint()

	for c in economy_manager.active_contracts:
		if c == null:
			continue
		_contract_list.add_child(_create_contract_card(c, false, nerdy))

	if not economy_manager.standing_orders.is_empty():
		var st_lbl := Label.new()
		st_lbl.text = "STANDING PROOFS" if nerdy else "AUTO-SELL ORDERS"
		st_lbl.add_theme_font_size_override("font_size", 11)
		st_lbl.add_theme_color_override("font_color", COLOR_GOLD)
		_contract_list.add_child(st_lbl)
		for s in economy_manager.standing_orders:
			if s == null:
				continue
			_contract_list.add_child(_create_contract_card(s, true, nerdy))

	_refresh_starter_tip()


func _create_contract_card(c: ContractData, is_standing: bool, nerdy: bool = false) -> Control:
	var badge_text := "QUOTA" if nerdy else "ORDER"
	var accent := COLOR_CYAN
	if is_standing or c.kind == "standing":
		badge_text = "STANDING" if nerdy else "AUTO-SELL"
		accent = COLOR_GOLD
	elif c.kind == "rate":
		badge_text = "RATE" if nerdy else "FLOW"
		accent = COLOR_MINT
	elif c.kind == "predicate":
		badge_text = "THEOREM" if nerdy else "SPECIAL"
		accent = COLOR_AMETHYST

	var coin_sym := "◈" if nerdy else "◉"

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
		reward.text = "%s %.0f/ea" % [coin_sym, c.per_item_credits]
		reward.add_theme_color_override("font_color", COLOR_GOLD)
	else:
		reward.text = "+%s %.0f" % [coin_sym, c.reward_credits]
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

	# Hoverable info (i) badge that reveals what the order needs + build hint
	var cid: String = c.id
	var info_btn := Button.new()
	info_btn.text = "i"
	info_btn.custom_minimum_size = Vector2(20, 20)
	info_btn.focus_mode = Control.FOCUS_NONE
	info_btn.mouse_default_cursor_shape = Control.CURSOR_HELP
	info_btn.add_theme_font_size_override("font_size", 11)
	var i_norm := _make_panel_style(accent.darkened(0.72), accent, 10, 1, 0)
	var i_hov := _make_panel_style(accent.darkened(0.42), accent.lightened(0.28), 10, 2, 0)
	info_btn.add_theme_stylebox_override("normal", i_norm)
	info_btn.add_theme_stylebox_override("hover", i_hov)
	info_btn.add_theme_stylebox_override("pressed", i_hov)
	info_btn.add_theme_color_override("font_color", accent.lightened(0.25))
	info_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	info_btn.mouse_entered.connect(func():
		var ref: Dictionary = _contract_card_refs.get(cid, {})
		var cur_c: ContractData = ref.get("contract_ref", c) as ContractData
		_show_order_hint(cur_c, info_btn, accent)
	)
	info_btn.mouse_exited.connect(func():
		_hide_order_hint(cid)
	)
	sub.add_child(info_btn)

	var prog_lbl := Label.new()
	prog_lbl.text = c.get_progress_text()
	prog_lbl.add_theme_font_size_override("font_size", 11)
	prog_lbl.add_theme_color_override("font_color", COLOR_MUTED)
	prog_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	prog_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub.add_child(prog_lbl)

	var pb: ProgressBar = null
	if not is_standing:
		pb = ProgressBar.new()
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

	_contract_card_refs[cid] = {
		"card": card,
		"prog_lbl": prog_lbl,
		"prog_bar": pb,
		"reward_lbl": reward,
		"contract_ref": c,
	}

	return card


func _get_category_display(cat: String) -> String:
	return MathTheme.get_category_display_name(cat, _is_nerdy_mode())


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

	var nerdy := _is_nerdy_mode()
	if active_category == "Wires":
		if nerdy:
			_add_wire_card("Conduit Mk I", "⟶", "wire", 1, true, "", "1× flow [W]", Color(0.220, 0.741, 0.973))
			_add_wire_card("Gilded Mk II", "⟹", "wire", 2, _is_unlocked(&"wire_mk2"), "t2_conduits", "2× flow", COLOR_GOLD)
			_add_wire_card("Prismatic Mk III", "⟾", "wire", 3, _is_unlocked(&"wire_mk3"), "t4_quantum_bus", "4× flow", COLOR_AMETHYST)
			_add_wire_card("Orthogonal Bridge", "┼", "crossing", 1, _is_unlocked(&"crossing"), "t1_logistics", "Bridge [X]", COLOR_MINT)
			_add_wire_card("Branch Node", "⑂", "junction", 1, true, "", "Split/Merge", COLOR_IVORY)
		else:
			_add_wire_card("Basic Belt", "⟶", "wire", 1, true, "", "1× speed [W]", Color(0.220, 0.741, 0.973))
			_add_wire_card("Fast Belt", "⟹", "wire", 2, _is_unlocked(&"wire_mk2"), "t2_conduits", "2× speed", COLOR_GOLD)
			_add_wire_card("Turbo Belt", "⟾", "wire", 3, _is_unlocked(&"wire_mk3"), "t4_quantum_bus", "4× speed", COLOR_AMETHYST)
			_add_wire_card("Belt Overpass", "┼", "crossing", 1, _is_unlocked(&"crossing"), "t1_logistics", "Cross [X]", COLOR_MINT)
			_add_wire_card("Belt Junction", "⑂", "junction", 1, true, "", "Split/Merge", COLOR_IVORY)
		_add_delete_card()
		return

	var reg := _get_registry()
	var defs: Array = reg.get_buildings_by_category(active_category) if reg != null else []
	var cat_accent := _get_category_color(active_category)
	var emblems := MACHINE_EMBLEMS_NERDY if nerdy else MACHINE_EMBLEMS_COZY
	var coin_sym := "◈" if nerdy else "◉"
	var power_sym := "Φ" if nerdy else "⚡"

	for d in defs:
		if not (d is BuildingDefinition):
			continue
		var def: BuildingDefinition = d as BuildingDefinition
		if def.id == &"core":
			continue
		var unlocked := _is_building_def_unlocked(def)
		var tool_key := "b:%s" % String(def.id)
		var emblem := str(emblems.get(String(def.id), "◇"))
		var nn: Variant = def.get("nerdy_name")
		var card_title := def.display_name
		var tip_extra := ("\n(%s)" % str(nn)) if (nerdy and nn != null and not str(nn).is_empty()) else ""

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(146, 80)
		btn.focus_mode = Control.FOCUS_NONE
		btn.set_meta("locked", not unlocked)
		btn.set_meta("accent", cat_accent)

		var cost_str := "FREE" if (economy_manager != null and economy_manager.sandbox_free_mode) else ("%s %.0f" % [coin_sym, def.build_cost_credits])
		var flux_str := "+%.0f %s" % [-def.compute_draw, power_sym] if def.compute_draw < 0.0 else ("%s %.1f" % [power_sym, def.compute_draw])
		var fp_str := "%d×%d" % [def.footprint.x, def.footprint.y]

		if unlocked:
			_populate_tool_card(btn, emblem, card_title, cost_str, flux_str, fp_str, cat_accent, false)
			btn.tooltip_text = "%s%s\n%s" % [card_title, tip_extra, def.description]
			btn.pressed.connect(func(): building_tool_selected.emit(def.id))
		else:
			var req_name := _get_tech_title(def.required_tech)
			_populate_tool_card(btn, "🔒", card_title, req_name, "", fp_str, cat_accent, true)
			btn.tooltip_text = "Requires %s: %s\n%s" % ["Theorem" if nerdy else "Upgrade", req_name, def.description]
			btn.pressed.connect(func():
				if nerdy:
					push_toast("Prove '%s' in the Codex [T]" % req_name, "warning")
				else:
					push_toast("Unlock '%s' in Upgrades [T]" % req_name, "warning")
			)

		_style_tool_card(btn, tool_key == active_tool_key, cat_accent, not unlocked)
		_tray_cards_row.add_child(btn)
		_tool_cards[tool_key] = btn


func _add_wire_card(label: String, emblem: String, kind: String, tier: int, unlocked: bool, req_tech_id: String, subtitle: String, accent: Color) -> void:
	var nerdy := _is_nerdy_mode()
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
			if nerdy:
				push_toast("Prove '%s' in the Codex [T]" % req_title, "warning")
			else:
				push_toast("Unlock '%s' in Upgrades [T]" % req_title, "warning")
		)
	_style_tool_card(btn, tool_key == active_tool_key, accent, not unlocked)
	_tray_cards_row.add_child(btn)
	_tool_cards[tool_key] = btn


func _add_delete_card() -> void:
	var nerdy := _is_nerdy_mode()
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(132, 80)
	btn.focus_mode = Control.FOCUS_NONE
	btn.set_meta("locked", false)
	btn.set_meta("accent", COLOR_RED)
	_populate_tool_card(btn, "✕", "Dismantle" if nerdy else "Remove", "75% ◈ refund" if nerdy else "75% ◉ refund", "Del", "", COLOR_RED, false)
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
	while _toast_stack.get_child_count() >= 3:
		var oldest := _toast_stack.get_child(0)
		_toast_stack.remove_child(oldest)
		oldest.queue_free()

	var nerdy := _is_nerdy_mode()
	var accent := COLOR_CYAN
	var glyph := "◈" if nerdy else "◉"
	match level:
		"success":
			accent = COLOR_EMERALD
			glyph = "✓"
		"warning":
			accent = COLOR_GOLD
			glyph = "★"
		"error":
			accent = COLOR_RED
			glyph = "∅" if nerdy else "✨"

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
	if _is_nerdy_mode():
		push_toast("Commission Proved! +◈ %.0f Proofs" % reward, "success")
	else:
		push_toast("Order Complete! +◉ %.0f Coins" % reward, "success")


func _on_research_progress_changed(_tech_id: StringName) -> void:
	_refresh_research_button()


func _on_active_tech_changed(_tech_id: StringName) -> void:
	_refresh_research_button()


func _on_tech_unlocked(tech_id: StringName) -> void:
	var title := _get_tech_title(tech_id)
	if _is_nerdy_mode():
		push_toast("Theorem Proved: %s" % title, "success")
	else:
		push_toast("Upgrade Unlocked: %s" % title, "success")
	_refresh_research_button()
	_rebuild_tray_cards()
	_refresh_compute()
	_contracts_dirty = true


func _on_nerdy_mode_changed(_enabled: bool) -> void:
	refresh_all()


func _on_aha_sticker_unlocked(_id: StringName, _title: String, _math_name: String, _blurb: String) -> void:
	_refresh_guide_button()


func _on_onboarding_step_changed(_step: int) -> void:
	_refresh_starter_tip()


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


func _is_nerdy_mode() -> bool:
	var tree := get_tree()
	if tree != null and tree.root != null:
		var sm := tree.root.get_node_or_null("SaveManager")
		if sm != null and sm.get("nerdy_mode") != null:
			return bool(sm.get("nerdy_mode"))
	return false
