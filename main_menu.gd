extends Control

@onready var continue_btn: Button = $CenterContainer/VBoxContainer/ContinueBtn
@onready var grid_container: GridContainer = $CenterContainer/VBoxContainer/GridContainer
@onready var play_btn: Button = $CenterContainer/VBoxContainer/GridContainer/PlayBtn
@onready var sandbox_btn: Button = $CenterContainer/VBoxContainer/GridContainer/SandboxBtn
@onready var settings_btn: Button = $CenterContainer/VBoxContainer/GridContainer/SettingsBtn
@onready var exit_btn: Button = $CenterContainer/VBoxContainer/GridContainer/ExitBtn

var _btn_tweens: Dictionary = {} # int (instance_id) -> Tween
var _settings_overlay: ColorRect = null
var _defense_check: CheckButton = null
var _autosave_check: CheckButton = null
var _reset_status_label: Label = null


func _ready() -> void:
	_style_buttons()
	_setup_button_animations(continue_btn)
	for child in grid_container.get_children():
		if child is Button:
			_setup_button_animations(child as Button)

	_build_settings_modal()
	_refresh_continue_button()


func _style_buttons() -> void:
	_apply_btn_style(continue_btn, Color(0.10, 0.36, 0.44), Color(0.16, 0.50, 0.60), Color(0.28, 0.85, 0.96))
	_apply_btn_style(play_btn, Color(0.12, 0.24, 0.36), Color(0.18, 0.36, 0.52), Color(0.32, 0.72, 0.98))
	_apply_btn_style(sandbox_btn, Color(0.16, 0.26, 0.22), Color(0.22, 0.38, 0.30), Color(0.25, 0.86, 0.58))
	_apply_btn_style(settings_btn, Color(0.16, 0.18, 0.24), Color(0.24, 0.27, 0.35), Color(0.60, 0.66, 0.78))
	_apply_btn_style(exit_btn, Color(0.24, 0.12, 0.14), Color(0.36, 0.17, 0.20), Color(0.92, 0.36, 0.40))


func _apply_btn_style(btn: Button, bg: Color, hover_bg: Color, border: Color) -> void:
	if btn == null:
		return
	var normal := StyleBoxFlat.new()
	normal.bg_color = bg
	normal.border_color = border
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(8)
	normal.set_content_margin_all(12)

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = hover_bg

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = bg.darkened(0.2)

	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.12, 0.13, 0.16, 0.7)
	disabled.border_color = Color(0.25, 0.28, 0.34, 0.6)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_color_override("font_color", Color(0.93, 0.96, 1.0))
	btn.add_theme_color_override("font_disabled_color", Color(0.45, 0.50, 0.58))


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
	_tween_btn_scale(btn, Vector2(1.06, 1.06), 0.22)


func _on_btn_unhover(btn: Button) -> void:
	_tween_btn_scale(btn, Vector2(1.0, 1.0), 0.22)


func _on_btn_down(btn: Button) -> void:
	_tween_btn_scale(btn, Vector2(0.94, 0.94), 0.08)


func _on_btn_up(btn: Button) -> void:
	var target := Vector2(1.06, 1.06) if btn.is_hovered() else Vector2(1.0, 1.0)
	_tween_btn_scale(btn, target, 0.22)


func _refresh_continue_button() -> void:
	var sm := _get_save_manager()
	if sm == null:
		continue_btn.disabled = true
		continue_btn.text = "Continue (No Save)"
		return
	var slot: String = sm.get_latest_save_slot()
	if slot.is_empty():
		continue_btn.disabled = true
		continue_btn.text = "Continue (No Save Found)"
		continue_btn.scale = Vector2.ONE
		return
	var meta: Dictionary = sm.get_save_meta(slot)
	var mode_tag := str(meta.get("mode", "tycoon")).to_upper()
	var cred := float(meta.get("credits", 0.0))
	continue_btn.disabled = false
	continue_btn.text = "Continue [%s]  •  $%.0f  (%s)" % [mode_tag, cred, slot]


func _build_settings_modal() -> void:
	_settings_overlay = ColorRect.new()
	_settings_overlay.name = "SettingsModal"
	_settings_overlay.color = Color(0.02, 0.03, 0.05, 0.78)
	_settings_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_settings_overlay.visible = false
	_settings_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_settings_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_settings_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(460, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.11, 0.15, 0.98)
	sb.border_color = Color(0.28, 0.76, 0.95, 0.85)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(24)
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	panel.add_child(vbox)

	var header := Label.new()
	header.text = "FACTORY SETTINGS"
	header.add_theme_font_size_override("font_size", 24)
	header.add_theme_color_override("font_color", Color(0.32, 0.85, 0.98))
	vbox.add_child(header)

	var sep1 := HSeparator.new()
	vbox.add_child(sep1)

	_defense_check = CheckButton.new()
	_defense_check.text = "Defense Mode (Enable Turrets & Target Dummy)"
	_defense_check.toggled.connect(_on_defense_toggled)
	vbox.add_child(_defense_check)

	_autosave_check = CheckButton.new()
	_autosave_check.text = "5-Minute Automatic Save"
	_autosave_check.toggled.connect(_on_autosave_toggled)
	vbox.add_child(_autosave_check)

	var sep2 := HSeparator.new()
	vbox.add_child(sep2)

	var reset_row := HBoxContainer.new()
	reset_row.add_theme_constant_override("separation", 12)
	vbox.add_child(reset_row)

	var reset_btn := Button.new()
	reset_btn.text = "Reset All Saves"
	reset_btn.custom_minimum_size = Vector2(160, 38)
	_apply_btn_style(reset_btn, Color(0.35, 0.12, 0.14), Color(0.48, 0.17, 0.20), Color(0.95, 0.36, 0.40))
	reset_btn.pressed.connect(_on_reset_saves_pressed)
	reset_row.add_child(reset_btn)

	_reset_status_label = Label.new()
	_reset_status_label.text = ""
	_reset_status_label.add_theme_color_override("font_color", Color(0.85, 0.88, 0.94))
	_reset_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_row.add_child(_reset_status_label)

	var close_btn := Button.new()
	close_btn.text = "Close"
	close_btn.custom_minimum_size = Vector2(120, 40)
	_apply_btn_style(close_btn, Color(0.14, 0.24, 0.34), Color(0.20, 0.34, 0.48), Color(0.32, 0.82, 0.96))
	close_btn.pressed.connect(_close_settings_modal)
	vbox.add_child(close_btn)


func _open_settings_modal() -> void:
	var sm := _get_save_manager()
	if sm != null:
		_defense_check.set_pressed_no_signal(bool(sm.defense_mode_enabled))
		_autosave_check.set_pressed_no_signal(bool(sm.autosave_enabled))
	_reset_status_label.text = ""
	_settings_overlay.visible = true


func _close_settings_modal() -> void:
	_settings_overlay.visible = false
	_refresh_continue_button()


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
	_reset_status_label.text = "Cleared %d save file(s)." % removed if removed > 0 else "No saves to clear."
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
