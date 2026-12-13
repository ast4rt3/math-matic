extends Control

const COLOR_FLOOR := Color(0.043, 0.067, 0.118, 1.0) # #0B111E
const COLOR_PANEL := Color(0.055, 0.086, 0.149, 0.92) # #0E1626
const COLOR_CARD := Color(0.078, 0.122, 0.200, 0.96) # #141F33
const COLOR_CARD_HOVER := Color(0.110, 0.169, 0.275, 0.98) # #1C2B46
const COLOR_LOCKED := Color(0.047, 0.071, 0.118, 0.78) # #0C121E
const COLOR_BORDER := Color(0.165, 0.231, 0.345, 0.92) # #2A3B58
const COLOR_HIGHLIGHT := Color(0.243, 0.337, 0.494, 0.90) # #3E567E
const COLOR_GOLD := Color(0.957, 0.725, 0.259, 1.0) # #F4B942
const COLOR_CERULEAN := Color(0.298, 0.788, 0.941, 1.0) # #4CC9F0
const COLOR_MINT := Color(0.180, 0.769, 0.714, 1.0) # #2EC4B6
const COLOR_AMETHYST := Color(0.702, 0.533, 1.000, 1.0) # #B388FF
const COLOR_IVORY := Color(0.914, 0.847, 0.651, 1.0) # #E9D8A6
const COLOR_CRIMSON := Color(0.973, 0.443, 0.443, 1.0) # #F87171
const COLOR_TEXT := Color(0.929, 0.949, 0.980, 1.0) # #EDF2FA
const COLOR_MUTED := Color(0.545, 0.608, 0.706, 1.0) # #8B9BB4

@onready var card_panel: PanelContainer = $CenterContainer/CardPanel
@onready var continue_btn: Button = $CenterContainer/CardPanel/VBoxContainer/ContinueBtn
@onready var grid_container: GridContainer = $CenterContainer/CardPanel/VBoxContainer/GridContainer
@onready var play_btn: Button = $CenterContainer/CardPanel/VBoxContainer/GridContainer/PlayBtn
@onready var sandbox_btn: Button = $CenterContainer/CardPanel/VBoxContainer/GridContainer/SandboxBtn
@onready var settings_btn: Button = $CenterContainer/CardPanel/VBoxContainer/GridContainer/SettingsBtn
@onready var exit_btn: Button = $CenterContainer/CardPanel/VBoxContainer/GridContainer/ExitBtn

var _menu_canvas: _MenuCanvas = null
var _btn_tweens: Dictionary = {} # int (instance_id) -> Tween
var _settings_overlay: ColorRect = null
var _nerdy_check: CheckButton = null
var _defense_check: CheckButton = null
var _autosave_check: CheckButton = null
var _reset_status_label: Label = null


class _MenuCanvas extends Control:
	const GLYPHS: Array[String] = ["1", "2", "3", "+", "×", "3/4", "42", "=", "7", "12", "÷", "√", "24", "9"]
	var _t: float = 0.0
	var _particles: Array[Dictionary] = []

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var rng := RandomNumberGenerator.new()
		rng.seed = 31415926
		for i in range(24):
			var accent_pick := i % 3
			var col := COLOR_GOLD if accent_pick == 0 else (COLOR_CERULEAN if accent_pick == 1 else COLOR_AMETHYST)
			_particles.append({
				"x_frac": rng.randf_range(0.04, 0.96),
				"y_frac": rng.randf(),
				"speed": rng.randf_range(0.012, 0.028),
				"sway_amp": rng.randf_range(8.0, 22.0),
				"sway_freq": rng.randf_range(0.35, 0.85),
				"phase": rng.randf_range(0.0, TAU),
				"size": rng.randi_range(16, 30),
				"alpha": rng.randf_range(0.08, 0.20),
				"glyph": GLYPHS[i % GLYPHS.size()],
				"color": col,
			})

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var sz := size
		if sz.x <= 1.0 or sz.y <= 1.0:
			return
		var center := sz * 0.5

		# Soft layered atmospheric radial glow
		draw_rect(Rect2(Vector2.ZERO, sz), COLOR_FLOOR, true)
		var max_r := maxf(sz.x, sz.y) * 0.62
		for ring in range(6, 0, -1):
			var frac := float(ring) / 6.0
			var r := max_r * frac
			var a := (1.0 - frac * 0.82) * 0.09
			draw_circle(center, r, Color(0.14, 0.24, 0.42, a))

		# Faint drifting Cartesian drafting grid
		var minor_step := 32.0
		var major_step := 128.0
		var drift_x := fmod(_t * 6.0, major_step)
		var drift_y := fmod(_t * 4.0, major_step)

		var minor_col := Color(0.13, 0.20, 0.32, 0.26)
		var major_col := Color(0.18, 0.28, 0.44, 0.40)
		var tick_col := Color(0.957, 0.725, 0.259, 0.20)

		var x := fmod(drift_x, minor_step) - minor_step
		while x <= sz.x + minor_step:
			draw_line(Vector2(x, 0.0), Vector2(x, sz.y), minor_col, 1.0)
			x += minor_step
		var y := fmod(drift_y, minor_step) - minor_step
		while y <= sz.y + minor_step:
			draw_line(Vector2(0.0, y), Vector2(sz.x, y), minor_col, 1.0)
			y += minor_step

		var mx := drift_x - major_step
		while mx <= sz.x + major_step:
			draw_line(Vector2(mx, 0.0), Vector2(mx, sz.y), major_col, 1.0)
			mx += major_step
		var my := drift_y - major_step
		while my <= sz.y + major_step:
			draw_line(Vector2(0.0, my), Vector2(sz.x, my), major_col, 1.0)
			my += major_step

		mx = drift_x - major_step
		while mx <= sz.x + major_step:
			my = drift_y - major_step
			while my <= sz.y + major_step:
				draw_line(Vector2(mx - 4.0, my), Vector2(mx + 4.0, my), tick_col, 1.0)
				draw_line(Vector2(mx, my - 4.0), Vector2(mx, my + 4.0), tick_col, 1.0)
				my += major_step
			mx += major_step

		# Calm flowing golden & cerulean harmonic sine waves
		_draw_harmonic_wave(sz, 0.44, 48.0, 0.0052, 0.42, 0.0, Color(0.957, 0.725, 0.259, 0.24), 2.0)
		_draw_harmonic_wave(sz, 0.56, 62.0, 0.0038, -0.34, 1.7, Color(0.298, 0.788, 0.941, 0.22), 2.0)
		_draw_harmonic_wave(sz, 0.50, 34.0, 0.0075, 0.28, 3.1, Color(0.702, 0.533, 1.000, 0.14), 1.4)

		# Calm parametric Lissajous orbital figure centered behind the card
		var liss_pts := PackedVector2Array()
		var steps := 140
		var rx := minf(sz.x * 0.40, 440.0)
		var ry := minf(sz.y * 0.36, 260.0)
		var phase_shift := _t * 0.16
		for s in range(steps + 1):
			var u := TAU * (float(s) / float(steps))
			var px := center.x + sin(3.0 * u + phase_shift) * rx
			var py := center.y + sin(2.0 * u) * ry
			liss_pts.append(Vector2(px, py))
		draw_polyline(liss_pts, Color(0.957, 0.725, 0.259, 0.14), 1.6, true)

		# Secondary counter-phase cerulean Lissajous curve
		var liss2 := PackedVector2Array()
		for s in range(steps + 1):
			var u := TAU * (float(s) / float(steps))
			var px := center.x + sin(4.0 * u - phase_shift * 0.8) * (rx * 0.82)
			var py := center.y + cos(3.0 * u) * (ry * 0.86)
			liss2.append(Vector2(px, py))
		draw_polyline(liss2, Color(0.298, 0.788, 0.941, 0.12), 1.4, true)

		# Soft drifting translucent mathematical glyphs
		var font := ThemeDB.fallback_font
		if font != null:
			for p in _particles:
				var yf := fposmod(float(p["y_frac"]) - _t * float(p["speed"]), 1.12) - 0.06
				var px := float(p["x_frac"]) * sz.x + sin(_t * float(p["sway_freq"]) + float(p["phase"])) * float(p["sway_amp"])
				var py := yf * sz.y
				var edge_fade := clampf(minf(yf / 0.12, (1.0 - yf) / 0.12), 0.0, 1.0)
				var base_col: Color = p["color"]
				var col := Color(base_col.r, base_col.g, base_col.b, float(p["alpha"]) * edge_fade)
				draw_string(font, Vector2(px, py), str(p["glyph"]), HORIZONTAL_ALIGNMENT_LEFT, -1, int(p["size"]), col)

	func _draw_harmonic_wave(sz: Vector2, y_frac: float, amp: float, freq: float, speed: float, phase: float, col: Color, width: float) -> void:
		var pts := PackedVector2Array()
		var segs := 96
		var base_y := sz.y * y_frac
		for i in range(segs + 1):
			var px := sz.x * (float(i) / float(segs))
			var py := base_y + sin(px * freq + _t * speed + phase) * amp + cos(px * freq * 0.45 - _t * speed * 0.6) * (amp * 0.35)
			pts.append(Vector2(px, py))
		draw_polyline(pts, col, width, true)


func _ready() -> void:
	_setup_backdrop()
	_style_card()
	_style_buttons()
	_setup_button_animations(continue_btn)
	for child in grid_container.get_children():
		if child is Button:
			_setup_button_animations(child as Button)

	_build_settings_modal()
	_refresh_continue_button()


func _setup_backdrop() -> void:
	_menu_canvas = _MenuCanvas.new()
	_menu_canvas.name = "AtelierBackdrop"
	add_child(_menu_canvas)
	move_child(_menu_canvas, 1)


func _style_card() -> void:
	if card_panel == null:
		return
	var sb := StyleBoxFlat.new()
	sb.bg_color = COLOR_PANEL
	sb.border_color = COLOR_BORDER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(28)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	sb.shadow_size = 18
	sb.shadow_offset = Vector2(0, 6)
	card_panel.add_theme_stylebox_override("panel", sb)

	# Crisp 2px warm gold accent hairline inside the top of the card
	var vbox := card_panel.get_node_or_null("VBoxContainer")
	if vbox != null:
		var accent_bar := ColorRect.new()
		accent_bar.color = COLOR_GOLD
		accent_bar.custom_minimum_size = Vector2(0, 2)
		accent_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(accent_bar)
		vbox.move_child(accent_bar, 0)


func _style_buttons() -> void:
	_apply_btn_style(continue_btn, Color(0.11, 0.22, 0.29, 0.96), Color(0.15, 0.30, 0.39, 0.98), COLOR_GOLD)
	_apply_btn_style(play_btn, Color(0.09, 0.16, 0.27, 0.96), Color(0.13, 0.24, 0.39, 0.98), COLOR_CERULEAN)
	_apply_btn_style(sandbox_btn, Color(0.08, 0.20, 0.21, 0.96), Color(0.12, 0.29, 0.30, 0.98), COLOR_MINT)
	_apply_btn_style(settings_btn, COLOR_CARD, COLOR_CARD_HOVER, COLOR_IVORY)
	_apply_btn_style(exit_btn, Color(0.20, 0.10, 0.13, 0.95), Color(0.30, 0.14, 0.18, 0.98), COLOR_CRIMSON)


func _apply_btn_style(btn: Button, bg: Color, hover_bg: Color, accent: Color) -> void:
	if btn == null:
		return
	var normal := StyleBoxFlat.new()
	normal.bg_color = bg
	normal.border_color = COLOR_BORDER
	normal.set_border_width_all(1)
	normal.border_width_top = 2
	normal.set_corner_radius_all(10)
	normal.set_content_margin_all(12)

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = hover_bg
	hover.border_color = accent
	hover.set_border_width_all(2)

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = bg.darkened(0.20)
	pressed.border_color = accent
	pressed.set_border_width_all(2)

	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = COLOR_LOCKED
	disabled.border_color = Color(0.16, 0.20, 0.28, 0.55)
	disabled.set_border_width_all(1)

	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_color_override("font_color", COLOR_TEXT)
	btn.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))
	btn.add_theme_color_override("font_disabled_color", COLOR_MUTED)


func _setup_button_animations(btn: Button) -> void:
	if btn == null:
		return
	btn.pivot_offset = btn.size / 2.0
	btn.resized.connect(_on_btn_resized.bind(btn))
	btn.mouse_entered.connect(_on_btn_hover.bind(btn))
	btn.mouse_exited.connect(_on_btn_unhover.bind(btn))
	btn.button_down.connect(_on_btn_down.bind(btn))
	btn.button_up.connect(_on_btn_up.bind(btn))


func _on_btn_resized(btn: Button) -> void:
	if is_instance_valid(btn):
		btn.pivot_offset = btn.size / 2.0


func _tween_btn_scale(btn: Button, target_scale: Vector2, duration: float) -> void:
	if not is_instance_valid(btn) or btn.disabled:
		return
	btn.pivot_offset = btn.size / 2.0
	var key := btn.get_instance_id()
	if _btn_tweens.has(key):
		var old_t: Tween = _btn_tweens[key] as Tween
		if old_t != null and is_instance_valid(old_t):
			old_t.kill()
	var tw := create_tween().set_trans(Tween.TRANS_SPRING).set_ease(Tween.EASE_OUT)
	tw.tween_property(btn, "scale", target_scale, duration)
	_btn_tweens[key] = tw


func _on_btn_hover(btn: Button) -> void:
	_tween_btn_scale(btn, Vector2(1.035, 1.035), 0.20)


func _on_btn_unhover(btn: Button) -> void:
	_tween_btn_scale(btn, Vector2(1.0, 1.0), 0.20)


func _on_btn_down(btn: Button) -> void:
	_tween_btn_scale(btn, Vector2(0.96, 0.96), 0.08)


func _on_btn_up(btn: Button) -> void:
	var target := Vector2(1.035, 1.035) if btn.is_hovered() else Vector2(1.0, 1.0)
	_tween_btn_scale(btn, target, 0.20)


func _refresh_continue_button() -> void:
	var sm := _get_save_manager()
	if sm == null:
		continue_btn.disabled = true
		continue_btn.text = "Resume Workshop (No Save)"
		return
	var slot: String = sm.get_latest_save_slot()
	if slot.is_empty():
		continue_btn.disabled = true
		continue_btn.text = "Resume Workshop (No Saved Game)"
		continue_btn.scale = Vector2.ONE
		return
	var meta: Dictionary = sm.get_save_meta(slot)
	var raw_mode := str(meta.get("mode", "tycoon"))
	var cred := float(meta.get("credits", 0.0))
	var nerdy := bool(sm.get("nerdy_mode")) if sm.get("nerdy_mode") != null else false
	var unit := "Proofs" if nerdy else "Coins"
	var label_root := "Resume Sandbox" if raw_mode == "sandbox" else ("Resume Atelier" if nerdy else "Resume Workshop")
	continue_btn.disabled = false
	continue_btn.text = "%s · %.0f %s" % [label_root, cred, unit]


func _build_settings_modal() -> void:
	_settings_overlay = ColorRect.new()
	_settings_overlay.name = "SettingsModal"
	_settings_overlay.color = Color(0.020, 0.031, 0.059, 0.80) # #05080F @ 80%
	_settings_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_settings_overlay.visible = false
	_settings_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_settings_overlay)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_settings_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(468, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.055, 0.086, 0.149, 0.97)
	sb.border_color = COLOR_BORDER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(24)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.5)
	sb.shadow_size = 20
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	panel.add_child(vbox)

	var top_bar := ColorRect.new()
	top_bar.color = COLOR_GOLD
	top_bar.custom_minimum_size = Vector2(0, 2)
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(top_bar)

	var header := Label.new()
	header.text = "SETTINGS"
	header.add_theme_font_size_override("font_size", 20)
	header.add_theme_color_override("font_color", COLOR_GOLD)
	vbox.add_child(header)

	var sep1 := HSeparator.new()
	vbox.add_child(sep1)

	_nerdy_check = CheckButton.new()
	_nerdy_check.text = "Nerdy Mode (Show Math Terms)"
	_nerdy_check.tooltip_text = "Show classical math names and symbols (Primes, Proofs, Flux, Codex) alongside cozy labels."
	_nerdy_check.add_theme_color_override("font_color", COLOR_CERULEAN)
	_nerdy_check.toggled.connect(_on_nerdy_toggled)
	vbox.add_child(_nerdy_check)

	_defense_check = CheckButton.new()
	_defense_check.text = "Defense Mode (Turrets & Target Dummy)"
	_defense_check.add_theme_color_override("font_color", COLOR_TEXT)
	_defense_check.toggled.connect(_on_defense_toggled)
	vbox.add_child(_defense_check)

	_autosave_check = CheckButton.new()
	_autosave_check.text = "5-Min Auto-Save"
	_autosave_check.add_theme_color_override("font_color", COLOR_TEXT)
	_autosave_check.toggled.connect(_on_autosave_toggled)
	vbox.add_child(_autosave_check)

	var sep2 := HSeparator.new()
	vbox.add_child(sep2)

	var reset_row := HBoxContainer.new()
	reset_row.add_theme_constant_override("separation", 12)
	vbox.add_child(reset_row)

	var reset_btn := Button.new()
	reset_btn.text = "Clear Saved Workshops"
	reset_btn.custom_minimum_size = Vector2(190, 40)
	_apply_btn_style(reset_btn, Color(0.28, 0.11, 0.14, 0.96), Color(0.40, 0.15, 0.19, 0.98), COLOR_CRIMSON)
	reset_btn.pressed.connect(_on_reset_saves_pressed)
	reset_row.add_child(reset_btn)

	_reset_status_label = Label.new()
	_reset_status_label.text = ""
	_reset_status_label.add_theme_color_override("font_color", COLOR_MUTED)
	_reset_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_row.add_child(_reset_status_label)

	var close_btn := Button.new()
	close_btn.text = "Close"
	close_btn.tooltip_text = "Close (Esc)"
	close_btn.custom_minimum_size = Vector2(120, 38)
	_apply_btn_style(close_btn, COLOR_CARD, COLOR_CARD_HOVER, COLOR_CERULEAN)
	close_btn.pressed.connect(_close_settings_modal)
	vbox.add_child(close_btn)


func _open_settings_modal() -> void:
	var sm := _get_save_manager()
	if sm != null:
		var nerdy := bool(sm.get("nerdy_mode")) if sm.get("nerdy_mode") != null else false
		_nerdy_check.set_pressed_no_signal(nerdy)
		_defense_check.set_pressed_no_signal(bool(sm.defense_mode_enabled))
		_autosave_check.set_pressed_no_signal(bool(sm.autosave_enabled))
	_reset_status_label.text = ""
	_settings_overlay.visible = true


func _close_settings_modal() -> void:
	_settings_overlay.visible = false
	_refresh_continue_button()


func _on_nerdy_toggled(pressed: bool) -> void:
	var sm := _get_save_manager()
	if sm != null:
		if sm.has_method("set_nerdy_mode"):
			sm.set_nerdy_mode(pressed)
		elif sm.get("nerdy_mode") != null:
			sm.set("nerdy_mode", pressed)


func _on_defense_toggled(pressed: bool) -> void:
	var sm := _get_save_manager()
	if sm != null:
		sm.set_defense_mode(pressed)


func _on_autosave_toggled(pressed: bool) -> void:
	var sm := _get_save_manager()
	if sm != null:
		sm.set_autosave_enabled(pressed)


func _on_reset_saves_pressed() -> void:
	var sm := _get_save_manager()
	if sm == null:
		return
	var removed := 0
	if sm.delete_save(sm.SLOT_MANUAL):
		removed += 1
	if sm.delete_save(sm.SLOT_AUTOSAVE):
		removed += 1
	_reset_status_label.text = "Cleared %d saved workshop(s)." % removed if removed > 0 else "No saved workshops to clear."
	_refresh_continue_button()


func _on_continue_pressed() -> void:
	var sm := _get_save_manager()
	if sm == null:
		return
	var slot: String = sm.get_latest_save_slot()
	if slot.is_empty():
		_refresh_continue_button()
		return
	var meta: Dictionary = sm.get_save_meta(slot)
	sm.pending_mode = str(meta.get("mode", "tycoon"))
	sm.pending_load_slot = slot
	get_tree().change_scene_to_file("res://world.tscn")


func _on_play_pressed() -> void:
	var sm := _get_save_manager()
	if sm != null:
		sm.pending_mode = "tycoon"
		sm.pending_load_slot = ""
	get_tree().change_scene_to_file("res://world.tscn")


func _on_sandbox_pressed() -> void:
	var sm := _get_save_manager()
	if sm != null:
		sm.pending_mode = "sandbox"
		sm.pending_load_slot = ""
	get_tree().change_scene_to_file("res://world.tscn")


func _on_settings_pressed() -> void:
	_open_settings_modal()


func _on_exit_pressed() -> void:
	get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	if _settings_overlay != null and _settings_overlay.visible:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			_close_settings_modal()
			get_viewport().set_input_as_handled()


func _get_save_manager() -> Node:
	var tree := get_tree()
	if tree != null and tree.root != null:
		return tree.root.get_node_or_null("SaveManager")
	return null
