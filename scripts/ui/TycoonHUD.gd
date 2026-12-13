class_name TycoonHUD
extends CanvasLayer

const UiIconScript := preload("res://scripts/ui/UiIcon.gd")

signal building_tool_selected(def_id: StringName)
signal wire_tool_selected(wire_kind: String, tier: int)
signal delete_tool_selected()
signal select_tool_requested()
signal blueprints_requested()
signal selection_copy_requested()
signal selection_cut_requested()
signal selection_delete_requested()
signal selection_save_blueprint_requested()
signal selection_clear_requested()
signal speed_selected(speed: float)
signal tech_tree_requested()
signal field_guide_requested()
signal pack_line_requested()
signal blueprint_copy_requested()
signal blueprint_paste_requested()
signal save_requested()
signal menu_requested()

# Canonical Mathematical Atelier Palette (Design System Tokens)
const COLOR_FLOOR := Color(0.043, 0.067, 0.118, 1.0) # #0B111E
const COLOR_BG := Color(0.055, 0.086, 0.149, 0.92) # #0E1626 @ 92%
const COLOR_CARD := Color(0.078, 0.122, 0.200, 0.96) # #141F33
const COLOR_CARD_HOVER := Color(0.110, 0.169, 0.275, 0.98) # #1C2B46
const COLOR_CARD_LOCKED := Color(0.047, 0.071, 0.118, 0.78) # #0C121E
const COLOR_RECESSED := Color(0.035, 0.055, 0.098, 0.96) # #090E19 @ 96%
const COLOR_RECESSED_BORDER := Color(0.118, 0.169, 0.259, 0.92) # #1E2B42
const COLOR_BORDER := Color(0.165, 0.231, 0.345, 0.92) # #2A3B58
const COLOR_HIGHLIGHT := Color(0.243, 0.337, 0.494, 0.90) # #3E567E

const COLOR_GOLD := Color(0.957, 0.725, 0.259, 1.0) # #F4B942 Coins / Orders / Makers
const COLOR_CYAN := Color(0.298, 0.788, 0.941, 1.0) # #4CC9F0 Machines / Primary
const COLOR_MINT := Color(0.180, 0.769, 0.714, 1.0) # #2EC4B6 Sorting / Sandbox
const COLOR_AMETHYST := Color(0.702, 0.533, 1.000, 1.0) # #B388FF Recipes
const COLOR_IVORY := Color(0.914, 0.847, 0.651, 1.0) # #E9D8A6 Factory / Power
const COLOR_EMERALD := Color(0.204, 0.827, 0.600, 1.0) # #34D399 Ready / Flowing
const COLOR_AMBER := Color(0.984, 0.749, 0.141, 1.0) # #FBBF24 NEW / Warning
const COLOR_RED := Color(0.973, 0.443, 0.443, 1.0) # #F87171 Delete / Error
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

# Pure math glyphs or "icon:<UiIcon kind>" — zero emojis or banned pictograms
const MACHINE_EMBLEMS_COZY: Dictionary = {
	"core": "HUB",
	"mine_1": "1",
	"seq_generator": "1..n",
	"adder": "+",
	"subtractor": "-",
	"negator": "+/-",
	"multiplier": "x",
	"divider": "/",
	"modulo": "%",
	"power_op": "a^2",
	"root_op": "√",
	"gcd_op": "gcd",
	"splitter": "icon:junction",
	"merger": "2->1",
	"filter": "IF",
	"buffer": "BUF",
	"duplicator": "2x",
	"formula_mk1": "R1",
	"formula_mk2": "R2",
	"formula_mk3": "R3",
	"compute_gen": "icon:power",
	"turret": "AIM",
	"batch_sampler": "AVG",
	"speed_sensor": "/s",
	"flow_tank": "SUM",
	"memory_step": "t-1",
	"belt_blender": "2x2",
	"vault_scrambler": "icon:lock",
}

const MACHINE_EMBLEMS_NERDY: Dictionary = {
	"core": "HUB",
	"mine_1": "1",
	"seq_generator": "ℕ",
	"adder": "+",
	"subtractor": "-",
	"negator": "±",
	"multiplier": "×",
	"divider": "÷",
	"modulo": "%",
	"power_op": "a^b",
	"root_op": "√",
	"gcd_op": "gcd",
	"splitter": "icon:junction",
	"merger": "2->1",
	"filter": "ℙ",
	"buffer": "BUF",
	"duplicator": "2x",
	"formula_mk1": "f1",
	"formula_mk2": "f2",
	"formula_mk3": "f3",
	"compute_gen": "icon:power",
	"turret": "DEF",
	"batch_sampler": "μ",
	"speed_sensor": "Δx",
	"flow_tank": "Σx",
	"memory_step": "z⁻¹",
	"belt_blender": "M2",
	"vault_scrambler": "mod",
}

const STARTER_TIPS: Array[String] = [
	"Connect Miners to an Adder to make 2s for Orders.",
	"Use the dock to build belts, and check Upgrades.",
	"Open Guide anytime to view your Aha! Stickers.",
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

# UI refs — Top Islands
var _root: Control
var _telemetry_island: PanelContainer
var _control_island: PanelContainer
var _actions_island: PanelContainer

var _mode_panel: PanelContainer
var _mode_badge: Label
var _credits_label: Label
var _power_icon: Control
var _compute_label: Label
var _compute_bar: ProgressBar
var _eff_pill: PanelContainer
var _eff_badge: Label

var _speed_buttons: Dictionary = {} # float -> Button
var _pause_icon: Control
var _research_btn: Button
var _research_icon: Control
var _research_label: Label
var _research_bar: ProgressBar

var _guide_btn: Button
var _guide_label: Label
var _blueprints_btn: Button
var _save_btn: Button
var _menu_btn: Button

var _selection_bar: PanelContainer
var _selection_summary_label: Label
var _unseen_unlocks: Dictionary = {} # tool_key -> true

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
var _order_hint_style: StyleBoxFlat
var _order_hint_icon: Control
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
var _tray_collapse_icon: Control
var _tab_buttons: Dictionary = {} # String -> Button
var _tool_cards: Dictionary = {} # String -> Button
var _last_card_count: int = 0
var _last_tabs_width: float = 360.0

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
	_unseen_unlocks.clear()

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

	_build_top_islands()
	_build_starter_tip_banner()
	_build_contract_panel()
	_build_bottom_tray()
	_build_selection_bar()
	_build_toast_stack()
	_build_order_hint_panel()

	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_update_dock_width):
		vp.size_changed.connect(_update_dock_width)


func _make_panel_style(bg: Color = COLOR_BG, border: Color = COLOR_BORDER, radius: int = 10, border_w: int = 1, pad: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	return sb


func _make_island_style(pad_h: int = 8, pad_v: int = 6, border: Color = COLOR_BORDER, radius: int = 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = COLOR_BG
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	sb.shadow_size = 14
	sb.shadow_offset = Vector2(0, 4)
	return sb


func _make_v_divider(h: float = 20.0) -> ColorRect:
	var div := ColorRect.new()
	div.color = COLOR_BORDER
	div.custom_minimum_size = Vector2(1.0, h)
	div.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return div


func _make_centered_icon_btn(icon_kind: String, icon_col: Color, icon_sz: float, btn_size: Vector2, accent: Color = COLOR_HIGHLIGHT, tooltip: String = "") -> Dictionary:
	var btn := Button.new()
	btn.text = ""
	btn.custom_minimum_size = btn_size
	btn.focus_mode = Control.FOCUS_NONE
	if not tooltip.is_empty():
		btn.tooltip_text = tooltip
	_style_button(btn, false, accent)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(center)

	var icon := UiIconScript.make(icon_kind, icon_col, icon_sz)
	center.add_child(icon)
	return {"btn": btn, "icon": icon}


func _style_button(btn: Button, active: bool = false, accent: Color = COLOR_CYAN, locked: bool = false) -> void:
	var active_bg := Color(
		lerpf(COLOR_CARD.r, accent.r, 0.22),
		lerpf(COLOR_CARD.g, accent.g, 0.22),
		lerpf(COLOR_CARD.b, accent.b, 0.22),
		0.98
	)
	var bg := COLOR_CARD_LOCKED if locked else (active_bg if active else COLOR_CARD)
	var border := Color(0.14, 0.18, 0.26, 0.65) if locked else (accent if active else COLOR_BORDER)
	var bw := 1

	var normal := _make_panel_style(bg, border, 7, bw, 4)
	var hover_bg := bg if locked else (active_bg.lightened(0.06) if active else COLOR_CARD_HOVER)
	var hover := _make_panel_style(hover_bg, border if locked else accent, 7, bw, 4)
	var pressed := _make_panel_style(bg.darkened(0.16), accent, 7, bw, 4)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", _make_panel_style(COLOR_CARD_LOCKED, Color(0.14, 0.18, 0.26, 0.5), 7, 1, 4))
	btn.add_theme_color_override("font_color", COLOR_MUTED if locked else COLOR_TEXT)
	btn.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))
	btn.add_theme_color_override("font_disabled_color", Color(0.38, 0.44, 0.54))


func _style_tool_card(btn: Button, active: bool, accent: Color, locked: bool, is_new: bool = false) -> void:
	var active_bg := Color(
		lerpf(COLOR_CARD.r, accent.r, 0.22),
		lerpf(COLOR_CARD.g, accent.g, 0.22),
		lerpf(COLOR_CARD.b, accent.b, 0.22),
		0.98
	)
	var bg := COLOR_CARD_LOCKED if locked else (active_bg if active else COLOR_CARD)

	var normal := StyleBoxFlat.new()
	normal.bg_color = bg
	if locked:
		normal.border_color = Color(0.14, 0.18, 0.26, 0.65)
	elif active:
		normal.border_color = accent
	elif is_new:
		normal.border_color = COLOR_AMBER
	else:
		normal.border_color = COLOR_BORDER
	normal.set_border_width_all(1)
	if active or is_new:
		normal.border_width_top = 2
	normal.set_corner_radius_all(7)
	normal.set_content_margin_all(0)

	var hover := normal.duplicate() as StyleBoxFlat
	if not locked:
		hover.bg_color = active_bg.lightened(0.06) if active else COLOR_CARD_HOVER
		hover.border_color = accent
		hover.set_border_width_all(1)
		hover.border_width_top = 2

	var pressed := hover.duplicate() as StyleBoxFlat
	pressed.bg_color = bg.darkened(0.14)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)


func _build_top_islands() -> void:
	_build_telemetry_island()
	_build_control_island()
	_build_actions_island()


func _build_telemetry_island() -> void:
	_telemetry_island = PanelContainer.new()
	_telemetry_island.name = "TelemetryIsland"
	_telemetry_island.anchor_left = 0.0
	_telemetry_island.anchor_right = 0.0
	_telemetry_island.anchor_top = 0.0
	_telemetry_island.anchor_bottom = 0.0
	_telemetry_island.offset_left = 12.0
	_telemetry_island.offset_top = 10.0
	_telemetry_island.offset_right = 272.0
	_telemetry_island.offset_bottom = 54.0
	_telemetry_island.mouse_filter = Control.MOUSE_FILTER_STOP
	_telemetry_island.add_theme_stylebox_override("panel", _make_island_style(8, 6))
	_root.add_child(_telemetry_island)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 6)
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_telemetry_island.add_child(hbox)

	# Sandbox-only mint pill (hidden in Tycoon)
	_mode_panel = PanelContainer.new()
	_mode_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var mode_sb := _make_panel_style(Color(0.07, 0.19, 0.20, 0.96), COLOR_MINT, 6, 1, 2)
	mode_sb.content_margin_left = 6
	mode_sb.content_margin_right = 6
	_mode_panel.add_theme_stylebox_override("panel", mode_sb)
	hbox.add_child(_mode_panel)

	_mode_badge = Label.new()
	_mode_badge.text = "SANDBOX"
	_mode_badge.add_theme_font_size_override("font_size", 10)
	_mode_badge.add_theme_color_override("font_color", COLOR_MINT)
	_mode_panel.add_child(_mode_badge)
	_mode_panel.visible = false

	# Coins cluster
	var coin_box := HBoxContainer.new()
	coin_box.add_theme_constant_override("separation", 5)
	coin_box.tooltip_text = "Workshop Coins"
	hbox.add_child(coin_box)

	coin_box.add_child(UiIconScript.make("coin", COLOR_GOLD, 14.0))

	_credits_label = Label.new()
	_credits_label.text = "100.0"
	_credits_label.add_theme_font_size_override("font_size", 15)
	_credits_label.add_theme_color_override("font_color", COLOR_GOLD)
	_credits_label.custom_minimum_size = Vector2(62, 0)
	_credits_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	coin_box.add_child(_credits_label)

	hbox.add_child(_make_v_divider(20.0))

	# Power cluster
	var power_box := HBoxContainer.new()
	power_box.add_theme_constant_override("separation", 5)
	power_box.tooltip_text = "Power used / capacity. Stay under capacity for 100% machine speed."
	hbox.add_child(power_box)

	_power_icon = UiIconScript.make("power", COLOR_IVORY, 14.0)
	power_box.add_child(_power_icon)

	_compute_label = Label.new()
	_compute_label.text = "0/50"
	_compute_label.add_theme_font_size_override("font_size", 12)
	_compute_label.add_theme_color_override("font_color", COLOR_TEXT)
	_compute_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	power_box.add_child(_compute_label)

	_compute_bar = ProgressBar.new()
	_compute_bar.custom_minimum_size = Vector2(52, 6)
	_compute_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_compute_bar.show_percentage = false
	_compute_bar.max_value = 50.0
	_compute_bar.value = 0.0
	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = COLOR_RECESSED
	bar_bg.set_corner_radius_all(3)
	_compute_bar.add_theme_stylebox_override("background", bar_bg)
	_compute_bar_fill = StyleBoxFlat.new()
	_compute_bar_fill.bg_color = COLOR_EMERALD
	_compute_bar_fill.set_corner_radius_all(3)
	_compute_bar.add_theme_stylebox_override("fill", _compute_bar_fill)
	power_box.add_child(_compute_bar)

	_eff_pill = PanelContainer.new()
	_eff_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_eff_pill.tooltip_text = "Machine speed efficiency based on available Power."
	_eff_pill_style = _make_panel_style(Color(0.07, 0.22, 0.17), COLOR_EMERALD, 5, 1, 1)
	_eff_pill_style.content_margin_left = 4
	_eff_pill_style.content_margin_right = 4
	_eff_pill.add_theme_stylebox_override("panel", _eff_pill_style)
	power_box.add_child(_eff_pill)

	_eff_badge = Label.new()
	_eff_badge.text = "100%"
	_eff_badge.add_theme_font_size_override("font_size", 10)
	_eff_badge.add_theme_color_override("font_color", COLOR_EMERALD)
	_eff_pill.add_child(_eff_badge)


func _build_control_island() -> void:
	_control_island = PanelContainer.new()
	_control_island.name = "ControlIsland"
	_control_island.anchor_left = 0.5
	_control_island.anchor_right = 0.5
	_control_island.anchor_top = 0.0
	_control_island.anchor_bottom = 0.0
	_control_island.offset_left = -198.0
	_control_island.offset_right = 198.0
	_control_island.offset_top = 10.0
	_control_island.offset_bottom = 54.0
	_control_island.mouse_filter = Control.MOUSE_FILTER_STOP
	_control_island.add_theme_stylebox_override("panel", _make_island_style(8, 6))
	_root.add_child(_control_island)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	_control_island.add_child(hbox)

	# Recessed speed capsule (h: 32, 2px gap)
	var spd_capsule := PanelContainer.new()
	spd_capsule.custom_minimum_size = Vector2(0, 32)
	spd_capsule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var cap_sb := _make_panel_style(COLOR_RECESSED, COLOR_RECESSED_BORDER, 7, 1, 2)
	spd_capsule.add_theme_stylebox_override("panel", cap_sb)
	hbox.add_child(spd_capsule)

	var spd_box := HBoxContainer.new()
	spd_box.add_theme_constant_override("separation", 2)
	spd_capsule.add_child(spd_box)

	var pause_pair := _make_centered_icon_btn("pause", COLOR_TEXT, 11.0, Vector2(32, 26), COLOR_GOLD, "Pause (Space)")
	var pause_btn: Button = pause_pair["btn"] as Button
	_pause_icon = pause_pair["icon"] as Control
	pause_btn.pressed.connect(_on_speed_btn_pressed.bind(0.0))
	spd_box.add_child(pause_btn)
	_speed_buttons[0.0] = pause_btn

	var speeds := [
		[1.0, "1x", "1x Speed"],
		[2.0, "2x", "2x Speed"],
		[4.0, "4x", "4x Speed"],
	]
	for entry in speeds:
		var spd: float = float(entry[0])
		var lbl: String = str(entry[1])
		var tip: String = str(entry[2])
		var btn := Button.new()
		btn.text = lbl
		btn.tooltip_text = tip
		btn.custom_minimum_size = Vector2(32, 26)
		btn.add_theme_font_size_override("font_size", 11)
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(_on_speed_btn_pressed.bind(spd))
		spd_box.add_child(btn)
		_speed_buttons[spd] = btn
	_update_speed_buttons()

	hbox.add_child(_make_v_divider(20.0))

	# Upgrades / Codex button (224..236 x 32) with vector icon + bottom progress bar
	_research_btn = Button.new()
	_research_btn.text = ""
	_research_btn.tooltip_text = "Open Upgrades (T)"
	_research_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_research_btn.custom_minimum_size = Vector2(224, 32)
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
	res_margin.add_theme_constant_override("margin_bottom", 3)
	_research_btn.add_child(res_margin)

	var res_vbox := VBoxContainer.new()
	res_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	res_vbox.add_theme_constant_override("separation", 3)
	res_margin.add_child(res_vbox)

	var res_top := HBoxContainer.new()
	res_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	res_top.add_theme_constant_override("separation", 6)
	res_top.size_flags_vertical = Control.SIZE_EXPAND_FILL
	res_vbox.add_child(res_top)

	_research_icon = UiIconScript.make("upgrade", COLOR_CYAN, 13.0)
	res_top.add_child(_research_icon)

	_research_label = Label.new()
	_research_label.text = "Upgrades"
	_research_label.add_theme_font_size_override("font_size", 11)
	_research_label.add_theme_color_override("font_color", COLOR_TEXT)
	_research_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_research_label.clip_text = true
	_research_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	res_top.add_child(_research_label)

	_research_bar = ProgressBar.new()
	_research_bar.custom_minimum_size = Vector2(0, 3)
	_research_bar.show_percentage = false
	_research_bar.max_value = 1.0
	_research_bar.value = 0.0
	_research_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rbar_bg := StyleBoxFlat.new()
	rbar_bg.bg_color = COLOR_RECESSED
	rbar_bg.set_corner_radius_all(2)
	_research_bar.add_theme_stylebox_override("background", rbar_bg)
	_research_bar_fill = StyleBoxFlat.new()
	_research_bar_fill.bg_color = COLOR_CYAN
	_research_bar_fill.set_corner_radius_all(2)
	_research_bar.add_theme_stylebox_override("fill", _research_bar_fill)
	res_vbox.add_child(_research_bar)


func _build_actions_island() -> void:
	_actions_island = PanelContainer.new()
	_actions_island.name = "ActionsIsland"
	_actions_island.anchor_left = 1.0
	_actions_island.anchor_right = 1.0
	_actions_island.anchor_top = 0.0
	_actions_island.anchor_bottom = 0.0
	_actions_island.offset_left = -364.0
	_actions_island.offset_right = -12.0
	_actions_island.offset_top = 10.0
	_actions_island.offset_bottom = 54.0
	_actions_island.mouse_filter = Control.MOUSE_FILTER_STOP
	_actions_island.add_theme_stylebox_override("panel", _make_island_style(8, 6))
	_root.add_child(_actions_island)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 6)
	_actions_island.add_child(hbox)

	# Guide (104x32)
	_guide_btn = Button.new()
	_guide_btn.text = ""
	_guide_btn.tooltip_text = "Field Guide (G)"
	_guide_btn.custom_minimum_size = Vector2(104, 32)
	_guide_btn.focus_mode = Control.FOCUS_NONE
	_style_button(_guide_btn, false, COLOR_GOLD)
	_guide_btn.pressed.connect(func(): field_guide_requested.emit())
	hbox.add_child(_guide_btn)

	var guide_row := HBoxContainer.new()
	guide_row.set_anchors_preset(Control.PRESET_FULL_RECT)
	guide_row.alignment = BoxContainer.ALIGNMENT_CENTER
	guide_row.add_theme_constant_override("separation", 5)
	guide_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_guide_btn.add_child(guide_row)
	guide_row.add_child(UiIconScript.make("book", COLOR_GOLD, 13.0))

	_guide_label = Label.new()
	_guide_label.text = "Guide 0/12"
	_guide_label.add_theme_font_size_override("font_size", 11)
	_guide_label.add_theme_color_override("font_color", COLOR_TEXT)
	_guide_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	guide_row.add_child(_guide_label)

	# Blueprints (102x32)
	_blueprints_btn = Button.new()
	_blueprints_btn.text = ""
	_blueprints_btn.tooltip_text = "Blueprints (B)"
	_blueprints_btn.custom_minimum_size = Vector2(102, 32)
	_blueprints_btn.focus_mode = Control.FOCUS_NONE
	_style_button(_blueprints_btn, false, COLOR_CYAN)
	_blueprints_btn.pressed.connect(func(): blueprints_requested.emit())
	hbox.add_child(_blueprints_btn)

	var bp_row := HBoxContainer.new()
	bp_row.set_anchors_preset(Control.PRESET_FULL_RECT)
	bp_row.alignment = BoxContainer.ALIGNMENT_CENTER
	bp_row.add_theme_constant_override("separation", 5)
	bp_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blueprints_btn.add_child(bp_row)
	bp_row.add_child(UiIconScript.make("grid", COLOR_CYAN, 13.0))

	var bp_lbl := Label.new()
	bp_lbl.text = "Blueprints"
	bp_lbl.add_theme_font_size_override("font_size", 11)
	bp_lbl.add_theme_color_override("font_color", COLOR_TEXT)
	bp_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bp_row.add_child(bp_lbl)

	# Save (56x32)
	_save_btn = Button.new()
	_save_btn.text = "Save"
	_save_btn.tooltip_text = "Save (Ctrl+S)"
	_save_btn.custom_minimum_size = Vector2(56, 32)
	_save_btn.add_theme_font_size_override("font_size", 11)
	_save_btn.focus_mode = Control.FOCUS_NONE
	_style_button(_save_btn, false, COLOR_MINT)
	_save_btn.pressed.connect(func(): save_requested.emit())
	hbox.add_child(_save_btn)

	# Menu (56x32)
	_menu_btn = Button.new()
	_menu_btn.text = "Menu"
	_menu_btn.tooltip_text = "Main Menu (Esc)"
	_menu_btn.custom_minimum_size = Vector2(56, 32)
	_menu_btn.add_theme_font_size_override("font_size", 11)
	_menu_btn.focus_mode = Control.FOCUS_NONE
	_style_button(_menu_btn, false, COLOR_HIGHLIGHT)
	_menu_btn.pressed.connect(func(): menu_requested.emit())
	hbox.add_child(_menu_btn)


func _build_starter_tip_banner() -> void:
	_tip_banner = PanelContainer.new()
	_tip_banner.name = "StarterTipBanner"
	_tip_banner.anchor_left = 0.5
	_tip_banner.anchor_right = 0.5
	_tip_banner.anchor_top = 0.0
	_tip_banner.anchor_bottom = 0.0
	_tip_banner.offset_left = -190.0
	_tip_banner.offset_right = 190.0
	_tip_banner.offset_top = 62.0
	_tip_banner.offset_bottom = 90.0
	_tip_banner.mouse_filter = Control.MOUSE_FILTER_STOP
	_tip_banner.add_theme_stylebox_override("panel", _make_island_style(10, 4, COLOR_GOLD, 8))
	_root.add_child(_tip_banner)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 7)
	_tip_banner.add_child(hbox)

	hbox.add_child(UiIconScript.make("info", COLOR_GOLD, 13.0))

	_tip_label = Label.new()
	_tip_label.text = STARTER_TIPS[0]
	_tip_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tip_label.add_theme_font_size_override("font_size", 11)
	_tip_label.add_theme_color_override("font_color", COLOR_TEXT)
	_tip_label.clip_text = true
	hbox.add_child(_tip_label)

	var close_pair := _make_centered_icon_btn("close", COLOR_MUTED, 10.0, Vector2(20, 20), COLOR_HIGHLIGHT, "Dismiss tip")
	var dismiss_btn: Button = close_pair["btn"] as Button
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
	_contract_panel.offset_right = 276.0
	_contract_panel.offset_bottom = 406.0
	_contract_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_contract_panel.add_theme_stylebox_override("panel", _make_island_style(8, 8))
	_root.add_child(_contract_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	_contract_panel.add_child(vbox)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 6)
	vbox.add_child(hdr)

	_contract_header_label = Label.new()
	_contract_header_label.text = "ORDERS (0)"
	_contract_header_label.add_theme_font_size_override("font_size", 11)
	_contract_header_label.add_theme_color_override("font_color", COLOR_GOLD)
	_contract_header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(_contract_header_label)

	_contract_toggle_btn = Button.new()
	_contract_toggle_btn.text = "-"
	_contract_toggle_btn.tooltip_text = "Collapse Orders"
	_contract_toggle_btn.custom_minimum_size = Vector2(22, 20)
	_contract_toggle_btn.add_theme_font_size_override("font_size", 11)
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
	_contract_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_contract_list)


func _build_bottom_tray() -> void:
	_tray_panel = PanelContainer.new()
	_tray_panel.name = "BottomTray"
	_tray_panel.anchor_left = 0.5
	_tray_panel.anchor_right = 0.5
	_tray_panel.anchor_top = 1.0
	_tray_panel.anchor_bottom = 1.0
	_tray_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_tray_panel.offset_left = -360.0
	_tray_panel.offset_right = 360.0
	_tray_panel.offset_top = -130.0
	_tray_panel.offset_bottom = -12.0
	_tray_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_tray_panel.add_theme_stylebox_override("panel", _make_island_style(8, 6))
	_root.add_child(_tray_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	_tray_panel.add_child(vbox)

	var header_row := HBoxContainer.new()
	header_row.custom_minimum_size = Vector2(0, 28)
	header_row.add_theme_constant_override("separation", 6)
	vbox.add_child(header_row)

	_tray_tabs_row = HBoxContainer.new()
	_tray_tabs_row.add_theme_constant_override("separation", 5)
	_tray_tabs_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_row.add_child(_tray_tabs_row)

	var collapse_pair := _make_centered_icon_btn("chevron_down", COLOR_MUTED, 12.0, Vector2(28, 28), COLOR_HIGHLIGHT, "Collapse Build Dock")
	_tray_collapse_btn = collapse_pair["btn"] as Button
	_tray_collapse_icon = collapse_pair["icon"] as Control
	_tray_collapse_btn.pressed.connect(_toggle_tray_collapsed)
	header_row.add_child(_tray_collapse_btn)

	_tray_cards_scroll = ScrollContainer.new()
	_tray_cards_scroll.custom_minimum_size = Vector2(0, 72)
	_tray_cards_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(_tray_cards_scroll)

	_tray_cards_row = HBoxContainer.new()
	_tray_cards_row.add_theme_constant_override("separation", 6)
	_tray_cards_scroll.add_child(_tray_cards_row)


func _update_dock_width() -> void:
	if not is_instance_valid(_tray_panel):
		return
	var vp := get_viewport()
	var vp_w := vp.get_visible_rect().size.x if vp != null else 1280.0
	var max_w := minf(920.0, maxf(320.0, vp_w - 24.0))
	var cards_w := 0.0
	if not _tray_collapsed and _last_card_count > 0:
		cards_w = float(_last_card_count) * 128.0 + float(maxi(0, _last_card_count - 1)) * 6.0
	var desired := maxf(_last_tabs_width, cards_w) + 20.0
	var dock_w := clampf(desired, 340.0, max_w)
	_tray_panel.offset_left = -dock_w * 0.5
	_tray_panel.offset_right = dock_w * 0.5


func _build_selection_bar() -> void:
	_selection_bar = PanelContainer.new()
	_selection_bar.name = "SelectionActionBar"
	_selection_bar.anchor_left = 0.5
	_selection_bar.anchor_right = 0.5
	_selection_bar.anchor_top = 1.0
	_selection_bar.anchor_bottom = 1.0
	_selection_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_selection_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_selection_bar.offset_top = -176.0
	_selection_bar.offset_bottom = -138.0
	_selection_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_selection_bar.visible = false
	var sb := _make_island_style(10, 5, COLOR_CYAN, 10)
	sb.bg_color = Color(0.055, 0.086, 0.149, 0.96)
	_selection_bar.add_theme_stylebox_override("panel", sb)
	_root.add_child(_selection_bar)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 6)
	_selection_bar.add_child(hbox)

	_selection_summary_label = Label.new()
	_selection_summary_label.text = "0 machines · 0 belts"
	_selection_summary_label.add_theme_font_size_override("font_size", 12)
	_selection_summary_label.add_theme_color_override("font_color", COLOR_CYAN)
	hbox.add_child(_selection_summary_label)

	var copy_btn := Button.new()
	copy_btn.text = "Copy"
	copy_btn.tooltip_text = "Copy selection (Ctrl+C)"
	copy_btn.custom_minimum_size = Vector2(56, 28)
	copy_btn.add_theme_font_size_override("font_size", 11)
	copy_btn.focus_mode = Control.FOCUS_NONE
	_style_button(copy_btn, false, COLOR_CYAN)
	copy_btn.pressed.connect(func(): selection_copy_requested.emit())
	hbox.add_child(copy_btn)

	var cut_btn := Button.new()
	cut_btn.text = "Cut"
	cut_btn.tooltip_text = "Cut selection (Ctrl+X)"
	cut_btn.custom_minimum_size = Vector2(48, 28)
	cut_btn.add_theme_font_size_override("font_size", 11)
	cut_btn.focus_mode = Control.FOCUS_NONE
	_style_button(cut_btn, false, COLOR_AMBER)
	cut_btn.pressed.connect(func(): selection_cut_requested.emit())
	hbox.add_child(cut_btn)

	var save_bp_btn := Button.new()
	save_bp_btn.text = "Save Blueprint"
	save_bp_btn.tooltip_text = "Save selection as Blueprint (Ctrl+B)"
	save_bp_btn.custom_minimum_size = Vector2(104, 28)
	save_bp_btn.add_theme_font_size_override("font_size", 11)
	save_bp_btn.focus_mode = Control.FOCUS_NONE
	_style_button(save_bp_btn, false, COLOR_EMERALD)
	save_bp_btn.pressed.connect(func(): selection_save_blueprint_requested.emit())
	hbox.add_child(save_bp_btn)

	var del_btn := Button.new()
	del_btn.text = "Delete"
	del_btn.tooltip_text = "Delete selection (Del)"
	del_btn.custom_minimum_size = Vector2(62, 28)
	del_btn.add_theme_font_size_override("font_size", 11)
	del_btn.focus_mode = Control.FOCUS_NONE
	_style_button(del_btn, false, COLOR_RED)
	del_btn.pressed.connect(func(): selection_delete_requested.emit())
	hbox.add_child(del_btn)

	var clear_pair := _make_centered_icon_btn("close", COLOR_MUTED, 12.0, Vector2(28, 28), COLOR_HIGHLIGHT, "Clear selection (Esc)")
	var clear_btn: Button = clear_pair["btn"] as Button
	clear_btn.pressed.connect(func(): selection_clear_requested.emit())
	hbox.add_child(clear_btn)


func _sync_selection_bar_position() -> void:
	if not is_instance_valid(_selection_bar):
		return
	if _tray_collapsed:
		_selection_bar.offset_top = -96.0
		_selection_bar.offset_bottom = -58.0
	else:
		_selection_bar.offset_top = -176.0
		_selection_bar.offset_bottom = -138.0


func set_selection_bar(show_bar: bool, b_count: int, w_count: int) -> void:
	if not is_instance_valid(_selection_bar):
		return
	if not show_bar or (b_count <= 0 and w_count <= 0):
		_selection_bar.visible = false
		return
	var b_word := "machine" if b_count == 1 else "machines"
	var w_word := "belt" if w_count == 1 else "belts"
	if is_instance_valid(_selection_summary_label):
		_selection_summary_label.text = "%d %s · %d %s" % [b_count, b_word, w_count, w_word]
	_sync_selection_bar_position()
	_selection_bar.visible = true


func get_unseen_unlocks() -> Array[String]:
	var keys: Array[String] = []
	for k in _unseen_unlocks.keys():
		if bool(_unseen_unlocks[k]):
			keys.append(str(k))
	keys.sort()
	return keys


func set_unseen_unlocks(keys: Array) -> void:
	_unseen_unlocks.clear()
	for k in keys:
		var s := str(k).strip_edges()
		if not s.is_empty():
			_unseen_unlocks[s] = true
	_rebuild_category_tabs()
	_rebuild_tray_cards()


func _build_toast_stack() -> void:
	_toast_stack = VBoxContainer.new()
	_toast_stack.name = "ToastStack"
	_toast_stack.anchor_left = 0.5
	_toast_stack.anchor_right = 0.5
	_toast_stack.anchor_top = 0.0
	_toast_stack.anchor_bottom = 0.0
	_toast_stack.offset_left = -190.0
	_toast_stack.offset_right = 190.0
	_toast_stack.offset_top = 62.0
	_toast_stack.offset_bottom = 220.0
	_toast_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_stack.add_theme_constant_override("separation", 6)
	_root.add_child(_toast_stack)


func _build_order_hint_panel() -> void:
	_order_hint_panel = PanelContainer.new()
	_order_hint_panel.name = "OrderHintPopover"
	_order_hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_order_hint_panel.visible = false
	_order_hint_panel.z_index = 40
	_order_hint_panel.custom_minimum_size = Vector2(272, 0)
	_order_hint_style = _make_panel_style(Color(0.055, 0.086, 0.149, 0.97), COLOR_AMETHYST, 10, 1, 10)
	_order_hint_style.border_width_left = 3
	_order_hint_style.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	_order_hint_style.shadow_size = 14
	_order_hint_style.shadow_offset = Vector2(0, 4)
	_order_hint_panel.add_theme_stylebox_override("panel", _order_hint_style)
	_root.add_child(_order_hint_panel)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 6)
	_order_hint_panel.add_child(vbox)

	var title_row := HBoxContainer.new()
	title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_row.add_theme_constant_override("separation", 6)
	vbox.add_child(title_row)

	_order_hint_icon = UiIconScript.make("info", COLOR_GOLD, 14.0)
	title_row.add_child(_order_hint_icon)

	_order_hint_title = Label.new()
	_order_hint_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_order_hint_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_order_hint_title.add_theme_font_size_override("font_size", 12)
	_order_hint_title.add_theme_color_override("font_color", COLOR_GOLD)
	title_row.add_child(_order_hint_title)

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

	if _order_hint_style != null:
		_order_hint_style.border_color = accent
	if is_instance_valid(_order_hint_icon):
		_order_hint_icon.set("icon_color", accent.lightened(0.18))

	_order_hint_title.text = str(hd.get("title", c.title))
	_order_hint_title.add_theme_color_override("font_color", accent.lightened(0.18))
	_order_hint_goal.text = str(hd.get("goal", c.description))

	var ex: String = str(hd.get("examples", ""))
	if ex.is_empty():
		_order_hint_examples_pill.visible = false
	else:
		_order_hint_examples_pill.visible = true
		_order_hint_examples.text = "Works: %s" % ex

	var how_to: String = str(hd.get("how_to", ""))
	_order_hint_tip.visible = not how_to.is_empty()
	_order_hint_tip.text = "Tip: %s" % how_to

	_order_hint_panel.visible = true
	_order_hint_panel.size = Vector2(272, 0)

	var vp_size := get_viewport().get_visible_rect().size
	var pos := Vector2(286.0, 66.0)
	if is_instance_valid(_contract_panel) and is_instance_valid(anchor_ctrl):
		var panel_right := _contract_panel.global_position.x + _contract_panel.size.x
		var anchor_y := anchor_ctrl.global_position.y - 10.0
		pos = Vector2(panel_right + 10.0, anchor_y)
	var min_sz := _order_hint_panel.get_combined_minimum_size()
	var w := maxf(272.0, min_sz.x)
	var h := maxf(104.0, min_sz.y)
	var max_y := maxf(66.0, minf(576.0 - h, vp_size.y - h - 144.0))
	pos.x = clampf(pos.x, 12.0, maxf(12.0, vp_size.x - w - 12.0))
	pos.y = clampf(pos.y, 66.0, max_y)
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
			var is_new := _unseen_unlocks.has(str(k))
			_style_tool_card(btn, k == active_tool_key, accent, is_locked, is_new)


func set_blueprint_available(_has_bp: bool, _bp_label: String = "") -> void:
	pass


func _refresh_static_labels() -> void:
	var nerdy := _is_nerdy_mode()
	if is_instance_valid(_save_btn):
		_save_btn.text = "Archive" if nerdy else "Save"
		_save_btn.tooltip_text = "Archive (Ctrl+S)" if nerdy else "Save (Ctrl+S)"
	if is_instance_valid(_research_btn):
		_research_btn.tooltip_text = "Open The Codex (T)" if nerdy else "Open Upgrades (T)"


func _refresh_guide_button() -> void:
	if not is_instance_valid(_guide_label):
		return
	var got := 0
	var total := 12
	if field_guide != null:
		if field_guide.has_method("get_unlocked_count"):
			got = int(field_guide.get_unlocked_count())
		if field_guide.has_method("get_total_count"):
			total = int(field_guide.get_total_count())
	_guide_label.text = "Guide %d/%d" % [got, total]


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
	var is_sandbox := (game_mode == "sandbox")
	if is_instance_valid(_mode_panel):
		_mode_panel.visible = is_sandbox
	if is_instance_valid(_mode_badge):
		_mode_badge.text = "SANDBOX"
	if is_instance_valid(_telemetry_island):
		_telemetry_island.offset_right = 342.0 if is_sandbox else 272.0


func _refresh_credits() -> void:
	if economy_manager == null or not is_instance_valid(_credits_label):
		return
	var next_txt := ("∞ (%.0f)" % economy_manager.credits) if economy_manager.sandbox_free_mode else ("%.1f" % economy_manager.credits)
	if next_txt != _last_credits_text:
		_last_credits_text = next_txt
		_credits_label.text = next_txt


func _refresh_compute() -> void:
	if economy_manager == null or not is_instance_valid(_compute_label):
		return
	var used: float = economy_manager.compute_used
	var cap: float = economy_manager.get_compute_capacity()
	var eff: float = economy_manager.get_compute_efficiency()
	var lbl_txt := "%.0f/%.0f" % [used, cap]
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
	var eff_txt := "%d%%" % pct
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
		if is_instance_valid(_power_icon):
			_power_icon.set("icon_color", COLOR_IVORY if col == COLOR_EMERALD else col)
		_eff_badge.add_theme_color_override("font_color", col)
		if _eff_pill_style != null:
			_eff_pill_style.bg_color = col.darkened(0.76)
			_eff_pill_style.border_color = col


func _get_best_summary_tech() -> TechNode:
	if research_manager == null:
		return null
	if research_manager.has_method("get_best_summary_tech"):
		return research_manager.get_best_summary_tech(economy_manager)
	var best_progress_node: TechNode = null
	var best_ratio := -1.0
	for node in research_manager.get_all_techs():
		if node == null or not research_manager.can_start_tech(node.id):
			continue
		if research_manager.can_complete_tech(node.id, economy_manager):
			return node
		var counts: Array[int] = research_manager.get_tech_progress(node.id)
		var req_count := node.number_requirements.size()
		var ratio := 0.0
		if req_count > 0:
			var sum_r := 0.0
			for i in range(req_count):
				var req: Dictionary = node.number_requirements[i]
				var need := maxi(1, int(req.get("count", 1)))
				var have := counts[i] if i < counts.size() else 0
				sum_r += clampf(float(have) / float(need), 0.0, 1.0)
			ratio = sum_r / float(req_count)
		if ratio > best_ratio:
			best_ratio = ratio
			best_progress_node = node
	return best_progress_node


func _refresh_research_button() -> void:
	if not is_instance_valid(_research_btn) or not is_instance_valid(_research_label):
		return
	var nerdy := _is_nerdy_mode()
	var label_root := "Codex" if nerdy else "Upgrades"
	var unit := "Proofs" if nerdy else "Coins"

	var next_text := ""
	var next_ratio := 0.0
	var next_color := COLOR_CYAN
	var next_active := false
	var style_key := ""

	if research_manager == null:
		next_text = label_root
		next_ratio = 0.0
		style_key = "cyan:0"
		_last_research_active_id = &""
	elif research_manager.sandbox_unlocked:
		next_text = "%s · All Unlocked" % label_root
		next_ratio = 1.0
		next_color = COLOR_MINT
		next_active = false
		style_key = "mint:0"
		_last_research_active_id = &""
	else:
		var node: TechNode = _get_best_summary_tech()
		if node == null:
			next_text = "%s · All Unlocked" % label_root
			next_ratio = 1.0
			next_color = COLOR_MINT
			next_active = false
			style_key = "mint:0"
			_last_research_active_id = &""
		else:
			var can_done: bool = research_manager.can_complete_tech(node.id, economy_manager)
			if can_done:
				var verb := "Prove Ready" if nerdy else "Unlock Ready"
				next_text = "%s: %s" % [verb, node.title]
				next_ratio = 1.0
				next_color = COLOR_EMERALD
				next_active = true
				style_key = "emerald:1"
				_last_research_active_id = &""
			else:
				var counts: Array[int] = research_manager.get_tech_progress(node.id)
				if _last_research_style_key == "cyan:0" and node.id == _last_research_active_id and nerdy == _last_research_nerdy and not node.number_requirements.is_empty() and counts == _last_research_counts:
					return
				_last_research_active_id = node.id
				_last_research_nerdy = nerdy
				_last_research_counts = counts.duplicate()

				var prog_parts: Array[String] = []
				var sum_ratio := 0.0
				var req_count := node.number_requirements.size()
				for i in range(req_count):
					var req: Dictionary = node.number_requirements[i]
					var need := maxi(1, int(req.get("count", 1)))
					var have := counts[i] if i < counts.size() else 0
					sum_ratio += clampf(float(have) / float(need), 0.0, 1.0)
					prog_parts.append("%d/%d" % [have, need])

				if req_count > 0:
					next_ratio = sum_ratio / float(req_count)
				elif economy_manager != null and node.credit_cost > 0.0:
					next_ratio = clampf(economy_manager.credits / node.credit_cost, 0.0, 1.0)
				else:
					next_ratio = 0.0
				var detail := ", ".join(prog_parts) if not prog_parts.is_empty() else ("%.0f %s" % [node.credit_cost, unit])
				next_text = "%s · %s %s" % [label_root, node.title, detail]
				next_color = COLOR_CYAN
				next_active = false
				style_key = "cyan:0"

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
		if is_instance_valid(_research_icon):
			_research_icon.set("icon_color", next_color)
		_research_label.add_theme_color_override("font_color", COLOR_EMERALD if next_active else COLOR_TEXT)
		_style_button(_research_btn, next_active, next_color)


func _refresh_contracts() -> void:
	if economy_manager == null or not is_instance_valid(_contract_list):
		return

	var nerdy := _is_nerdy_mode()
	var completed_count: int = economy_manager.completed_contracts_count
	var active_count: int = economy_manager.active_contracts.size()
	var hdr_text := ("COMMISSIONS (%d)" % active_count) if nerdy else ("ORDERS (%d)" % active_count)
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
		st_lbl.add_theme_font_size_override("font_size", 10)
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

	var card := PanelContainer.new()
	var sb := _make_panel_style(COLOR_CARD, COLOR_BORDER, 7, 1, 7)
	sb.border_width_left = 3
	sb.border_color = accent
	card.add_theme_stylebox_override("panel", sb)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	card.add_child(vbox)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 5)
	vbox.add_child(top)

	var title := Label.new()
	title.text = c.title
	title.add_theme_font_size_override("font_size", 12)
	title.add_theme_color_override("font_color", COLOR_TEXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	top.add_child(title)

	var rew_box := HBoxContainer.new()
	rew_box.add_theme_constant_override("separation", 3)
	top.add_child(rew_box)
	rew_box.add_child(UiIconScript.make("coin", COLOR_GOLD, 11.0))

	var reward := Label.new()
	reward.text = ("%.0f/ea" % c.per_item_credits) if is_standing else ("+%.0f" % c.reward_credits)
	reward.add_theme_color_override("font_color", COLOR_GOLD)
	reward.add_theme_font_size_override("font_size", 11)
	rew_box.add_child(reward)

	var sub := HBoxContainer.new()
	sub.add_theme_constant_override("separation", 5)
	vbox.add_child(sub)

	var badge_pill := PanelContainer.new()
	var pill_sb := _make_panel_style(accent.darkened(0.76), accent, 5, 1, 2)
	pill_sb.content_margin_left = 4
	pill_sb.content_margin_right = 4
	badge_pill.add_theme_stylebox_override("panel", pill_sb)
	sub.add_child(badge_pill)

	var kind_lbl := Label.new()
	kind_lbl.text = badge_text
	kind_lbl.add_theme_font_size_override("font_size", 9)
	kind_lbl.add_theme_color_override("font_color", accent)
	badge_pill.add_child(kind_lbl)

	# Hoverable circle info button (NO tooltip_text so native tooltip never overlaps custom popover)
	var cid: String = c.id
	var info_btn := Button.new()
	info_btn.text = ""
	info_btn.custom_minimum_size = Vector2(20, 20)
	info_btn.focus_mode = Control.FOCUS_NONE
	info_btn.mouse_default_cursor_shape = Control.CURSOR_HELP
	var i_norm := _make_panel_style(accent.darkened(0.76), accent, 10, 1, 0)
	var i_hov := _make_panel_style(accent.darkened(0.45), accent.lightened(0.28), 10, 1, 0)
	info_btn.add_theme_stylebox_override("normal", i_norm)
	info_btn.add_theme_stylebox_override("hover", i_hov)
	info_btn.add_theme_stylebox_override("pressed", i_hov)

	var info_center := CenterContainer.new()
	info_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	info_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_btn.add_child(info_center)
	info_center.add_child(UiIconScript.make("info", accent.lightened(0.25), 11.0, 1.4))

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
		pb.custom_minimum_size = Vector2(0, 5)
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


func _get_unlocked_tool_keys_for_category(cat: String) -> Array[String]:
	var keys: Array[String] = []
	if cat == "Wires":
		keys.append("w:wire:1")
		if _is_unlocked(&"wire_mk2"):
			keys.append("w:wire:2")
		if _is_unlocked(&"wire_mk3"):
			keys.append("w:wire:3")
		if _is_unlocked(&"crossing"):
			keys.append("w:crossing:1")
		keys.append("w:junction:1")
		return keys

	var reg := _get_registry()
	var defs: Array = reg.get_buildings_by_category(cat) if reg != null else []
	for d in defs:
		if not (d is BuildingDefinition):
			continue
		var def: BuildingDefinition = d as BuildingDefinition
		if def.id == &"core":
			continue
		if _is_building_def_unlocked(def):
			keys.append("b:%s" % String(def.id))
	return keys


func _category_has_unseen(cat: String) -> bool:
	if _unseen_unlocks.is_empty():
		return false
	for k in _get_unlocked_tool_keys_for_category(cat):
		if _unseen_unlocks.has(k):
			return true
	return false


func _make_new_pill() -> PanelContainer:
	var pill := PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.984, 0.749, 0.141, 0.24)
	sb.border_color = COLOR_AMBER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 4
	sb.content_margin_right = 4
	sb.content_margin_top = 0
	sb.content_margin_bottom = 0
	pill.add_theme_stylebox_override("panel", sb)

	var lbl := Label.new()
	lbl.text = "NEW"
	lbl.add_theme_font_size_override("font_size", 9)
	lbl.add_theme_color_override("font_color", COLOR_AMBER)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(lbl)
	return pill


func _mark_tool_seen(tool_key: String) -> void:
	if not _unseen_unlocks.has(tool_key):
		return
	_unseen_unlocks.erase(tool_key)
	_rebuild_category_tabs()
	_rebuild_tray_cards()


func _rebuild_category_tabs() -> void:
	if not is_instance_valid(_tray_tabs_row):
		return
	for child in _tray_tabs_row.get_children():
		child.queue_free()
	_tab_buttons.clear()

	var all_cats: Array[String] = BASE_CATEGORIES.duplicate()
	if defense_mode_enabled:
		all_cats.append("Defense")

	var visible_cats: Array[String] = []
	for cat in all_cats:
		if not _get_unlocked_tool_keys_for_category(cat).is_empty():
			visible_cats.append(cat)

	if visible_cats.is_empty():
		visible_cats.append("Wires")

	if not (active_category in visible_cats):
		active_category = visible_cats[0]

	var tabs_total_w := 34.0 # collapse btn + gap
	for cat in visible_cats:
		var has_new := _category_has_unseen(cat)
		var disp := _get_category_display(cat)
		var btn := Button.new()
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 11)
		var cat_col := _get_category_color(cat)
		var is_active := cat == active_category
		var tab_w := 0.0
		if has_new:
			btn.text = ""
			tab_w = maxf(104.0, float(disp.length()) * 7.2 + 48.0)
			btn.custom_minimum_size = Vector2(tab_w, 28)
			var hbox := HBoxContainer.new()
			hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
			hbox.alignment = BoxContainer.ALIGNMENT_CENTER
			hbox.add_theme_constant_override("separation", 5)
			hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
			btn.add_child(hbox)

			var cat_lbl := Label.new()
			cat_lbl.text = disp
			cat_lbl.add_theme_font_size_override("font_size", 11)
			cat_lbl.add_theme_color_override("font_color", COLOR_TEXT)
			cat_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hbox.add_child(cat_lbl)

			hbox.add_child(_make_new_pill())
			_style_button(btn, is_active, cat_col if is_active else COLOR_AMBER)
		else:
			btn.text = disp
			tab_w = maxf(76.0, float(disp.length()) * 7.2 + 22.0)
			btn.custom_minimum_size = Vector2(tab_w, 28)
			_style_button(btn, is_active, cat_col)
		btn.pressed.connect(_on_category_selected.bind(cat))
		_tray_tabs_row.add_child(btn)
		_tab_buttons[cat] = btn
		tabs_total_w += tab_w + 5.0

	_last_tabs_width = tabs_total_w
	_update_dock_width()


func _on_category_selected(cat: String) -> void:
	active_category = cat
	for k in _tab_buttons.keys():
		var btn: Button = _tab_buttons[k] as Button
		if is_instance_valid(btn):
			var k_str := String(k)
			var is_active := k_str == active_category
			var accent := _get_category_color(k_str) if (is_active or not _category_has_unseen(k_str)) else COLOR_AMBER
			_style_button(btn, is_active, accent)
	if _tray_collapsed:
		_toggle_tray_collapsed()
	_rebuild_tray_cards()


func _populate_tool_card(btn: Button, emblem: String, title: String, cost_text: String, show_coin: bool, right_text: String, show_power: bool, right_color: Color, top_right: String, accent: Color, locked: bool, is_new: bool = false) -> void:
	btn.text = ""
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 7)
	margin.add_theme_constant_override("margin_right", 7)
	margin.add_theme_constant_override("margin_top", 5)
	margin.add_theme_constant_override("margin_bottom", 5)
	btn.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 2)
	margin.add_child(vbox)

	var stripe := ColorRect.new()
	stripe.custom_minimum_size = Vector2(0, 2)
	stripe.color = Color(0.18, 0.22, 0.30, 0.55) if locked else (COLOR_AMBER if is_new else Color(accent.r, accent.g, accent.b, 0.90))
	stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(stripe)

	var top_row := HBoxContainer.new()
	top_row.custom_minimum_size = Vector2(0, 18)
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_theme_constant_override("separation", 4)
	vbox.add_child(top_row)

	var emblem_col := COLOR_MUTED if locked else accent
	if emblem.begins_with("icon:"):
		var kind := emblem.substr(5)
		top_row.add_child(UiIconScript.make(kind, emblem_col, 14.0))
		var sp := Control.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_row.add_child(sp)
	else:
		var emb_lbl := Label.new()
		emb_lbl.text = emblem
		emb_lbl.add_theme_font_size_override("font_size", 14)
		emb_lbl.add_theme_color_override("font_color", emblem_col)
		emb_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		emb_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_row.add_child(emb_lbl)

	if is_new and not locked:
		top_row.add_child(_make_new_pill())

	if not top_right.is_empty():
		var fp_lbl := Label.new()
		fp_lbl.text = top_right
		fp_lbl.add_theme_font_size_override("font_size", 9)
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
	bot_row.add_theme_constant_override("separation", 3)
	vbox.add_child(bot_row)

	if show_coin and not locked:
		bot_row.add_child(UiIconScript.make("coin", COLOR_GOLD, 10.0, 1.3))

	var bl_lbl := Label.new()
	bl_lbl.text = cost_text
	bl_lbl.add_theme_font_size_override("font_size", 10)
	bl_lbl.add_theme_color_override("font_color", COLOR_MUTED if locked else COLOR_GOLD)
	bl_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bl_lbl.clip_text = true
	bl_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bot_row.add_child(bl_lbl)

	if not right_text.is_empty():
		if show_power and not locked:
			bot_row.add_child(UiIconScript.make("power", right_color, 10.0, 1.3))
		var br_lbl := Label.new()
		br_lbl.text = right_text
		br_lbl.add_theme_font_size_override("font_size", 10)
		br_lbl.add_theme_color_override("font_color", COLOR_MUTED if locked else right_color)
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
			_add_wire_card("Conduit Mk I", "icon:belt", "wire", 1, true, "1x flow", "Conduit Mk I (F or Shift+Drag)\n1x item flow speed", Color(0.220, 0.741, 0.973))
			if _is_unlocked(&"wire_mk2"):
				_add_wire_card("Gilded Mk II", "icon:belt", "wire", 2, true, "2x flow", "Gilded Conduit Mk II\n2x item flow speed", COLOR_GOLD)
			if _is_unlocked(&"wire_mk3"):
				_add_wire_card("Prismatic Mk III", "icon:belt", "wire", 3, true, "4x flow", "Prismatic Bus Mk III\n4x item flow speed", COLOR_AMETHYST)
			if _is_unlocked(&"crossing"):
				_add_wire_card("Orthogonal Bridge", "icon:bridge", "crossing", 1, true, "Cross", "Orthogonal Bridge (X)\nCross conduits without mixing", COLOR_MINT)
			_add_wire_card("Branch Node", "icon:junction", "junction", 1, true, "Split/Merge", "Branch Node\nSplit or merge streams", COLOR_IVORY)
		else:
			_add_wire_card("Basic Belt", "icon:belt", "wire", 1, true, "1x speed", "Basic Belt (F or Shift+Drag)\n1x item speed", Color(0.220, 0.741, 0.973))
			if _is_unlocked(&"wire_mk2"):
				_add_wire_card("Fast Belt", "icon:belt", "wire", 2, true, "2x speed", "Fast Belt\n2x item speed", COLOR_GOLD)
			if _is_unlocked(&"wire_mk3"):
				_add_wire_card("Turbo Belt", "icon:belt", "wire", 3, true, "4x speed", "Turbo Belt\n4x item speed", COLOR_AMETHYST)
			if _is_unlocked(&"crossing"):
				_add_wire_card("Belt Overpass", "icon:bridge", "crossing", 1, true, "Cross", "Belt Overpass (X)\nCross belts without mixing", COLOR_MINT)
			_add_wire_card("Belt Junction", "icon:junction", "junction", 1, true, "Split/Merge", "Belt Junction\nSplit or merge belts", COLOR_IVORY)
		_last_card_count = _tool_cards.size()
		_update_dock_width()
		return

	var reg := _get_registry()
	var defs: Array = reg.get_buildings_by_category(active_category) if reg != null else []
	var cat_accent := _get_category_color(active_category)
	var emblems := MACHINE_EMBLEMS_NERDY if nerdy else MACHINE_EMBLEMS_COZY

	for d in defs:
		if not (d is BuildingDefinition):
			continue
		var def: BuildingDefinition = d as BuildingDefinition
		if def.id == &"core":
			continue
		if not _is_building_def_unlocked(def):
			continue
		var tool_key := "b:%s" % String(def.id)
		var is_new := _unseen_unlocks.has(tool_key)
		var emblem := str(emblems.get(String(def.id), "#"))
		var nn: Variant = def.get("nerdy_name")
		var card_title := def.display_name
		var tip_extra := ("\n(%s)" % str(nn)) if (nerdy and nn != null and not str(nn).is_empty()) else ""

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(128, 68)
		btn.focus_mode = Control.FOCUS_NONE
		btn.set_meta("locked", false)
		btn.set_meta("accent", cat_accent)

		var is_free := (economy_manager != null and economy_manager.sandbox_free_mode) or def.build_cost_credits <= 0.0
		var cost_str := "Free" if is_free else ("%.0f" % def.build_cost_credits)
		var power_col := COLOR_EMERALD if def.compute_draw < 0.0 else COLOR_CYAN
		var flux_str := ("+%.0f" % -def.compute_draw) if def.compute_draw < 0.0 else ("%.1f" % def.compute_draw)
		var fp_str := "%dx%d" % [def.footprint.x, def.footprint.y]

		_populate_tool_card(btn, emblem, card_title, cost_str, not is_free, flux_str, true, power_col, fp_str, cat_accent, false, is_new)
		btn.tooltip_text = "%s%s\n%s" % [card_title, tip_extra, def.description]
		var captured_key := tool_key
		var captured_id := def.id
		btn.pressed.connect(func():
			_mark_tool_seen(captured_key)
			building_tool_selected.emit(captured_id)
		)

		_style_tool_card(btn, tool_key == active_tool_key, cat_accent, false, is_new)
		_tray_cards_row.add_child(btn)
		_tool_cards[tool_key] = btn

	_last_card_count = _tool_cards.size()
	_update_dock_width()


func _add_wire_card(label: String, emblem: String, kind: String, tier: int, unlocked: bool, subtitle: String, tip: String, accent: Color) -> void:
	if not unlocked:
		return
	var tool_key := "w:%s:%d" % [kind, tier]
	var is_new := _unseen_unlocks.has(tool_key)
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(128, 68)
	btn.focus_mode = Control.FOCUS_NONE
	btn.tooltip_text = tip
	btn.set_meta("locked", false)
	btn.set_meta("accent", accent)
	_populate_tool_card(btn, emblem, label, "Free", false, subtitle, false, COLOR_CYAN, "T%d" % tier, accent, false, is_new)
	var captured_key := tool_key
	btn.pressed.connect(func():
		_mark_tool_seen(captured_key)
		wire_tool_selected.emit(kind, tier)
	)
	_style_tool_card(btn, tool_key == active_tool_key, accent, false, is_new)
	_tray_cards_row.add_child(btn)
	_tool_cards[tool_key] = btn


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
	_contract_toggle_btn.text = "+" if _contracts_collapsed else "-"
	_contract_toggle_btn.tooltip_text = "Expand Orders" if _contracts_collapsed else "Collapse Orders"
	_contract_panel.offset_bottom = 102.0 if _contracts_collapsed else 406.0
	if _contracts_collapsed:
		_hide_order_hint()


func _toggle_tray_collapsed() -> void:
	_tray_collapsed = not _tray_collapsed
	_tray_cards_scroll.visible = not _tray_collapsed
	if is_instance_valid(_tray_collapse_icon):
		_tray_collapse_icon.set("icon_kind", "chevron_up" if _tray_collapsed else "chevron_down")
	if is_instance_valid(_tray_collapse_btn):
		_tray_collapse_btn.tooltip_text = "Expand Build Dock" if _tray_collapsed else "Collapse Build Dock"
	_tray_panel.offset_top = -50.0 if _tray_collapsed else -130.0
	_update_dock_width()
	_sync_selection_bar_position()


func _on_speed_btn_pressed(spd: float) -> void:
	current_speed = spd
	_update_speed_buttons()
	speed_selected.emit(spd)


func _update_speed_buttons() -> void:
	for spd in _speed_buttons.keys():
		var btn: Button = _speed_buttons[spd] as Button
		if is_instance_valid(btn):
			var is_cur := is_equal_approx(float(spd), current_speed)
			var is_pause := is_zero_approx(float(spd))
			var accent := COLOR_GOLD if is_pause else COLOR_CYAN
			_style_button(btn, is_cur, accent)
			if is_pause and is_instance_valid(_pause_icon):
				_pause_icon.set("icon_color", COLOR_GOLD if is_cur else COLOR_TEXT)


func push_toast(text: String, level: String = "info") -> void:
	if not is_instance_valid(_toast_stack):
		return
	while _toast_stack.get_child_count() >= 3:
		var oldest := _toast_stack.get_child(0)
		_toast_stack.remove_child(oldest)
		oldest.queue_free()

	var accent := COLOR_CYAN
	var icon_kind := "info"
	match level:
		"success":
			accent = COLOR_EMERALD
			icon_kind = "check"
		"warning":
			accent = COLOR_AMBER
			icon_kind = "warn"
		"error":
			accent = COLOR_RED
			icon_kind = "close"

	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := _make_island_style(10, 7, COLOR_BORDER, 8)
	sb.bg_color = Color(0.055, 0.086, 0.149, 0.96)
	sb.border_width_left = 3
	sb.border_color = accent
	panel.add_theme_stylebox_override("panel", sb)

	var hbox := HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_theme_constant_override("separation", 8)
	panel.add_child(hbox)

	hbox.add_child(UiIconScript.make(icon_kind, accent, 14.0))

	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 12)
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
		push_toast("Commission Proved! +%.0f Proofs" % reward, "success")
	else:
		push_toast("Order Complete! +%.0f Coins" % reward, "success")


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

	# Mark newly unlocked buildings & belts with NEW indicator in Tycoon mode (skip Sandbox mass-unlock)
	if game_mode != "sandbox" and tech_id != &"t0_basics" and research_manager != null and not research_manager.sandbox_unlocked:
		var node: TechNode = research_manager.get_tech(tech_id)
		if node != null:
			for b_id in node.unlocks_buildings:
				var s := String(b_id)
				match s:
					"wire_mk1", "core":
						pass
					"wire_mk2":
						_unseen_unlocks["w:wire:2"] = true
					"wire_mk3":
						_unseen_unlocks["w:wire:3"] = true
					"crossing":
						_unseen_unlocks["w:crossing:1"] = true
					_:
						_unseen_unlocks["b:%s" % s] = true

	_refresh_research_button()
	_rebuild_category_tabs()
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
