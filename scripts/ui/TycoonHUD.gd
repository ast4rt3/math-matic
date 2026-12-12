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

const COLOR_BG := Color(0.08, 0.10, 0.14, 0.94)
const COLOR_CARD := Color(0.12, 0.15, 0.21, 0.96)
const COLOR_CARD_HOVER := Color(0.17, 0.22, 0.30, 0.98)
const COLOR_CARD_LOCKED := Color(0.09, 0.10, 0.13, 0.80)
const COLOR_BORDER := Color(0.24, 0.30, 0.40, 0.90)
const COLOR_CYAN := Color(0.22, 0.86, 0.98, 1.0)
const COLOR_EMERALD := Color(0.22, 0.86, 0.56, 1.0)
const COLOR_AMBER := Color(0.96, 0.72, 0.24, 1.0)
const COLOR_RED := Color(0.94, 0.34, 0.38, 1.0)
const COLOR_TEXT := Color(0.92, 0.95, 0.99, 1.0)
const COLOR_MUTED := Color(0.60, 0.67, 0.78, 1.0)

const BASE_CATEGORIES: Array[String] = ["Sources", "Operators", "Routing", "Formulas", "Utility", "Wires"]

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
var _mode_badge: Label
var _credits_label: Label
var _compute_label: Label
var _compute_bar: ProgressBar
var _eff_badge: Label
var _speed_buttons: Dictionary = {} # float -> Button
var _research_btn: Button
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
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_build_top_bar()
	_build_contract_panel()
	_build_bottom_tray()
	_build_toast_stack()


func _make_panel_style(bg: Color = COLOR_BG, border: Color = COLOR_BORDER, radius: int = 6, border_w: int = 1, pad: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	return sb


func _style_button(btn: Button, active: bool = false, accent: Color = COLOR_CYAN, locked: bool = false) -> void:
	var bg := COLOR_CARD_LOCKED if locked else (Color(0.11, 0.27, 0.35, 0.98) if active else COLOR_CARD)
	var border := Color(0.20, 0.22, 0.28, 0.65) if locked else (accent if active else COLOR_BORDER)
	var bw := 2 if active else 1

	var normal := _make_panel_style(bg, border, 6, bw, 6)
	var hover := _make_panel_style(bg if locked else COLOR_CARD_HOVER, border if locked else accent, 6, bw, 6)
	var pressed := _make_panel_style(bg.darkened(0.15), accent, 6, bw, 6)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", _make_panel_style(COLOR_CARD_LOCKED, Color(0.2, 0.22, 0.26, 0.5), 6, 1, 6))
	btn.add_theme_color_override("font_color", COLOR_MUTED if locked else COLOR_TEXT)
	btn.add_theme_color_override("font_hover_color", COLOR_TEXT)
	btn.add_theme_color_override("font_disabled_color", Color(0.42, 0.46, 0.54))


func _build_top_bar() -> void:
	var bar := PanelContainer.new()
	bar.name = "TopBar"
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.custom_minimum_size = Vector2(0, 48)
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	bar.add_theme_stylebox_override("panel", _make_panel_style(COLOR_BG, COLOR_BORDER, 0, 1, 6))
	_root.add_child(bar)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
	bar.add_child(hbox)

	# Mode badge
	var mode_panel := PanelContainer.new()
	mode_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.10, 0.22, 0.30), COLOR_CYAN, 5, 1, 5))
	hbox.add_child(mode_panel)
	_mode_badge = Label.new()
	_mode_badge.text = "TYCOON"
	_mode_badge.add_theme_font_size_override("font_size", 13)
	_mode_badge.add_theme_color_override("font_color", COLOR_CYAN)
	mode_panel.add_child(_mode_badge)

	# Credits
	_credits_label = Label.new()
	_credits_label.text = "$100.0"
	_credits_label.add_theme_font_size_override("font_size", 18)
	_credits_label.add_theme_color_override("font_color", COLOR_EMERALD)
	_credits_label.custom_minimum_size = Vector2(92, 0)
	hbox.add_child(_credits_label)

	# Compute display
	var cu_box := HBoxContainer.new()
	cu_box.add_theme_constant_override("separation", 6)
	hbox.add_child(cu_box)

	_compute_label = Label.new()
	_compute_label.text = "CU 0/50"
	_compute_label.add_theme_font_size_override("font_size", 13)
	_compute_label.add_theme_color_override("font_color", COLOR_TEXT)
	cu_box.add_child(_compute_label)

	_compute_bar = ProgressBar.new()
	_compute_bar.custom_minimum_size = Vector2(84, 14)
	_compute_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_compute_bar.show_percentage = false
	_compute_bar.max_value = 50.0
	_compute_bar.value = 0.0
	cu_box.add_child(_compute_bar)

	_eff_badge = Label.new()
	_eff_badge.text = "100%"
	_eff_badge.add_theme_font_size_override("font_size", 13)
	_eff_badge.add_theme_color_override("font_color", COLOR_EMERALD)
	cu_box.add_child(_eff_badge)

	# Speed buttons
	var spd_box := HBoxContainer.new()
	spd_box.add_theme_constant_override("separation", 4)
	hbox.add_child(spd_box)
	var speeds := [
		[0.0, "|| 0x"],
		[1.0, "1x"],
		[2.0, "2x"],
		[4.0, "4x"],
	]
	for entry in speeds:
		var spd: float = float(entry[0])
		var lbl: String = str(entry[1])
		var btn := Button.new()
		btn.text = lbl
		btn.custom_minimum_size = Vector2(44, 32)
		btn.add_theme_font_size_override("font_size", 13)
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(_on_speed_btn_pressed.bind(spd))
		spd_box.add_child(btn)
		_speed_buttons[spd] = btn
	_update_speed_buttons()

	# Research tracker button
	_research_btn = Button.new()
	_research_btn.text = "Research: None [T]"
	_research_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_research_btn.custom_minimum_size = Vector2(160, 32)
	_research_btn.clip_text = true
	_research_btn.add_theme_font_size_override("font_size", 13)
	_research_btn.focus_mode = Control.FOCUS_NONE
	_style_button(_research_btn, false, COLOR_CYAN)
	_research_btn.pressed.connect(func(): tech_tree_requested.emit())
	hbox.add_child(_research_btn)

	# Blueprint Copy / Paste
	_bp_copy_btn = Button.new()
	_bp_copy_btn.text = "Copy"
	_bp_copy_btn.tooltip_text = "Copy selected building config (Ctrl+C)"
	_bp_copy_btn.custom_minimum_size = Vector2(56, 32)
	_bp_copy_btn.add_theme_font_size_override("font_size", 12)
	_bp_copy_btn.focus_mode = Control.FOCUS_NONE
	_style_button(_bp_copy_btn)
	_bp_copy_btn.pressed.connect(func(): blueprint_copy_requested.emit())
	hbox.add_child(_bp_copy_btn)

	_bp_paste_btn = Button.new()
	_bp_paste_btn.text = "Paste"
	_bp_paste_btn.tooltip_text = "Paste copied blueprint (Ctrl+V)"
	_bp_paste_btn.custom_minimum_size = Vector2(58, 32)
	_bp_paste_btn.add_theme_font_size_override("font_size", 12)
	_bp_paste_btn.focus_mode = Control.FOCUS_NONE
	_bp_paste_btn.disabled = true
	_style_button(_bp_paste_btn)
	_bp_paste_btn.pressed.connect(func(): blueprint_paste_requested.emit())
	hbox.add_child(_bp_paste_btn)

	# Save button
	var save_btn := Button.new()
	save_btn.text = "Save"
	save_btn.tooltip_text = "Save game to slot_1 (Ctrl+S)"
	save_btn.custom_minimum_size = Vector2(56, 32)
	save_btn.add_theme_font_size_override("font_size", 12)
	save_btn.focus_mode = Control.FOCUS_NONE
	_style_button(save_btn, false, COLOR_EMERALD)
	save_btn.pressed.connect(func(): save_requested.emit())
	hbox.add_child(save_btn)

	# Menu button
	var menu_btn := Button.new()
	menu_btn.text = "Menu"
	menu_btn.custom_minimum_size = Vector2(56, 32)
	menu_btn.add_theme_font_size_override("font_size", 12)
	menu_btn.focus_mode = Control.FOCUS_NONE
	_style_button(menu_btn)
	menu_btn.pressed.connect(func(): menu_requested.emit())
	hbox.add_child(menu_btn)


func _build_contract_panel() -> void:
	_contract_panel = PanelContainer.new()
	_contract_panel.name = "ContractPanel"
	_contract_panel.anchor_left = 0.0
	_contract_panel.anchor_top = 0.0
	_contract_panel.anchor_right = 0.0
	_contract_panel.anchor_bottom = 0.0
	_contract_panel.offset_left = 10.0
	_contract_panel.offset_top = 56.0
	_contract_panel.offset_right = 290.0
	_contract_panel.offset_bottom = 400.0
	_contract_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_contract_panel.add_theme_stylebox_override("panel", _make_panel_style(COLOR_BG, COLOR_BORDER, 8, 1, 8))
	_root.add_child(_contract_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	_contract_panel.add_child(vbox)

	var hdr := HBoxContainer.new()
	vbox.add_child(hdr)

	_contract_header_label = Label.new()
	_contract_header_label.text = "CONTRACTS"
	_contract_header_label.add_theme_font_size_override("font_size", 13)
	_contract_header_label.add_theme_color_override("font_color", COLOR_CYAN)
	_contract_header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(_contract_header_label)

	_contract_toggle_btn = Button.new()
	_contract_toggle_btn.text = "−"
	_contract_toggle_btn.custom_minimum_size = Vector2(26, 22)
	_contract_toggle_btn.focus_mode = Control.FOCUS_NONE
	_style_button(_contract_toggle_btn)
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
	_tray_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_tray_panel.offset_top = -132.0
	_tray_panel.offset_bottom = 0.0
	_tray_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_tray_panel.add_theme_stylebox_override("panel", _make_panel_style(COLOR_BG, COLOR_BORDER, 0, 1, 6))
	_root.add_child(_tray_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	_tray_panel.add_child(vbox)

	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 6)
	vbox.add_child(header_row)

	_tray_tabs_row = HBoxContainer.new()
	_tray_tabs_row.add_theme_constant_override("separation", 4)
	_tray_tabs_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_row.add_child(_tray_tabs_row)

	_demolish_quick_btn = Button.new()
	_demolish_quick_btn.text = "Demolish"
	_demolish_quick_btn.custom_minimum_size = Vector2(88, 28)
	_demolish_quick_btn.add_theme_font_size_override("font_size", 12)
	_demolish_quick_btn.focus_mode = Control.FOCUS_NONE
	_style_button(_demolish_quick_btn, false, COLOR_RED)
	_demolish_quick_btn.pressed.connect(func(): delete_tool_selected.emit())
	header_row.add_child(_demolish_quick_btn)

	_tray_collapse_btn = Button.new()
	_tray_collapse_btn.text = "▼"
	_tray_collapse_btn.custom_minimum_size = Vector2(32, 28)
	_tray_collapse_btn.focus_mode = Control.FOCUS_NONE
	_style_button(_tray_collapse_btn)
	_tray_collapse_btn.pressed.connect(_toggle_tray_collapsed)
	header_row.add_child(_tray_collapse_btn)

	_tray_cards_scroll = ScrollContainer.new()
	_tray_cards_scroll.custom_minimum_size = Vector2(0, 86)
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
	_toast_stack.offset_left = -210.0
	_toast_stack.offset_right = 210.0
	_toast_stack.offset_top = 56.0
	_toast_stack.offset_bottom = 260.0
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
			var accent: Color = COLOR_RED if k == "delete" else COLOR_CYAN
			_style_button(btn, k == active_tool_key, accent, is_locked)
	if is_instance_valid(_demolish_quick_btn):
		_style_button(_demolish_quick_btn, active_tool_key == "delete", COLOR_RED)


func set_blueprint_available(has_bp: bool, bp_label: String = "") -> void:
	if not is_instance_valid(_bp_paste_btn):
		return
	_bp_paste_btn.disabled = not has_bp
	_bp_paste_btn.text = "Paste" if not has_bp else ("Paste: %s" % bp_label.left(8))
	_style_button(_bp_paste_btn, has_bp, COLOR_AMBER)


func _refresh_mode_badge() -> void:
	if not is_instance_valid(_mode_badge):
		return
	if game_mode == "sandbox":
		_mode_badge.text = "SANDBOX"
		_mode_badge.add_theme_color_override("font_color", COLOR_EMERALD)
	else:
		_mode_badge.text = "TYCOON"
		_mode_badge.add_theme_color_override("font_color", COLOR_CYAN)


func _refresh_credits() -> void:
	if economy_manager == null or not is_instance_valid(_credits_label):
		return
	if economy_manager.sandbox_free_mode:
		_credits_label.text = "$∞ (%.0f)" % economy_manager.credits
	else:
		_credits_label.text = "$%.1f" % economy_manager.credits


func _refresh_compute() -> void:
	if economy_manager == null or not is_instance_valid(_compute_label):
		return
	var used: float = economy_manager.compute_used
	var cap: float = economy_manager.get_compute_capacity()
	var eff: float = economy_manager.get_compute_efficiency()
	_compute_label.text = "CU %.0f/%.0f" % [used, cap]
	_compute_bar.max_value = maxf(1.0, cap)
	_compute_bar.value = minf(used, cap)
	_eff_badge.text = "%d%%" % int(round(eff * 100.0))

	var fill := StyleBoxFlat.new()
	fill.set_corner_radius_all(3)
	if eff < 0.7:
		fill.bg_color = COLOR_RED
		_eff_badge.add_theme_color_override("font_color", COLOR_RED)
	elif used > cap * 0.85:
		fill.bg_color = COLOR_AMBER
		_eff_badge.add_theme_color_override("font_color", COLOR_AMBER)
	else:
		fill.bg_color = COLOR_EMERALD
		_eff_badge.add_theme_color_override("font_color", COLOR_EMERALD)
	_compute_bar.add_theme_stylebox_override("fill", fill)


func _refresh_research_button() -> void:
	if not is_instance_valid(_research_btn):
		return
	if research_manager == null:
		_research_btn.text = "Tech Tree [T]"
		return
	if research_manager.sandbox_unlocked:
		_research_btn.text = "Tech Tree: All Unlocked [T]"
		_style_button(_research_btn, false, COLOR_EMERALD)
		return

	var active_id: StringName = research_manager.active_tech_id
	if active_id == &"":
		_research_btn.text = "Research: Select Tech [T]"
		_style_button(_research_btn, false, COLOR_AMBER)
		return

	var node: TechNode = research_manager.get_tech(active_id)
	if node == null:
		_research_btn.text = "Research [T]"
		return

	var can_done: bool = research_manager.can_complete_tech(active_id, economy_manager)
	if can_done:
		_research_btn.text = "UNLOCK READY: %s ($%.0f) [T]" % [node.title, node.credit_cost]
		_style_button(_research_btn, true, COLOR_EMERALD)
		return

	var prog_parts: Array[String] = []
	var counts: Array[int] = research_manager.get_tech_progress(active_id)
	for i in range(node.number_requirements.size()):
		var req: Dictionary = node.number_requirements[i]
		var lbl := str(req.get("label", req.get("target", "#")))
		var need := int(req.get("count", 0))
		var have := counts[i] if i < counts.size() else 0
		prog_parts.append("%s %d/%d" % [lbl, have, need])
	var detail := ", ".join(prog_parts) if not prog_parts.is_empty() else "$%.0f" % node.credit_cost
	_research_btn.text = "Research: %s (%s) [T]" % [node.title, detail]
	_style_button(_research_btn, true, COLOR_CYAN)


func _refresh_contracts() -> void:
	if economy_manager == null or not is_instance_valid(_contract_list):
		return
	for child in _contract_list.get_children():
		child.queue_free()

	_contract_header_label.text = "CONTRACTS (%d done)" % economy_manager.completed_contracts_count

	for c in economy_manager.active_contracts:
		if c == null:
			continue
		_contract_list.add_child(_create_contract_card(c, false))

	if not economy_manager.standing_orders.is_empty():
		var st_lbl := Label.new()
		st_lbl.text = "STANDING ORDERS"
		st_lbl.add_theme_font_size_override("font_size", 11)
		st_lbl.add_theme_color_override("font_color", COLOR_AMBER)
		_contract_list.add_child(st_lbl)
		for s in economy_manager.standing_orders:
			if s == null:
				continue
			_contract_list.add_child(_create_contract_card(s, true))


func _create_contract_card(c: ContractData, is_standing: bool) -> Control:
	var card := PanelContainer.new()
	var border := COLOR_AMBER if is_standing else COLOR_BORDER
	card.add_theme_stylebox_override("panel", _make_panel_style(COLOR_CARD, border, 6, 1, 6))

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 3)
	card.add_child(vbox)

	var top := HBoxContainer.new()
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
		reward.text = "$%.0f/ea" % c.per_item_credits
		reward.add_theme_color_override("font_color", COLOR_AMBER)
	else:
		reward.text = "+$%.0f" % c.reward_credits
		reward.add_theme_color_override("font_color", COLOR_EMERALD)
	reward.add_theme_font_size_override("font_size", 12)
	top.add_child(reward)

	var sub := HBoxContainer.new()
	vbox.add_child(sub)

	var kind_lbl := Label.new()
	kind_lbl.text = c.kind.to_upper()
	kind_lbl.add_theme_font_size_override("font_size", 10)
	kind_lbl.add_theme_color_override("font_color", COLOR_CYAN if not is_standing else COLOR_AMBER)
	sub.add_child(kind_lbl)

	var prog_lbl := Label.new()
	prog_lbl.text = c.get_progress_text()
	prog_lbl.add_theme_font_size_override("font_size", 11)
	prog_lbl.add_theme_color_override("font_color", COLOR_MUTED)
	prog_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	prog_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub.add_child(prog_lbl)

	if not is_standing:
		var pb := ProgressBar.new()
		pb.custom_minimum_size = Vector2(0, 8)
		pb.show_percentage = false
		pb.max_value = 1.0
		pb.value = c.get_progress_ratio()
		var fill := StyleBoxFlat.new()
		fill.bg_color = COLOR_CYAN if c.kind != "rate" else COLOR_AMBER
		fill.set_corner_radius_all(2)
		pb.add_theme_stylebox_override("fill", fill)
		vbox.add_child(pb)

	return card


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
		btn.text = cat
		btn.custom_minimum_size = Vector2(78, 28)
		btn.add_theme_font_size_override("font_size", 12)
		btn.focus_mode = Control.FOCUS_NONE
		_style_button(btn, cat == active_category, COLOR_CYAN)
		btn.pressed.connect(_on_category_selected.bind(cat))
		_tray_tabs_row.add_child(btn)
		_tab_buttons[cat] = btn


func _on_category_selected(cat: String) -> void:
	active_category = cat
	for k in _tab_buttons.keys():
		var btn: Button = _tab_buttons[k] as Button
		if is_instance_valid(btn):
			_style_button(btn, k == active_category, COLOR_CYAN)
	if _tray_collapsed:
		_toggle_tray_collapsed()
	_rebuild_tray_cards()


func _rebuild_tray_cards() -> void:
	if not is_instance_valid(_tray_cards_row):
		return
	for child in _tray_cards_row.get_children():
		child.queue_free()
	_tool_cards.clear()

	if active_category == "Wires":
		_add_wire_card("Wire Mk1", "wire", 1, true, "", "1x speed [W]")
		_add_wire_card("Wire Mk2", "wire", 2, _is_unlocked(&"wire_mk2"), "t2_conduits", "2x speed")
		_add_wire_card("Wire Mk3", "wire", 3, _is_unlocked(&"wire_mk3"), "t4_quantum_bus", "4x speed")
		_add_wire_card("Crossing", "crossing", 1, _is_unlocked(&"crossing"), "t1_logistics", "Bridge [X]")
		_add_wire_card("Junction", "junction", 1, true, "", "Merge node")
		_add_delete_card()
		return

	var reg := _get_registry()
	var defs: Array = reg.get_buildings_by_category(active_category) if reg != null else []
	for d in defs:
		if not (d is BuildingDefinition):
			continue
		var def: BuildingDefinition = d as BuildingDefinition
		if def.id == &"core":
			continue
		var unlocked := _is_building_def_unlocked(def)
		var tool_key := "b:%s" % String(def.id)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(132, 78)
		btn.focus_mode = Control.FOCUS_NONE
		btn.set_meta("locked", not unlocked)

		var cost_str := "FREE" if (economy_manager != null and economy_manager.sandbox_free_mode) else "$%.0f" % def.build_cost_credits
		var cu_str := "+%.0f CU" % (-def.compute_draw) if def.compute_draw < 0.0 else "%.1f CU" % def.compute_draw
		if unlocked:
			btn.text = "%s\n%s  •  %s\n%dx%d" % [def.display_name, cost_str, cu_str, def.footprint.x, def.footprint.y]
			btn.tooltip_text = def.description
			btn.pressed.connect(func(): building_tool_selected.emit(def.id))
		else:
			var req_name := _get_tech_title(def.required_tech)
			btn.text = "%s\n[LOCKED]\n%s" % [def.display_name, req_name]
			btn.tooltip_text = "Requires research: %s\n%s" % [req_name, def.description]
			btn.pressed.connect(func():
				push_toast("Unlock '%s' in Tech Tree [T]" % req_name, "warning")
			)

		btn.add_theme_font_size_override("font_size", 11)
		_style_button(btn, tool_key == active_tool_key, COLOR_CYAN, not unlocked)
		_tray_cards_row.add_child(btn)
		_tool_cards[tool_key] = btn


func _add_wire_card(label: String, kind: String, tier: int, unlocked: bool, req_tech_id: String, subtitle: String) -> void:
	var tool_key := "w:%s:%d" % [kind, tier]
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(124, 78)
	btn.focus_mode = Control.FOCUS_NONE
	btn.set_meta("locked", not unlocked)
	btn.add_theme_font_size_override("font_size", 11)
	if unlocked:
		btn.text = "%s\n%s\nFree" % [label, subtitle]
		btn.pressed.connect(func(): wire_tool_selected.emit(kind, tier))
	else:
		var req_title := _get_tech_title(StringName(req_tech_id))
		btn.text = "%s\n[LOCKED]\n%s" % [label, req_title]
		btn.pressed.connect(func():
			push_toast("Unlock '%s' in Tech Tree [T]" % req_title, "warning")
		)
	_style_button(btn, tool_key == active_tool_key, COLOR_CYAN, not unlocked)
	_tray_cards_row.add_child(btn)
	_tool_cards[tool_key] = btn


func _add_delete_card() -> void:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(118, 78)
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 11)
	btn.text = "Demolish\nWires & Mach.\n75% Refund"
	btn.pressed.connect(func(): delete_tool_selected.emit())
	_style_button(btn, active_tool_key == "delete", COLOR_RED, false)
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
	_contract_panel.offset_bottom = 96.0 if _contracts_collapsed else 400.0


func _toggle_tray_collapsed() -> void:
	_tray_collapsed = not _tray_collapsed
	_tray_cards_scroll.visible = not _tray_collapsed
	_tray_collapse_btn.text = "▲" if _tray_collapsed else "▼"
	_tray_panel.offset_top = -44.0 if _tray_collapsed else -132.0


func _on_speed_btn_pressed(spd: float) -> void:
	current_speed = spd
	_update_speed_buttons()
	speed_selected.emit(spd)


func _update_speed_buttons() -> void:
	for spd in _speed_buttons.keys():
		var btn: Button = _speed_buttons[spd] as Button
		if is_instance_valid(btn):
			var is_cur := is_equal_approx(float(spd), current_speed)
			var accent := COLOR_AMBER if is_zero_approx(float(spd)) else COLOR_CYAN
			_style_button(btn, is_cur, accent)


func push_toast(text: String, level: String = "info") -> void:
	if not is_instance_valid(_toast_stack):
		return
	while _toast_stack.get_child_count() >= 5:
		_toast_stack.get_child(0).queue_free()

	var accent := COLOR_CYAN
	match level:
		"success":
			accent = COLOR_EMERALD
		"warning":
			accent = COLOR_AMBER
		"error":
			accent = COLOR_RED

	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.09, 0.12, 0.17, 0.95), accent, 6, 2, 8))

	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", COLOR_TEXT)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(lbl)

	_toast_stack.add_child(panel)

	var tw := create_tween()
	tw.tween_interval(3.0)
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
	push_toast("Contract Complete! +$%.0f Credits" % reward, "success")


func _on_research_progress_changed(_tech_id: StringName) -> void:
	_refresh_research_button()


func _on_active_tech_changed(_tech_id: StringName) -> void:
	_refresh_research_button()


func _on_tech_unlocked(tech_id: StringName) -> void:
	var title := _get_tech_title(tech_id)
	push_toast("Research Unlocked: %s" % title, "success")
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
