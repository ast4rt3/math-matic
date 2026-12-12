class_name TechTreeModal
extends Control

signal closed()

# Canonical Mathematical Atelier Palette
const COLOR_OVERLAY := Color(0.020, 0.032, 0.060, 0.84)
const COLOR_FLOOR := Color(0.043, 0.067, 0.118, 1.0) # #0B111E
const COLOR_BG := Color(0.055, 0.086, 0.149, 0.97) # #0E1626
const COLOR_CARD := Color(0.078, 0.122, 0.200, 0.96) # #141F33
const COLOR_CARD_LOCKED := Color(0.047, 0.071, 0.118, 0.82) # #0C121E
const COLOR_BORDER := Color(0.165, 0.231, 0.345, 0.92) # #2A3B58
const COLOR_HIGHLIGHT := Color(0.243, 0.337, 0.494, 0.92) # #3E567E

const COLOR_GOLD := Color(0.957, 0.725, 0.259, 1.0) # #F4B942
const COLOR_CYAN := Color(0.298, 0.788, 0.941, 1.0) # #4CC9F0
const COLOR_MINT := Color(0.180, 0.769, 0.714, 1.0) # #2EC4B6
const COLOR_AMETHYST := Color(0.702, 0.533, 1.000, 1.0) # #B388FF
const COLOR_IVORY := Color(0.914, 0.847, 0.651, 1.0) # #E9D8A6
const COLOR_EMERALD := Color(0.204, 0.827, 0.600, 1.0) # #34D399
const COLOR_SLATE := Color(0.32, 0.44, 0.62, 1.0)
const COLOR_DIM := Color(0.18, 0.24, 0.34, 0.85)
const COLOR_TEXT := Color(0.929, 0.949, 0.980, 1.0) # #EDF2FA
const COLOR_MUTED := Color(0.545, 0.608, 0.706, 1.0) # #8B9BB4

const CARD_SIZE := Vector2(236.0, 168.0)
const COL_SPACING := 284.0
const ROW_SPACING := 194.0
const CANVAS_PAD := Vector2(30.0, 58.0)

const TIER_HEADERS_COZY: Array[Dictionary] = [
	{"col": 0, "title": "STAGE 1 · GARAGE", "color": COLOR_GOLD},
	{"col": 1, "title": "STAGE 2 · BAKERY", "color": COLOR_CYAN},
	{"col": 2, "title": "STAGE 3 · WORKSHOP", "color": COLOR_MINT},
	{"col": 3, "title": "STAGE 4 · PLANT", "color": COLOR_AMETHYST},
	{"col": 4, "title": "STAGE 5 · FLOW MILL", "color": COLOR_IVORY},
	{"col": 5, "title": "STAGE 6 · PRISM WORKS", "color": COLOR_EMERALD},
]

const TIER_HEADERS_NERDY: Array[Dictionary] = [
	{"col": 0, "title": "TIER 0 · AXIOMS", "color": COLOR_GOLD},
	{"col": 1, "title": "TIER I · ARITHMETIC", "color": COLOR_CYAN},
	{"col": 2, "title": "TIER II · SYNTHESIS", "color": COLOR_MINT},
	{"col": 3, "title": "TIER III · ANALYSIS", "color": COLOR_AMETHYST},
	{"col": 4, "title": "TIER IV · DYNAMICS", "color": COLOR_IVORY},
	{"col": 5, "title": "TIER V · PRISM MASTERY", "color": COLOR_EMERALD},
]

const STAGE_BADGES_COZY: Array[String] = ["S1", "S2", "S3", "S4", "S5", "S6"]
const ROMAN_TIERS: Array[String] = ["0", "I", "II", "III", "IV", "V"]

var economy_manager: EconomyManager = null
var research_manager: ResearchManager = null

var _ui_built: bool = false
var _connected_events: bool = false
var _title_label: Label = null
var _subtitle_label: Label = null
var _legend_done_label: Label = null
var _legend_active_label: Label = null
var _credits_label: Label = null
var _graph_root: Control = null
var _dag_canvas: _DagCanvas = null
var _cards_layer: Control = null


class _DagCanvas extends Control:
	var edges: Array[Dictionary] = []
	var nerdy_mode: bool = false

	func _draw() -> void:
		var sz := size
		if sz.x <= 1.0 or sz.y <= 1.0:
			return

		# Deep blueprint backing plate
		draw_rect(Rect2(Vector2.ZERO, sz), COLOR_FLOOR, true)

		# Faint blueprint drafting grid (32px minor, 128px major)
		var minor_col := Color(0.11, 0.17, 0.27, 0.34)
		var major_col := Color(0.16, 0.25, 0.39, 0.50)
		var x := 0.0
		while x <= sz.x:
			var is_maj := int(round(x)) % 128 == 0
			draw_line(Vector2(x, 0.0), Vector2(x, sz.y), major_col if is_maj else minor_col, 1.0)
			x += 32.0
		var y := 0.0
		while y <= sz.y:
			var is_maj := int(round(y)) % 128 == 0
			draw_line(Vector2(0.0, y), Vector2(sz.x, y), major_col if is_maj else minor_col, 1.0)
			y += 32.0

		# Stage / Tier Column Headers + subtle vertical separators
		var font := ThemeDB.fallback_font
		var headers := TIER_HEADERS_NERDY if nerdy_mode else TIER_HEADERS_COZY
		for th in headers:
			var col_i: int = int(th["col"])
			var cx: float = CANVAS_PAD.x + float(col_i) * COL_SPACING
			var h_col: Color = th["color"]
			var h_rect := Rect2(Vector2(cx, 12.0), Vector2(CARD_SIZE.x, 30.0))
			draw_rect(h_rect, Color(0.055, 0.086, 0.149, 0.88), true)
			draw_rect(h_rect, Color(h_col.r, h_col.g, h_col.b, 0.55), false, 1.0)
			draw_line(Vector2(cx, 12.0), Vector2(cx + CARD_SIZE.x, 12.0), h_col, 2.2)
			if font != null:
				draw_string(font, Vector2(cx + 10.0, 31.0), str(th["title"]), HORIZONTAL_ALIGNMENT_LEFT, CARD_SIZE.x - 16.0, 11, h_col)
			if col_i > 0:
				var sep_x := cx - (COL_SPACING - CARD_SIZE.x) * 0.5
				draw_line(Vector2(sep_x, 10.0), Vector2(sep_x, sz.y - 12.0), Color(0.24, 0.34, 0.50, 0.22), 1.0)

		# Glowing orthogonal connection lines with directional nodes
		for e in edges:
			var from_pt: Vector2 = e["from"]
			var to_pt: Vector2 = e["to"]
			var col: Color = e["color"]
			var w: float = float(e.get("width", 2.2))
			var glow: bool = bool(e.get("glow", false))
			var mid_x: float = (from_pt.x + to_pt.x) * 0.5
			var p1 := Vector2(mid_x, from_pt.y)
			var p2 := Vector2(mid_x, to_pt.y)
			var pts := PackedVector2Array([from_pt, p1, p2, to_pt])

			if glow:
				var glow_col := Color(col.r, col.g, col.b, 0.22)
				draw_polyline(pts, glow_col, w + 4.5, true)

			draw_polyline(pts, col, w, true)

			# Source & bend directional nodes
			draw_circle(from_pt, 3.6, col)
			draw_circle(p1, 2.4, col)
			draw_circle(p2, 2.4, col)

			# Crisp arrowhead pointing right into target theorem card
			var tip := to_pt
			var ah := PackedVector2Array([
				tip,
				tip + Vector2(-9.0, -5.0),
				tip + Vector2(-6.5, 0.0),
				tip + Vector2(-9.0, 5.0),
			])
			draw_colored_polygon(ah, col)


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
			events.tech_unlocked.connect(_on_tech_event)
			events.research_progress_changed.connect(_on_tech_event)
			events.credits_changed.connect(_on_credits_event)
			if events.has_signal("nerdy_mode_changed"):
				events.connect("nerdy_mode_changed", _on_nerdy_mode_changed)
		if research_manager != null and not research_manager.active_tech_changed.is_connected(_on_active_changed):
			research_manager.active_tech_changed.connect(_on_active_changed)


func open_modal() -> void:
	visible = true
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

	name = "TechTreeModal"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = COLOR_OVERLAY
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 26)
	margin.add_theme_constant_override("margin_right", 26)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_bottom", 22)
	add_child(margin)

	var frame := PanelContainer.new()
	var frame_sb := _make_style(COLOR_BG, COLOR_BORDER, 12, 1, 16)
	frame_sb.border_width_top = 3
	frame_sb.border_color = COLOR_GOLD
	frame_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.52)
	frame_sb.shadow_size = 24
	frame.add_theme_stylebox_override("panel", frame_sb)
	margin.add_child(frame)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	frame.add_child(vbox)

	# Header
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 14)
	vbox.add_child(hdr)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 1)
	hdr.add_child(title_box)

	_title_label = Label.new()
	_title_label.text = "★ WORKSHOP UPGRADES"
	_title_label.add_theme_font_size_override("font_size", 22)
	_title_label.add_theme_color_override("font_color", COLOR_GOLD)
	title_box.add_child(_title_label)

	_subtitle_label = Label.new()
	_subtitle_label.text = "Track goals, ship requested numbers to your Delivery Box, and unlock new workshop gizmos."
	_subtitle_label.add_theme_font_size_override("font_size", 11)
	_subtitle_label.add_theme_color_override("font_color", COLOR_MUTED)
	title_box.add_child(_subtitle_label)

	var legend_row := HBoxContainer.new()
	legend_row.add_theme_constant_override("separation", 10)
	hdr.add_child(legend_row)
	_legend_done_label = _add_legend_chip(legend_row, "● Unlocked", COLOR_EMERALD)
	_legend_active_label = _add_legend_chip(legend_row, "● Tracking", COLOR_CYAN)
	_add_legend_chip(legend_row, "● Available", COLOR_HIGHLIGHT)
	_add_legend_chip(legend_row, "● Locked", COLOR_MUTED)

	var proof_pill := PanelContainer.new()
	proof_pill.add_theme_stylebox_override("panel", _make_style(COLOR_FLOOR, Color(0.957, 0.725, 0.259, 0.55), 8, 1, 7))
	hdr.add_child(proof_pill)

	_credits_label = Label.new()
	_credits_label.text = "◉ 100.0 Coins"
	_credits_label.add_theme_font_size_override("font_size", 16)
	_credits_label.add_theme_color_override("font_color", COLOR_GOLD)
	proof_pill.add_child(_credits_label)

	var close_btn := Button.new()
	close_btn.text = "Close [Esc]"
	close_btn.custom_minimum_size = Vector2(106, 36)
	close_btn.focus_mode = Control.FOCUS_NONE
	_style_btn(close_btn, false, COLOR_CYAN)
	close_btn.pressed.connect(close_modal)
	hdr.add_child(close_btn)

	vbox.add_child(HSeparator.new())

	# Scrollable DAG viewport
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	_graph_root = Control.new()
	_graph_root.name = "GraphRoot"
	_graph_root.custom_minimum_size = Vector2(
		CANVAS_PAD.x * 2.0 + COL_SPACING * 5.0 + CARD_SIZE.x,
		CANVAS_PAD.y + 32.0 + ROW_SPACING * 3.0 + CARD_SIZE.y
	)
	scroll.add_child(_graph_root)

	_dag_canvas = _DagCanvas.new()
	_dag_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dag_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_graph_root.add_child(_dag_canvas)

	_cards_layer = Control.new()
	_cards_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cards_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_graph_root.add_child(_cards_layer)


func _add_legend_chip(parent: HBoxContainer, label_text: String, col: Color) -> Label:
	var lbl := Label.new()
	lbl.text = label_text
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", col)
	parent.add_child(lbl)
	return lbl


func rebuild() -> void:
	if research_manager == null or not is_instance_valid(_cards_layer):
		return
	var nerdy := _is_nerdy_mode()
	_update_header_copy(nerdy)
	_update_header_credits()

	for child in _cards_layer.get_children():
		child.queue_free()

	var techs: Array[TechNode] = research_manager.get_all_techs()
	var pos_by_id: Dictionary = {} # StringName -> Vector2
	var max_col: int = 5
	var max_row: int = 3

	for node in techs:
		if node == null:
			continue
		max_col = maxi(max_col, int(ceil(node.grid_pos.x)))
		max_row = maxi(max_row, int(ceil(node.grid_pos.y)))
		var card_pos := Vector2(
			CANVAS_PAD.x + node.grid_pos.x * COL_SPACING,
			CANVAS_PAD.y + node.grid_pos.y * ROW_SPACING
		)
		pos_by_id[node.id] = card_pos
		var card := _create_tech_card(node, nerdy)
		card.position = card_pos
		card.size = CARD_SIZE
		_cards_layer.add_child(card)

	if is_instance_valid(_graph_root):
		_graph_root.custom_minimum_size = Vector2(
			CANVAS_PAD.x * 2.0 + COL_SPACING * float(max_col) + CARD_SIZE.x,
			CANVAS_PAD.y + 32.0 + ROW_SPACING * float(max_row) + CARD_SIZE.y
		)

	var edges: Array[Dictionary] = []
	for node in techs:
		if node == null or not pos_by_id.has(node.id):
			continue
		var dst_pos: Vector2 = pos_by_id[node.id]
		var dst_pt := Vector2(dst_pos.x, dst_pos.y + CARD_SIZE.y * 0.5)
		var dst_unlocked := research_manager.is_tech_unlocked(node.id)
		var dst_active := research_manager.active_tech_id == node.id

		for prereq in node.prerequisites:
			if not pos_by_id.has(prereq):
				continue
			var src_pos: Vector2 = pos_by_id[prereq]
			var src_pt := Vector2(src_pos.x + CARD_SIZE.x, src_pos.y + CARD_SIZE.y * 0.5)
			var src_unlocked := research_manager.is_tech_unlocked(prereq)

			var col := COLOR_DIM
			var width := 2.0
			var glow := false
			if dst_unlocked and src_unlocked:
				col = COLOR_EMERALD
				width = 2.8
				glow = true
			elif dst_active and src_unlocked:
				col = COLOR_CYAN
				width = 2.8
				glow = true
			elif src_unlocked:
				col = COLOR_HIGHLIGHT
				width = 2.2
			edges.append({
				"from": src_pt,
				"to": dst_pt,
				"color": col,
				"width": width,
				"glow": glow,
			})

	_dag_canvas.nerdy_mode = nerdy
	_dag_canvas.edges = edges
	_dag_canvas.queue_redraw()


func _create_tech_card(node: TechNode, nerdy: bool = false) -> PanelContainer:
	var unlocked := research_manager.is_tech_unlocked(node.id)
	var is_active := research_manager.active_tech_id == node.id
	var available := research_manager.can_start_tech(node.id)
	var can_complete := research_manager.can_complete_tech(node.id, economy_manager)

	var border := COLOR_DIM
	var bg := COLOR_CARD_LOCKED
	var top_w := 1
	if unlocked:
		border = COLOR_EMERALD
		bg = Color(0.065, 0.165, 0.145, 0.96)
		top_w = 3
	elif is_active:
		border = COLOR_CYAN
		bg = Color(0.065, 0.145, 0.220, 0.98)
		top_w = 3
	elif available:
		border = COLOR_HIGHLIGHT
		bg = COLOR_CARD
		top_w = 2

	var card := PanelContainer.new()
	card.custom_minimum_size = CARD_SIZE
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var card_sb := _make_style(bg, border, 10, 2 if (unlocked or is_active) else 1, 9)
	card_sb.border_width_top = top_w
	card.add_theme_stylebox_override("panel", card_sb)
	card.tooltip_text = node.description

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 5)
	card.add_child(vbox)

	# Top line: Stage/Tier Pill + Upgrade Title
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 6)
	vbox.add_child(hdr)

	var badge_str := ROMAN_TIERS[clampi(node.tier, 0, ROMAN_TIERS.size() - 1)] if nerdy else STAGE_BADGES_COZY[clampi(node.tier, 0, STAGE_BADGES_COZY.size() - 1)]
	var tier_pill := PanelContainer.new()
	tier_pill.add_theme_stylebox_override("panel", _make_style(border.darkened(0.75), border, 5, 1, 3))
	hdr.add_child(tier_pill)

	var tier_lbl := Label.new()
	tier_lbl.text = badge_str
	tier_lbl.add_theme_font_size_override("font_size", 10)
	tier_lbl.add_theme_color_override("font_color", border)
	tier_pill.add_child(tier_lbl)

	var title := Label.new()
	title.text = node.title
	title.add_theme_font_size_override("font_size", 12)
	title.add_theme_color_override("font_color", COLOR_TEXT if (unlocked or available) else COLOR_MUTED)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	hdr.add_child(title)

	# Unlocks summary
	var unlocks_txt := _summarize_unlocks(node, nerdy)
	var u_lbl := Label.new()
	u_lbl.text = unlocks_txt
	u_lbl.add_theme_font_size_override("font_size", 10)
	u_lbl.add_theme_color_override("font_color", COLOR_MUTED)
	u_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	u_lbl.max_lines_visible = 2
	u_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(u_lbl)

	# Delivery requirements
	var counts: Array[int] = research_manager.get_tech_progress(node.id)
	for i in range(node.number_requirements.size()):
		var req: Dictionary = node.number_requirements[i]
		var need: int = maxi(1, int(req.get("count", 1)))
		var have: int = need if unlocked else (counts[i] if i < counts.size() else 0)
		var r_lbl_txt := str(req.get("label", req.get("target", "#")))

		var r_row := HBoxContainer.new()
		r_row.add_theme_constant_override("separation", 6)
		vbox.add_child(r_row)

		var rl := Label.new()
		rl.text = "%s: %d/%d" % [r_lbl_txt, have, need]
		rl.add_theme_font_size_override("font_size", 10)
		rl.add_theme_color_override("font_color", COLOR_EMERALD if have >= need else COLOR_TEXT)
		r_row.add_child(rl)

		var pb := ProgressBar.new()
		pb.custom_minimum_size = Vector2(60, 8)
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pb.show_percentage = false
		pb.max_value = float(need)
		pb.value = float(mini(have, need))
		var pbg := StyleBoxFlat.new()
		pbg.bg_color = COLOR_FLOOR
		pbg.set_corner_radius_all(3)
		pb.add_theme_stylebox_override("background", pbg)
		var fill := StyleBoxFlat.new()
		fill.bg_color = COLOR_EMERALD if have >= need else COLOR_CYAN
		fill.set_corner_radius_all(3)
		pb.add_theme_stylebox_override("fill", fill)
		r_row.add_child(pb)

	# Action row
	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 6)
	vbox.add_child(act_row)

	var coin_sym := "◈" if nerdy else "◉"

	if unlocked:
		var done_lbl := Label.new()
		done_lbl.text = "✓ PROVED" if nerdy else "✓ UNLOCKED"
		done_lbl.add_theme_font_size_override("font_size", 11)
		done_lbl.add_theme_color_override("font_color", COLOR_EMERALD)
		done_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		done_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		act_row.add_child(done_lbl)
	elif available:
		var reqs_met := research_manager.are_number_requirements_met(node.id)
		if not reqs_met:
			var track_btn := Button.new()
			if nerdy:
				track_btn.text = "★ Studying" if is_active else "Study Theorem"
			else:
				track_btn.text = "★ Tracking" if is_active else "Track Goal"
			track_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			track_btn.add_theme_font_size_override("font_size", 11)
			track_btn.focus_mode = Control.FOCUS_NONE
			_style_btn(track_btn, is_active, COLOR_CYAN)
			track_btn.pressed.connect(func():
				research_manager.set_active_tech(node.id)
				rebuild()
			)
			act_row.add_child(track_btn)

			var cost_tag := Label.new()
			cost_tag.text = "%s %.0f" % [coin_sym, node.credit_cost]
			cost_tag.add_theme_font_size_override("font_size", 11)
			cost_tag.add_theme_color_override("font_color", COLOR_GOLD)
			act_row.add_child(cost_tag)
		else:
			var unlock_btn := Button.new()
			var verb := "Prove" if nerdy else "Unlock"
			unlock_btn.text = "%s (%s %.0f)" % [verb, coin_sym, node.credit_cost] if node.credit_cost > 0.0 else ("%s (Free)" % verb)
			unlock_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			unlock_btn.disabled = not can_complete
			unlock_btn.add_theme_font_size_override("font_size", 11)
			unlock_btn.focus_mode = Control.FOCUS_NONE
			_style_btn(unlock_btn, can_complete, COLOR_EMERALD)
			unlock_btn.pressed.connect(func():
				if research_manager.try_complete_tech(node.id, economy_manager):
					rebuild()
			)
			act_row.add_child(unlock_btn)
	else:
		var lock_lbl := Label.new()
		lock_lbl.text = "Locked  ·  %s %.0f" % [coin_sym, node.credit_cost]
		lock_lbl.add_theme_font_size_override("font_size", 11)
		lock_lbl.add_theme_color_override("font_color", COLOR_MUTED)
		lock_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lock_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		act_row.add_child(lock_lbl)

	return card


func _summarize_unlocks(node: TechNode, nerdy: bool = false) -> String:
	var parts: Array[String] = []
	var reg: Node = get_tree().root.get_node_or_null("GameRegistry") if is_inside_tree() and get_tree() != null else null
	var wire_names := {
		"wire_mk1": "Conduit Mk I" if nerdy else "Basic Belt",
		"wire_mk2": "Gilded Conduit Mk II" if nerdy else "Fast Belt",
		"wire_mk3": "Prismatic Bus Mk III" if nerdy else "Turbo Belt",
		"crossing": "Orthogonal Bridge" if nerdy else "Belt Overpass",
	}
	for b in node.unlocks_buildings:
		var b_str := String(b)
		if wire_names.has(b_str):
			parts.append(wire_names[b_str])
		elif reg != null and reg.has_method("get_building"):
			var bdef = reg.get_building(b)
			if bdef != null:
				var nn: Variant = bdef.get("nerdy_name")
				var label_name: String = str(nn) if (nerdy and nn != null and not str(nn).is_empty()) else str(bdef.display_name)
				parts.append(label_name)
			else:
				parts.append(b_str.replace("_", " ").capitalize())
		else:
			parts.append(b_str.replace("_", " ").capitalize())
	if not node.unlocks_digits.is_empty():
		var ds: Array[String] = []
		for d in node.unlocks_digits:
			ds.append("−1" if int(d) == -1 else str(d))
		parts.append(("Axioms: " if nerdy else "Numbers: ") + ",".join(ds))
	if not node.unlocks_formula_ops.is_empty():
		if nerdy:
			var ops: Array[String] = []
			for i in range(mini(node.unlocks_formula_ops.size(), 4)):
				ops.append(String(node.unlocks_formula_ops[i]))
			var tail := "…" if node.unlocks_formula_ops.size() > 4 else ""
			parts.append("Ops: " + " ".join(ops) + tail)
		else:
			var first_op := String(node.unlocks_formula_ops[0])
			if first_op in ["==", "!=", "<", "<=", ">", ">="]:
				parts.append("+ Compare Blocks")
			elif first_op in ["/", "%"]:
				parts.append("+ Slice & Leftover Blocks")
			elif first_op in ["^", "sqrt", "abs", "gcd"]:
				parts.append("+ Boost & Un-Square Blocks")
			elif first_op in ["log", "ln", "exp", "sin", "cos", "if"]:
				parts.append("+ Wave, Shrink & Smart Blocks")
			else:
				parts.append("+%d Recipe Blocks" % node.unlocks_formula_ops.size())
	for k in node.global_modifiers.keys():
		match str(k):
			"wire_speed_mult":
				parts.append(("Conduit ×%.2f" if nerdy else "Belts ×%.2f") % float(node.global_modifiers[k]))
			"compute_bonus":
				parts.append(("+%.0f Φ" if nerdy else "+%.0f ⚡ Power") % float(node.global_modifiers[k]))
			"market_price_mult":
				parts.append(("Proofs ×%.2f" if nerdy else "Coins ×%.2f") % float(node.global_modifiers[k]))
			"standing_orders":
				if bool(node.global_modifiers[k]):
					parts.append("Standing Proofs" if nerdy else "Auto-Sell Orders")
			"contract_slots":
				parts.append(("+%d Commission" if nerdy else "+%d Order Slot") % int(node.global_modifiers[k]))
			"formula_complexity_cap":
				parts.append(("Cap %d" if nerdy else "Recipe Size %d") % int(node.global_modifiers[k]))
	return " · ".join(parts) if not parts.is_empty() else node.description


func _update_header_copy(nerdy: bool) -> void:
	if is_instance_valid(_title_label):
		_title_label.text = "THE CODEX OF THEOREMS" if nerdy else "★ WORKSHOP UPGRADES"
	if is_instance_valid(_subtitle_label):
		_subtitle_label.text = "Study theorems, deliver required proofs to the Origin Nexus, and advance your Analytical Factory." if nerdy else "Track goals, ship requested numbers to your Delivery Hub, and unlock new workshop gizmos."
	if is_instance_valid(_legend_done_label):
		_legend_done_label.text = "● Proved" if nerdy else "● Unlocked"
	if is_instance_valid(_legend_active_label):
		_legend_active_label.text = "● Studying" if nerdy else "● Tracking"


func _update_header_credits() -> void:
	if economy_manager == null or not is_instance_valid(_credits_label):
		return
	var nerdy := _is_nerdy_mode()
	var sym := "◈" if nerdy else "◉"
	var unit := "Proofs" if nerdy else "Coins"
	if economy_manager.sandbox_free_mode:
		_credits_label.text = "%s ∞ %s" % [sym, unit]
	else:
		_credits_label.text = "%s %.1f %s" % [sym, economy_manager.credits, unit]


func _on_nerdy_mode_changed(_enabled: bool) -> void:
	if visible:
		rebuild()


func _on_active_changed(_tech_id: StringName) -> void:
	if visible:
		rebuild()


func _on_tech_event(_tech_id: StringName) -> void:
	if visible:
		rebuild()


func _on_credits_event(_credits: float, _delta: float) -> void:
	if visible:
		_update_header_credits()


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
		lerpf(COLOR_CARD.r, accent.r, 0.24),
		lerpf(COLOR_CARD.g, accent.g, 0.24),
		lerpf(COLOR_CARD.b, accent.b, 0.24),
		0.98
	)
	var bg := active_bg if active else COLOR_CARD
	var border := accent if active else COLOR_HIGHLIGHT
	btn.add_theme_stylebox_override("normal", _make_style(bg, border, 7, 2 if active else 1, 6))
	btn.add_theme_stylebox_override("hover", _make_style(bg.lightened(0.08), accent, 7, 2, 6))
	btn.add_theme_stylebox_override("pressed", _make_style(bg.darkened(0.15), accent, 7, 2, 6))
	btn.add_theme_stylebox_override("disabled", _make_style(COLOR_CARD_LOCKED, COLOR_DIM, 7, 1, 6))
	btn.add_theme_color_override("font_color", COLOR_TEXT)
	btn.add_theme_color_override("font_disabled_color", COLOR_MUTED)


func _get_events() -> Node:
	if not is_inside_tree():
		return null
	var tree := get_tree()
	if tree != null and tree.root != null:
		return tree.root.get_node_or_null("GameEvents")
	return null


func _is_nerdy_mode() -> bool:
	if not is_inside_tree():
		return false
	var tree := get_tree()
	if tree != null and tree.root != null:
		var sm := tree.root.get_node_or_null("SaveManager")
		if sm != null and sm.get("nerdy_mode") != null:
			return bool(sm.get("nerdy_mode"))
	return false
