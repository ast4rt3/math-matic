class_name TechTreeModal
extends Control

signal closed()

const COLOR_OVERLAY := Color(0.02, 0.03, 0.05, 0.82)
const COLOR_BG := Color(0.08, 0.10, 0.14, 0.98)
const COLOR_EMERALD := Color(0.22, 0.86, 0.56, 1.0)
const COLOR_CYAN := Color(0.22, 0.86, 0.98, 1.0)
const COLOR_SLATE := Color(0.45, 0.56, 0.72, 1.0)
const COLOR_DIM := Color(0.22, 0.25, 0.32, 0.85)
const COLOR_AMBER := Color(0.96, 0.72, 0.24, 1.0)
const COLOR_TEXT := Color(0.92, 0.95, 0.99, 1.0)
const COLOR_MUTED := Color(0.60, 0.67, 0.78, 1.0)

const CARD_SIZE := Vector2(228.0, 162.0)
const COL_SPACING := 272.0
const ROW_SPACING := 188.0
const CANVAS_PAD := Vector2(28.0, 24.0)

var economy_manager: EconomyManager = null
var research_manager: ResearchManager = null

var _ui_built: bool = false
var _connected_events: bool = false
var _credits_label: Label = null
var _dag_canvas: _DagCanvas = null
var _cards_layer: Control = null


class _DagCanvas extends Control:
	var edges: Array[Dictionary] = []

	func _draw() -> void:
		for e in edges:
			var from_pt: Vector2 = e["from"]
			var to_pt: Vector2 = e["to"]
			var col: Color = e["color"]
			var w: float = float(e.get("width", 2.0))
			var mid_x: float = (from_pt.x + to_pt.x) * 0.5
			var p1 := Vector2(mid_x, from_pt.y)
			var p2 := Vector2(mid_x, to_pt.y)
			draw_line(from_pt, p1, col, w, true)
			draw_line(p1, p2, col, w, true)
			draw_line(p2, to_pt, col, w, true)
			# Small arrowhead pointing right into target card
			var tip := to_pt
			var ah := PackedVector2Array([
				tip,
				tip + Vector2(-8.0, -4.5),
				tip + Vector2(-8.0, 4.5),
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
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = COLOR_OVERLAY
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)

	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", _make_style(COLOR_BG, COLOR_CYAN, 10, 2, 14))
	margin.add_child(frame)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	frame.add_child(vbox)

	# Header
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 12)
	vbox.add_child(hdr)

	var title := Label.new()
	title.text = "RESEARCH TECH TREE"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", COLOR_CYAN)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)

	var legend := Label.new()
	legend.text = "■ Unlocked   ■ Active   ■ Available   ■ Locked"
	legend.add_theme_font_size_override("font_size", 12)
	legend.add_theme_color_override("font_color", COLOR_MUTED)
	hdr.add_child(legend)

	_credits_label = Label.new()
	_credits_label.text = "$100.0"
	_credits_label.add_theme_font_size_override("font_size", 16)
	_credits_label.add_theme_color_override("font_color", COLOR_EMERALD)
	hdr.add_child(_credits_label)

	var close_btn := Button.new()
	close_btn.text = "Close [Esc]"
	close_btn.custom_minimum_size = Vector2(104, 34)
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

	var graph_root := Control.new()
	graph_root.name = "GraphRoot"
	graph_root.custom_minimum_size = Vector2(
		CANVAS_PAD.x * 2.0 + COL_SPACING * 4.0 + CARD_SIZE.x,
		CANVAS_PAD.y * 2.0 + ROW_SPACING * 3.0 + CARD_SIZE.y
	)
	scroll.add_child(graph_root)

	_dag_canvas = _DagCanvas.new()
	_dag_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dag_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	graph_root.add_child(_dag_canvas)

	_cards_layer = Control.new()
	_cards_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cards_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	graph_root.add_child(_cards_layer)


func rebuild() -> void:
	if research_manager == null or not is_instance_valid(_cards_layer):
		return
	_update_header_credits()

	for child in _cards_layer.get_children():
		child.queue_free()

	var techs: Array[TechNode] = research_manager.get_all_techs()
	var pos_by_id: Dictionary = {} # StringName -> Vector2

	for node in techs:
		if node == null:
			continue
		var card_pos := Vector2(
			CANVAS_PAD.x + node.grid_pos.x * COL_SPACING,
			CANVAS_PAD.y + node.grid_pos.y * ROW_SPACING
		)
		pos_by_id[node.id] = card_pos
		var card := _create_tech_card(node)
		card.position = card_pos
		card.size = CARD_SIZE
		_cards_layer.add_child(card)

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
			if dst_unlocked and src_unlocked:
				col = COLOR_EMERALD
				width = 2.8
			elif dst_active and src_unlocked:
				col = COLOR_CYAN
				width = 2.8
			elif src_unlocked:
				col = COLOR_SLATE
				width = 2.2
			edges.append({
				"from": src_pt,
				"to": dst_pt,
				"color": col,
				"width": width,
			})

	_dag_canvas.edges = edges
	_dag_canvas.queue_redraw()


func _create_tech_card(node: TechNode) -> PanelContainer:
	var unlocked := research_manager.is_tech_unlocked(node.id)
	var is_active := research_manager.active_tech_id == node.id
	var available := research_manager.can_start_tech(node.id)
	var can_complete := research_manager.can_complete_tech(node.id, economy_manager)

	var border := COLOR_DIM
	var bg := Color(0.09, 0.10, 0.13, 0.90)
	if unlocked:
		border = COLOR_EMERALD
		bg = Color(0.08, 0.18, 0.14, 0.96)
	elif is_active:
		border = COLOR_CYAN
		bg = Color(0.08, 0.16, 0.22, 0.98)
	elif available:
		border = COLOR_SLATE
		bg = Color(0.12, 0.15, 0.21, 0.96)

	var card := PanelContainer.new()
	card.custom_minimum_size = CARD_SIZE
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.add_theme_stylebox_override("panel", _make_style(bg, border, 8, 2 if (unlocked or is_active) else 1, 8))
	card.tooltip_text = node.description

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	card.add_child(vbox)

	# Top line: Tier + Title
	var hdr := HBoxContainer.new()
	vbox.add_child(hdr)

	var tier_lbl := Label.new()
	tier_lbl.text = "T%d" % node.tier
	tier_lbl.add_theme_font_size_override("font_size", 10)
	tier_lbl.add_theme_color_override("font_color", border)
	hdr.add_child(tier_lbl)

	var title := Label.new()
	title.text = node.title
	title.add_theme_font_size_override("font_size", 12)
	title.add_theme_color_override("font_color", COLOR_TEXT if (unlocked or available) else COLOR_MUTED)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	hdr.add_child(title)

	# Unlocks summary
	var unlocks_txt := _summarize_unlocks(node)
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
		vbox.add_child(r_row)

		var rl := Label.new()
		rl.text = "%s: %d/%d" % [r_lbl_txt, have, need]
		rl.add_theme_font_size_override("font_size", 10)
		rl.add_theme_color_override("font_color", COLOR_EMERALD if have >= need else COLOR_TEXT)
		r_row.add_child(rl)

		var pb := ProgressBar.new()
		pb.custom_minimum_size = Vector2(64, 10)
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pb.show_percentage = false
		pb.max_value = float(need)
		pb.value = float(mini(have, need))
		var fill := StyleBoxFlat.new()
		fill.bg_color = COLOR_EMERALD if have >= need else COLOR_CYAN
		fill.set_corner_radius_all(2)
		pb.add_theme_stylebox_override("fill", fill)
		r_row.add_child(pb)

	# Action row
	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 4)
	vbox.add_child(act_row)

	if unlocked:
		var done_lbl := Label.new()
		done_lbl.text = "✓ UNLOCKED"
		done_lbl.add_theme_font_size_override("font_size", 11)
		done_lbl.add_theme_color_override("font_color", COLOR_EMERALD)
		done_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		done_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		act_row.add_child(done_lbl)
	elif available:
		var reqs_met := research_manager.are_number_requirements_met(node.id)
		if not reqs_met:
			var track_btn := Button.new()
			track_btn.text = "Tracking" if is_active else "Track Research"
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
			cost_tag.text = "$%.0f" % node.credit_cost
			cost_tag.add_theme_font_size_override("font_size", 11)
			cost_tag.add_theme_color_override("font_color", COLOR_AMBER)
			act_row.add_child(cost_tag)
		else:
			var unlock_btn := Button.new()
			unlock_btn.text = "Unlock ($%.0f)" % node.credit_cost if node.credit_cost > 0.0 else "Unlock (Free)"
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
		lock_lbl.text = "Locked  •  $%.0f" % node.credit_cost
		lock_lbl.add_theme_font_size_override("font_size", 11)
		lock_lbl.add_theme_color_override("font_color", COLOR_MUTED)
		lock_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lock_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		act_row.add_child(lock_lbl)

	return card


func _summarize_unlocks(node: TechNode) -> String:
	var parts: Array[String] = []
	for b in node.unlocks_buildings:
		parts.append(String(b).replace("_", " ").capitalize())
	if not node.unlocks_digits.is_empty():
		var ds: Array[String] = []
		for d in node.unlocks_digits:
			ds.append(str(d))
		parts.append("Digits: " + ",".join(ds))
	if not node.unlocks_formula_ops.is_empty():
		var ops: Array[String] = []
		for i in range(mini(node.unlocks_formula_ops.size(), 4)):
			ops.append(String(node.unlocks_formula_ops[i]))
		var tail := "…" if node.unlocks_formula_ops.size() > 4 else ""
		parts.append("Ops: " + " ".join(ops) + tail)
	for k in node.global_modifiers.keys():
		match str(k):
			"wire_speed_mult":
				parts.append("Wire ×%.2g" % float(node.global_modifiers[k]))
			"compute_bonus":
				parts.append("+%.0f CU" % float(node.global_modifiers[k]))
			"market_price_mult":
				parts.append("Market ×%.2g" % float(node.global_modifiers[k]))
			"standing_orders":
				if bool(node.global_modifiers[k]):
					parts.append("Standing Orders")
			"contract_slots":
				parts.append("+%d Contract" % int(node.global_modifiers[k]))
			"formula_complexity_cap":
				parts.append("Cap %d" % int(node.global_modifiers[k]))
	return " • ".join(parts) if not parts.is_empty() else node.description


func _update_header_credits() -> void:
	if economy_manager == null or not is_instance_valid(_credits_label):
		return
	if economy_manager.sandbox_free_mode:
		_credits_label.text = "Credits: $∞"
	else:
		_credits_label.text = "Credits: $%.1f" % economy_manager.credits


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
	var bg := Color(0.11, 0.28, 0.36) if active else Color(0.13, 0.16, 0.22)
	var border := accent if active else COLOR_SLATE
	btn.add_theme_stylebox_override("normal", _make_style(bg, border, 5, 2 if active else 1, 5))
	btn.add_theme_stylebox_override("hover", _make_style(bg.lightened(0.08), accent, 5, 2, 5))
	btn.add_theme_stylebox_override("pressed", _make_style(bg.darkened(0.15), accent, 5, 2, 5))
	btn.add_theme_stylebox_override("disabled", _make_style(Color(0.10, 0.11, 0.15, 0.7), COLOR_DIM, 5, 1, 5))
	btn.add_theme_color_override("font_color", COLOR_TEXT)
	btn.add_theme_color_override("font_disabled_color", COLOR_MUTED)


func _get_events() -> Node:
	if not is_inside_tree():
		return null
	var tree := get_tree()
	if tree != null and tree.root != null:
		return tree.root.get_node_or_null("GameEvents")
	return null
