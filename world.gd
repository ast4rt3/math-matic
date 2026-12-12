extends Node2D

const TILE_SIZE: int = GridSystem.TILE_SIZE
const AUTOSAVE_INTERVAL_SEC: float = 300.0
const MAX_WIRE_DRAG_TILES: int = 128

const WIRE_DIRS: Array[Vector2i] = [
	Vector2i(1, 0),
	Vector2i(1, 1),
	Vector2i(0, 1),
	Vector2i(-1, 1),
	Vector2i(-1, 0),
	Vector2i(-1, -1),
	Vector2i(0, -1),
	Vector2i(1, -1),
]

enum ToolState {
	IDLE,
	PLACING_BUILDING,
	DRAWING_WIRE,
	DELETING,
}

@onready var ground_layer: TileMapLayer = $GroundLayer
@onready var camera: Camera2D = $Camera2D

var sim_clock: SimClock
var grid_system: GridSystem
var wire_system: Node2D
var building_system: BuildingSystem
var economy_manager: EconomyManager
var research_manager: ResearchManager

var hud: TycoonHUD
var inspector: BuildingInspector
var tech_modal: TechTreeModal
var wire_tooltip: WireTooltip
var _overlay_layer: CanvasLayer
var _modal_layer: CanvasLayer
var _ghost_overlay: _PlacementGhost
var _enemy_dummy: Node2D = null

var game_mode: String = "tycoon"
var defense_mode_enabled: bool = false
var current_state: ToolState = ToolState.IDLE

# Active placement / wire tool state
var placing_def: BuildingDefinition = null
var placing_rot: int = 0
var placing_blueprint_config: Dictionary = {}

var active_wire_kind: String = "wire" # "wire" | "crossing" | "junction"
var active_wire_tier: int = 1
var wire_dir_index: int = 0
var _is_dragging_wire: bool = false
var _is_dragging_delete: bool = false

# Selection / hover / blueprint
var selected_building: BuildingBase = null
var hovered_building: BuildingBase = null
var copied_blueprint: Dictionary = {}

# Camera & autosave
var target_zoom: Vector2 = Vector2.ONE
var cam_pan_speed: float = 650.0
var _last_nonzero_speed: float = 1.0
var _autosave_timer: float = 0.0


class _PlacementGhost extends Node2D:
	var def: BuildingDefinition = null
	var origin_tile: Vector2i = Vector2i.ZERO
	var rot_steps: int = 0
	var is_valid: bool = false
	var delete_tile: Vector2i = Vector2i.ZERO
	var show_delete_cursor: bool = false

	func _draw() -> void:
		if show_delete_cursor:
			var r := Rect2(Vector2(delete_tile) * float(TILE_SIZE), Vector2(TILE_SIZE, TILE_SIZE))
			draw_rect(r, Color(0.95, 0.25, 0.30, 0.30), true)
			draw_rect(r, Color(0.98, 0.35, 0.40, 0.90), false, 1.8)
			return

		if def == null:
			return

		var fp := BuildingBase.get_rotated_footprint(def.footprint, rot_steps)
		var rect := Rect2(Vector2(origin_tile) * float(TILE_SIZE), Vector2(fp) * float(TILE_SIZE))
		var fill_col := Color(0.18, 0.88, 0.56, 0.28) if is_valid else Color(0.95, 0.26, 0.30, 0.32)
		var border_col := Color(0.24, 0.95, 0.65, 0.92) if is_valid else Color(0.98, 0.32, 0.36, 0.95)
		draw_rect(rect, fill_col, true)
		draw_rect(rect, border_col, false, 2.0)

		# Draw directional port indicators so rotation is crystal clear before placing
		for i in range(def.ports.size()):
			var port := def.ports[i]
			var local_t := BuildingBase.rotate_tile(port.local_tile, def.footprint, rot_steps)
			var facing := BuildingBase.rotate_dir(port.facing, rot_steps)
			var center := (Vector2(origin_tile + local_t) + Vector2(0.5, 0.5)) * float(TILE_SIZE)
			var edge := center + Vector2(facing) * (float(TILE_SIZE) * 0.45)
			var dir_v := Vector2(facing)
			if port.role == PortDef.Role.INPUT:
				dir_v = -dir_v
			var perp := Vector2(-dir_v.y, dir_v.x)
			var pcol := Color(0.22, 0.88, 0.96, 0.95) if port.role == PortDef.Role.INPUT else Color(0.98, 0.72, 0.22, 0.95)
			var tip := edge + dir_v * 3.5
			var base := edge - dir_v * 3.5
			var tri := PackedVector2Array([tip, base + perp * 3.2, base - perp * 3.2])
			draw_colored_polygon(tri, pcol)


func _ready() -> void:
	_init_subsystems()
	_setup_map_bounds()
	_init_ui()
	_init_session()


func _init_subsystems() -> void:
	sim_clock = SimClock.new()
	sim_clock.name = "SimClock"
	add_child(sim_clock)

	grid_system = GridSystem.new()
	grid_system.name = "GridSystem"
	add_child(grid_system)

	if ClassDB.class_exists(&"FastWireSystem"):
		wire_system = ClassDB.instantiate(&"FastWireSystem") as Node2D
	else:
		push_warning("World: FastWireSystem GDExtension class not loaded; wires disabled.")
		wire_system = Node2D.new()
	wire_system.name = "FastWireSystem"
	wire_system.z_index = 10
	add_child(wire_system)

	grid_system.wire_system = wire_system

	research_manager = ResearchManager.new()
	research_manager.name = "ResearchManager"
	add_child(research_manager)

	economy_manager = EconomyManager.new()
	economy_manager.name = "EconomyManager"
	economy_manager.research_manager = research_manager
	add_child(economy_manager)

	building_system = BuildingSystem.new()
	building_system.name = "BuildingSystem"
	building_system.grid_system = grid_system
	building_system.wire_system = wire_system
	building_system.set_managers(economy_manager, research_manager)
	add_child(building_system)

	_ghost_overlay = _PlacementGhost.new()
	_ghost_overlay.name = "PlacementGhost"
	_ghost_overlay.z_index = 90
	add_child(_ghost_overlay)


func _setup_map_bounds() -> void:
	var bounds_node := get_node_or_null("MapBounds")
	if bounds_node is ReferenceRect:
		var rr := bounds_node as ReferenceRect
		grid_system.setup_bounds(Rect2(rr.position, rr.size))
		rr.visible = false
	elif ground_layer != null and ground_layer.tile_set != null:
		var used := ground_layer.get_used_rect()
		var tsize := ground_layer.tile_set.tile_size
		if used.size.x > 0 and used.size.y > 0:
			var world_rect := Rect2(
				Vector2(used.position) * Vector2(tsize),
				Vector2(used.size) * Vector2(tsize)
			)
			grid_system.setup_bounds(world_rect)

	if camera != null:
		camera.limit_enabled = true
		camera.limit_left = int(grid_system.limit_left)
		camera.limit_top = int(grid_system.limit_top)
		camera.limit_right = int(grid_system.limit_right)
		camera.limit_bottom = int(grid_system.limit_bottom)


func _init_ui() -> void:
	hud = TycoonHUD.new()
	hud.name = "TycoonHUD"
	add_child(hud)

	_overlay_layer = CanvasLayer.new()
	_overlay_layer.name = "OverlayLayer"
	_overlay_layer.layer = 12
	add_child(_overlay_layer)

	inspector = BuildingInspector.new()
	_overlay_layer.add_child(inspector)
	inspector.setup(economy_manager, research_manager)

	wire_tooltip = WireTooltip.new()
	_overlay_layer.add_child(wire_tooltip)

	_modal_layer = CanvasLayer.new()
	_modal_layer.name = "ModalLayer"
	_modal_layer.layer = 20
	add_child(_modal_layer)

	tech_modal = TechTreeModal.new()
	_modal_layer.add_child(tech_modal)
	tech_modal.setup(economy_manager, research_manager)

	# Connect HUD actions
	hud.building_tool_selected.connect(_on_select_building_tool)
	hud.wire_tool_selected.connect(_on_select_wire_tool)
	hud.delete_tool_selected.connect(_on_select_delete_tool)
	hud.speed_selected.connect(set_game_speed)
	hud.tech_tree_requested.connect(func(): tech_modal.toggle_modal())
	hud.blueprint_copy_requested.connect(copy_selected_blueprint)
	hud.blueprint_paste_requested.connect(paste_blueprint)
	hud.save_requested.connect(func(): save_to_slot("slot_1", false))
	hud.menu_requested.connect(_return_to_main_menu)

	# Connect Inspector actions
	inspector.rotate_requested.connect(_rotate_placed_building)
	inspector.demolish_requested.connect(_demolish_building)
	inspector.blueprint_copy_requested.connect(func(b: BuildingBase):
		selected_building = b
		copy_selected_blueprint()
	)
	inspector.closed.connect(func():
		selected_building = null
	)

	var events := _get_events()
	if events != null:
		events.defense_mode_changed.connect(_on_defense_mode_changed)
		events.tech_unlocked.connect(func(_tid): _sync_compute_budget())


func _init_session() -> void:
	var sm := _get_save_manager()
	game_mode = str(sm.pending_mode) if sm != null else "tycoon"
	defense_mode_enabled = bool(sm.defense_mode_enabled) if sm != null else false
	var load_slot: String = str(sm.pending_load_slot) if sm != null else ""

	building_system.set_defense_mode(defense_mode_enabled)
	_sync_defense_dummy()

	var loaded := false
	if sm != null and not load_slot.is_empty() and sm.has_save(load_slot):
		var data: Dictionary = sm.load_game(load_slot)
		sm.pending_load_slot = ""
		if not data.is_empty():
			loaded = load_save_payload(data)

	if not loaded:
		if game_mode == "sandbox":
			economy_manager.sandbox_free_mode = true
			research_manager.unlock_all_for_sandbox()
		else:
			economy_manager.sandbox_free_mode = false
		_ensure_core_placed()
		if camera != null:
			camera.position = Vector2.ZERO
			camera.zoom = Vector2.ONE
			target_zoom = Vector2.ONE

	hud.setup(economy_manager, research_manager, game_mode, defense_mode_enabled)
	_sync_compute_budget()
	set_game_speed(sim_clock.game_speed)

	if loaded:
		_post_toast("Loaded save '%s'" % load_slot, "success")
	elif game_mode == "sandbox":
		_post_toast("Sandbox Mode: All Tech Unlocked & Free Building", "info")
	else:
		_post_toast("Tycoon Mode: Place Extractors & Wire into the Core!", "info")


func _ensure_core_placed() -> void:
	if building_system.get_core_building() != null:
		return
	var core_def := _get_building_def(&"core")
	if core_def != null:
		building_system.place_building(core_def, Vector2i(-2, -2), 0)


func _sync_defense_dummy() -> void:
	if defense_mode_enabled:
		if _enemy_dummy == null or not is_instance_valid(_enemy_dummy):
			if ResourceLoader.exists("res://buildings/EnemyDummy.tscn"):
				var scene := ResourceLoader.load("res://buildings/EnemyDummy.tscn") as PackedScene
				if scene != null:
					_enemy_dummy = scene.instantiate() as Node2D
					_enemy_dummy.global_position = Vector2(0, -300)
					add_child(_enemy_dummy)
	else:
		if _enemy_dummy != null and is_instance_valid(_enemy_dummy):
			_enemy_dummy.queue_free()
		_enemy_dummy = null


func _on_defense_mode_changed(enabled: bool) -> void:
	defense_mode_enabled = enabled
	building_system.set_defense_mode(enabled)
	_sync_defense_dummy()


func _process(delta: float) -> void:
	_update_camera(delta)
	_step_simulation(delta)
	_update_autosave(delta)
	_update_hover_and_ghost()


func _update_camera(delta: float) -> void:
	if camera == null:
		return

	var modal_open := tech_modal != null and tech_modal.visible
	var typing := _is_text_input_focused()

	if not modal_open and not typing:
		var move_dir := Vector2.ZERO
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			move_dir.y -= 1.0
		if Input.is_key_pressed(KEY_S) and not Input.is_key_pressed(KEY_CTRL):
			move_dir.y += 1.0
		if Input.is_key_pressed(KEY_DOWN):
			move_dir.y += 1.0
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			move_dir.x -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			move_dir.x += 1.0
		if move_dir != Vector2.ZERO:
			camera.position += move_dir.normalized() * cam_pan_speed * delta * (1.0 / maxf(0.1, camera.zoom.x))

	var map_w: float = grid_system.limit_right - grid_system.limit_left
	var map_h: float = grid_system.limit_bottom - grid_system.limit_top
	var vp_size: Vector2 = get_viewport_rect().size

	var min_zoom_x: float = vp_size.x / map_w if map_w > 0.0 else 0.25
	var min_zoom_y: float = vp_size.y / map_h if map_h > 0.0 else 0.25
	var min_zoom: float = maxf(maxf(min_zoom_x, min_zoom_y), 0.25)

	target_zoom.x = clampf(target_zoom.x, min_zoom, 3.0)
	target_zoom.y = clampf(target_zoom.y, min_zoom, 3.0)

	# Apply damped zoom BEFORE clamping camera position
	var zoom_alpha: float = 1.0 - exp(-12.0 * delta)
	camera.zoom = camera.zoom.lerp(target_zoom, zoom_alpha)

	var half_w: float = (vp_size.x / maxf(0.05, camera.zoom.x)) * 0.5
	var half_h: float = (vp_size.y / maxf(0.05, camera.zoom.y)) * 0.5

	if half_w >= map_w * 0.5:
		camera.position.x = (grid_system.limit_left + grid_system.limit_right) * 0.5
	else:
		camera.position.x = clampf(camera.position.x, grid_system.limit_left + half_w, grid_system.limit_right - half_w)

	if half_h >= map_h * 0.5:
		camera.position.y = (grid_system.limit_top + grid_system.limit_bottom) * 0.5
	else:
		camera.position.y = clampf(camera.position.y, grid_system.limit_top + half_h, grid_system.limit_bottom - half_h)


func _step_simulation(delta: float) -> void:
	var ticks: int = sim_clock.advance(delta)
	if ticks <= 0:
		return

	var wire_speed_mult: float = research_manager.get_wire_speed_multiplier()
	var compute_eff: float = economy_manager.get_compute_efficiency()
	var has_step_sim: bool = wire_system != null and wire_system.has_method("step_sim")

	for _i in range(ticks):
		if has_step_sim:
			wire_system.step_sim(SimClock.FIXED_DT, wire_speed_mult)
		building_system.tick_buildings(sim_clock.current_tick, compute_eff)
		economy_manager.tick_economy(SimClock.FIXED_DT)


func _update_autosave(delta: float) -> void:
	var sm := _get_save_manager()
	if sm == null or not bool(sm.autosave_enabled):
		return
	_autosave_timer += delta
	if _autosave_timer >= AUTOSAVE_INTERVAL_SEC:
		_autosave_timer = 0.0
		save_to_slot(sm.SLOT_AUTOSAVE, true)


func _update_hover_and_ghost() -> void:
	var modal_open := tech_modal != null and tech_modal.visible
	if modal_open:
		_ghost_overlay.visible = false
		wire_tooltip.hide_tooltip()
		_set_hovered_building(null)
		return

	var world_pos := get_global_mouse_position()
	var tile := grid_system.pos_to_tile(world_pos)
	var mouse_over_ui := _is_mouse_over_ui()

	if current_state == ToolState.PLACING_BUILDING and placing_def != null and not mouse_over_ui:
		var eff_fp := BuildingBase.get_rotated_footprint(placing_def.footprint, placing_rot)
		var origin := grid_system.world_to_origin_tile(world_pos, eff_fp)
		var valid := grid_system.can_place(origin, eff_fp) and economy_manager.can_afford(placing_def.build_cost_credits)
		_ghost_overlay.def = placing_def
		_ghost_overlay.origin_tile = origin
		_ghost_overlay.rot_steps = placing_rot
		_ghost_overlay.is_valid = valid
		_ghost_overlay.show_delete_cursor = false
		_ghost_overlay.visible = true
		_ghost_overlay.queue_redraw()
		wire_tooltip.hide_tooltip()
		_set_hovered_building(null)
		_clear_wire_hover()
		return

	if current_state == ToolState.DELETING and not mouse_over_ui:
		_ghost_overlay.def = null
		_ghost_overlay.delete_tile = tile
		_ghost_overlay.show_delete_cursor = true
		_ghost_overlay.visible = true
		_ghost_overlay.queue_redraw()
		var b := building_system.get_building_at_tile(tile)
		_set_hovered_building(b)
		wire_tooltip.hide_tooltip()
		_clear_wire_hover()
		return

	_ghost_overlay.visible = false

	if current_state == ToolState.DRAWING_WIRE and not mouse_over_ui:
		_set_hovered_building(null)
		wire_tooltip.hide_tooltip()
		if wire_system != null and wire_system.has_method("set_hover_tile"):
			wire_system.set_hover_tile(tile)
			wire_system.set("preview_tier", active_wire_tier)
			wire_system.set("preview_wire_type", _wire_kind_to_enum(active_wire_kind))
			wire_system.set("current_wire_dir_index", wire_dir_index)
		return

	_clear_wire_hover()
	if mouse_over_ui:
		_set_hovered_building(null)
		wire_tooltip.hide_tooltip()
		return

	var hov_b := building_system.get_building_at_tile(tile)
	_set_hovered_building(hov_b)
	if hov_b != null:
		wire_tooltip.hide_tooltip()
	elif wire_system != null and wire_system.has_method("inspect_wire") and wire_system.has_wire(tile):
		var info: Dictionary = wire_system.inspect_wire(tile)
		wire_tooltip.update_inspection(info, get_viewport().get_mouse_position())
	else:
		wire_tooltip.hide_tooltip()


func _set_hovered_building(b: BuildingBase) -> void:
	if hovered_building == b:
		return
	if hovered_building != null and is_instance_valid(hovered_building):
		hovered_building.set_hovered(false)
	hovered_building = b
	if hovered_building != null and is_instance_valid(hovered_building):
		hovered_building.set_hovered(true)


func _clear_wire_hover() -> void:
	if wire_system != null and wire_system.has_method("clear_hover_tile"):
		wire_system.clear_hover_tile()


func _input(event: InputEvent) -> void:
	# Always capture LMB release globally so dragging over UI never freezes wire preview!
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		if _is_dragging_wire:
			_commit_wire_drag()
		_is_dragging_delete = false

	if event is InputEventKey and event.pressed and not event.echo:
		if event.ctrl_pressed:
			if event.keycode == KEY_S:
				save_to_slot("slot_1", false)
				get_viewport().set_input_as_handled()
				return
			elif event.keycode == KEY_C and not _is_text_input_focused():
				copy_selected_blueprint()
				get_viewport().set_input_as_handled()
				return
			elif event.keycode == KEY_V and not _is_text_input_focused():
				paste_blueprint()
				get_viewport().set_input_as_handled()
				return

		if event.keycode == KEY_ESCAPE:
			if _is_text_input_focused():
				var fo := get_viewport().gui_get_focus_owner()
				if fo != null:
					fo.release_focus()
				get_viewport().set_input_as_handled()
				return
			if tech_modal != null and tech_modal.visible:
				tech_modal.close_modal()
				get_viewport().set_input_as_handled()
				return
			if current_state != ToolState.IDLE:
				_set_idle_tool()
				get_viewport().set_input_as_handled()
				return
			if selected_building != null:
				_select_building(null)
				get_viewport().set_input_as_handled()
				return


func _unhandled_input(event: InputEvent) -> void:
	if tech_modal != null and tech_modal.visible:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_T:
			tech_modal.close_modal()
			get_viewport().set_input_as_handled()
		return

	# Mouse zoom
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			target_zoom *= 1.18
			return
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			target_zoom /= 1.18
			return

	# Keyboard shortcuts (disabled while typing into LineEdit)
	if event is InputEventKey and event.pressed and not event.echo and not _is_text_input_focused():
		match event.keycode:
			KEY_SPACE:
				toggle_pause()
				return
			KEY_1:
				set_game_speed(0.0)
				return
			KEY_2:
				set_game_speed(1.0)
				return
			KEY_3:
				set_game_speed(2.0)
				return
			KEY_4:
				set_game_speed(4.0)
				return
			KEY_T:
				tech_modal.toggle_modal()
				return
			KEY_W:
				if not Input.is_key_pressed(KEY_SHIFT):
					_on_select_wire_tool("wire", active_wire_tier if active_wire_kind == "wire" else 1)
					return
			KEY_X:
				if research_manager.is_building_unlocked(&"crossing") or research_manager.sandbox_unlocked:
					_on_select_wire_tool("crossing", 1)
				else:
					_post_toast("Unlock 'Flow Logistics' in Tech Tree [T] for Crossings", "warning")
				return
			KEY_DELETE:
				_on_select_delete_tool()
				return
			KEY_R:
				if current_state == ToolState.PLACING_BUILDING:
					if placing_def != null and placing_def.rotatable:
						placing_rot = (placing_rot + 1) % 4
				elif selected_building != null and is_instance_valid(selected_building):
					_rotate_placed_building(selected_building)
				return
			KEY_Q, KEY_E:
				_handle_wire_rotate_key(event.keycode == KEY_E)
				return
			KEY_F3:
				if wire_system != null and wire_system.has_method("get_debug_mode"):
					wire_system.set("debug_mode", not bool(wire_system.get("debug_mode")))
				return

	# Mouse motion (MMB pan, wire drag, delete drag)
	if event is InputEventMouseMotion:
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE) and camera != null:
			camera.position -= event.relative / maxf(0.05, camera.zoom.x)
		if _is_dragging_wire and current_state == ToolState.DRAWING_WIRE:
			_extend_wire_drag(grid_system.pos_to_tile(get_global_mouse_position()))
		elif _is_dragging_delete and current_state == ToolState.DELETING:
			_delete_at_tile(grid_system.pos_to_tile(get_global_mouse_position()))

	# Mouse buttons
	if event is InputEventMouseButton:
		var world_pos := get_global_mouse_position()
		var tile := grid_system.pos_to_tile(world_pos)

		if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			if _is_dragging_wire:
				_cancel_wire_drag()
			elif current_state != ToolState.IDLE:
				_set_idle_tool()
			elif selected_building != null:
				_select_building(null)
			return

		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			match current_state:
				ToolState.IDLE:
					var b := building_system.get_building_at_tile(tile)
					_select_building(b)
				ToolState.PLACING_BUILDING:
					_try_place_active_building(world_pos)
				ToolState.DRAWING_WIRE:
					_begin_wire_action(tile)
				ToolState.DELETING:
					_is_dragging_delete = true
					_delete_at_tile(tile)


func _handle_wire_rotate_key(clockwise: bool) -> void:
	var step := 1 if clockwise else -1
	var tile := grid_system.pos_to_tile(get_global_mouse_position())
	if wire_system != null and wire_system.has_method("has_wire") and wire_system.has_wire(tile):
		if wire_system.get_wire_type(tile) == "wire":
			var cur_dir: Vector2i = wire_system.get_wire_dir(tile)
			var idx := WIRE_DIRS.find(cur_dir)
			if idx == -1:
				idx = wire_dir_index
			idx = posmod(idx + step, WIRE_DIRS.size())
			wire_dir_index = idx
			var tier: int = wire_system.get_wire_tier(tile)
			wire_system.set_wire(tile, WIRE_DIRS[idx], tier)
			wire_system.set("current_wire_dir_index", wire_dir_index)
			return
	wire_dir_index = posmod(wire_dir_index + step, WIRE_DIRS.size())
	if wire_system != null and wire_system.has_method("set_current_wire_dir_index"):
		wire_system.set("current_wire_dir_index", wire_dir_index)


func _on_select_building_tool(def_id: StringName) -> void:
	var def := _get_building_def(def_id)
	if def == null:
		return
	var tool_key := "b:%s" % String(def_id)
	if current_state == ToolState.PLACING_BUILDING and placing_def != null and placing_def.id == def_id and placing_blueprint_config.is_empty():
		_set_idle_tool()
		return
	_cancel_wire_drag()
	current_state = ToolState.PLACING_BUILDING
	placing_def = def
	placing_rot = 0
	placing_blueprint_config = {}
	hud.set_active_tool(tool_key)


func _on_select_wire_tool(kind: String, tier: int) -> void:
	var tool_key := "w:%s:%d" % [kind, tier]
	if current_state == ToolState.DRAWING_WIRE and active_wire_kind == kind and active_wire_tier == tier:
		_set_idle_tool()
		return
	_cancel_wire_drag()
	current_state = ToolState.DRAWING_WIRE
	active_wire_kind = kind
	active_wire_tier = clampi(tier, 1, 3)
	placing_def = null
	placing_blueprint_config = {}
	hud.set_active_tool(tool_key)


func _on_select_delete_tool() -> void:
	if current_state == ToolState.DELETING:
		_set_idle_tool()
		return
	_cancel_wire_drag()
	current_state = ToolState.DELETING
	placing_def = null
	placing_blueprint_config = {}
	hud.set_active_tool("delete")


func _set_idle_tool() -> void:
	_cancel_wire_drag()
	_is_dragging_delete = false
	current_state = ToolState.IDLE
	placing_def = null
	placing_blueprint_config = {}
	hud.set_active_tool("")


func _select_building(b: BuildingBase) -> void:
	selected_building = b
	var events := _get_events()
	if events != null:
		events.building_selected.emit(b)
	else:
		inspector.inspect_building(b)


func _try_place_active_building(world_pos: Vector2) -> void:
	if placing_def == null:
		return
	var eff_fp := BuildingBase.get_rotated_footprint(placing_def.footprint, placing_rot)
	var origin := grid_system.world_to_origin_tile(world_pos, eff_fp)
	if not grid_system.can_place(origin, eff_fp):
		_post_toast("Cannot place here: blocked or out of bounds", "warning")
		return
	if not economy_manager.can_afford(placing_def.build_cost_credits):
		_post_toast("Need $%.0f Credits to build %s" % [placing_def.build_cost_credits, placing_def.display_name], "warning")
		return

	var placed := building_system.place_building(placing_def, origin, placing_rot)
	if placed == null:
		return
	economy_manager.spend_credits(placing_def.build_cost_credits)
	if not placing_blueprint_config.is_empty():
		placed.apply_config(placing_blueprint_config)
	_sync_compute_budget()


func _rotate_placed_building(b: BuildingBase) -> void:
	if b == null or not is_instance_valid(b) or b.definition == null or not b.definition.rotatable:
		return
	var def: BuildingDefinition = b.definition
	var next_rot: int = (b.rotation_steps + 1) % 4
	var next_fp := BuildingBase.get_rotated_footprint(def.footprint, next_rot)
	var origin := b.origin_tile
	var state := b.serialize_state()
	var old_id := b.building_id

	# Check whether rotated footprint fits (ignoring self)
	if not grid_system.is_rect_in_bounds(origin, next_fp):
		_post_toast("Cannot rotate: out of bounds", "warning")
		return
	for x in range(next_fp.x):
		for y in range(next_fp.y):
			var t := origin + Vector2i(x, y)
			var occ := grid_system.get_building_id_at(t)
			if occ != -1 and occ != old_id:
				_post_toast("Cannot rotate: space blocked", "warning")
				return

	# Cleanly re-place with same ID and state so ports & grid stay 100% synced
	building_system.remove_building(old_id)
	var rebuilt := building_system.place_building(def, origin, next_rot, old_id)
	if rebuilt != null:
		rebuilt.deserialize_state(state)
		_select_building(rebuilt)
	_sync_compute_budget()


func _demolish_building(b: BuildingBase) -> void:
	if b == null or not is_instance_valid(b) or b.definition == null:
		return
	if b.definition.id == &"core":
		_post_toast("Core Hub cannot be demolished", "warning")
		return
	var refund := b.definition.build_cost_credits * b.definition.refund_ratio
	var was_selected := (selected_building == b)
	if building_system.remove_building(b.building_id):
		if not economy_manager.sandbox_free_mode and refund > 0.0:
			economy_manager.add_credits(refund)
		if was_selected:
			_select_building(null)
		_sync_compute_budget()


func _delete_at_tile(tile: Vector2i) -> void:
	if not grid_system.is_tile_in_bounds(tile):
		return
	var b := building_system.get_building_at_tile(tile)
	if b != null:
		if b.definition != null and b.definition.id != &"core":
			_demolish_building(b)
		return
	if wire_system != null and wire_system.has_method("has_wire") and wire_system.has_wire(tile):
		wire_system.remove_wire(tile)


func _begin_wire_action(tile: Vector2i) -> void:
	if wire_system == null or not grid_system.is_tile_in_bounds(tile):
		return
	if active_wire_kind == "crossing":
		if grid_system.get_building_id_at(tile) == -1 and wire_system.has_method("set_crossing"):
			wire_system.set_crossing(tile, active_wire_tier)
		return
	if active_wire_kind == "junction":
		if grid_system.get_building_id_at(tile) == -1 and wire_system.has_method("set_junction"):
			var dir := WIRE_DIRS[posmod(wire_dir_index, WIRE_DIRS.size())]
			wire_system.set_junction(tile, [dir], active_wire_tier)
		return

	# Classic wire drag
	_is_dragging_wire = true
	wire_system.set("is_previewing", true)
	wire_system.set("preview_tier", active_wire_tier)
	wire_system.set("preview_wire_type", 0)
	wire_system.set("preview_points", [tile])


func _extend_wire_drag(target_tile: Vector2i) -> void:
	if wire_system == null or not grid_system.is_tile_in_bounds(target_tile):
		return
	var pts: Array = wire_system.get("preview_points")
	if pts.is_empty():
		return
	var last_tile: Vector2i = pts[pts.size() - 1]
	if last_tile == target_tile:
		return

	var existing_idx := pts.find(target_tile)
	if existing_idx != -1:
		pts.resize(existing_idx + 1)
	else:
		var cur := last_tile
		var steps := 0
		while cur != target_tile and steps < 64 and pts.size() < MAX_WIRE_DRAG_TILES:
			steps += 1
			var dx := signi(target_tile.x - cur.x)
			var dy := signi(target_tile.y - cur.y)
			cur += Vector2i(dx, dy)
			if not grid_system.is_tile_in_bounds(cur):
				break
			if not pts.has(cur):
				pts.append(cur)

	if pts.size() >= 2:
		var tail_dir: Vector2i = pts[pts.size() - 1] - pts[pts.size() - 2]
		var found := WIRE_DIRS.find(tail_dir)
		if found != -1:
			wire_dir_index = found
			wire_system.set("current_wire_dir_index", wire_dir_index)

	wire_system.set("preview_points", pts)


func _commit_wire_drag() -> void:
	_is_dragging_wire = false
	if wire_system == null or not wire_system.has_method("set_wire"):
		return
	var pts: Array = wire_system.get("preview_points")
	for i in range(pts.size()):
		var p: Vector2i = pts[i]
		if not grid_system.is_tile_in_bounds(p):
			continue
		if grid_system.get_building_id_at(p) != -1:
			continue

		var dir := WIRE_DIRS[posmod(wire_dir_index, WIRE_DIRS.size())]
		if pts.size() > 1:
			if i < pts.size() - 1:
				dir = pts[i + 1] - p
			else:
				dir = p - pts[i - 1]

		if not wire_system.has_wire(p):
			wire_system.set_wire(p, dir, active_wire_tier)
		else:
			var wtype: String = wire_system.get_wire_type(p)
			if wtype == "wire":
				var existing_dir: Vector2i = wire_system.get_wire_dir(p)
				if existing_dir == dir:
					wire_system.set_wire_tier(p, active_wire_tier)
				else:
					var next_t := p + existing_dir
					var is_mid := i > 0 and i < pts.size() - 1
					var existing_conn: bool = wire_system.has_wire(next_t) or grid_system.get_building_id_at(next_t) != -1
					if is_mid or existing_conn:
						wire_system.set_junction(p, [existing_dir, dir], active_wire_tier)
					else:
						wire_system.set_wire(p, dir, active_wire_tier)
			elif wtype == "junction":
				wire_system.add_junction_dir(p, dir)
				wire_system.set_wire_tier(p, active_wire_tier)
			elif wtype == "crossing":
				wire_system.set_wire_tier(p, active_wire_tier)

	_cancel_wire_drag()


func _cancel_wire_drag() -> void:
	_is_dragging_wire = false
	if wire_system != null and wire_system.has_method("set_preview_points"):
		wire_system.set("is_previewing", false)
		wire_system.set("preview_points", [])


func copy_selected_blueprint() -> void:
	if selected_building == null or not is_instance_valid(selected_building) or selected_building.definition == null:
		_post_toast("Select a machine first to copy its blueprint", "warning")
		return
	if selected_building.definition.id == &"core":
		_post_toast("Core Hub cannot be blueprinted", "warning")
		return

	var cfg: Dictionary = {}
	if selected_building is SourceMachine:
		var sm := selected_building as SourceMachine
		cfg = {"mode": sm.mode, "constant_value": sm.constant_value, "sequence_type": sm.sequence_type}
	elif selected_building is OperatorMachine:
		var om := selected_building as OperatorMachine
		cfg = {"op": om.op, "div_mode": om.div_mode}
	elif selected_building is RoutingMachine:
		var rm := selected_building as RoutingMachine
		cfg = {
			"route_mode": rm.route_mode,
			"ratio_a": rm.ratio_a,
			"ratio_b": rm.ratio_b,
			"predicate": rm.predicate,
			"compare_value": rm.compare_value_str,
		}
	elif selected_building is FormulaMachine:
		var fm := selected_building as FormulaMachine
		cfg = {
			"tier": fm.tier,
			"max_vars": fm.max_vars,
			"max_complexity": fm.max_complexity,
			"expression": fm.expression,
			"error_policy": fm.error_policy,
		}
	elif selected_building is ComputeGenerator:
		cfg = {"compute_capacity": (selected_building as ComputeGenerator).compute_capacity}

	copied_blueprint = {
		"def_id": selected_building.definition.id,
		"display_name": selected_building.definition.display_name,
		"rot": selected_building.rotation_steps,
		"config": cfg,
	}
	hud.set_blueprint_available(true, selected_building.definition.display_name)
	_post_toast("Copied blueprint: %s" % selected_building.definition.display_name, "info")


func paste_blueprint() -> void:
	if copied_blueprint.is_empty():
		_post_toast("No blueprint copied (select a machine and press Ctrl+C)", "warning")
		return
	var def_id: StringName = copied_blueprint["def_id"]
	var def := _get_building_def(def_id)
	if def == null:
		return
	if not research_manager.sandbox_unlocked and def.required_tech != &"" and not research_manager.is_building_unlocked(def_id):
		_post_toast("Blueprint machine is locked in Tech Tree", "warning")
		return
	_cancel_wire_drag()
	current_state = ToolState.PLACING_BUILDING
	placing_def = def
	placing_rot = int(copied_blueprint.get("rot", 0))
	placing_blueprint_config = (copied_blueprint.get("config", {}) as Dictionary).duplicate(true)
	hud.set_active_tool("b:%s" % String(def_id))


func set_game_speed(spd: float) -> void:
	var clamped := maxf(0.0, spd)
	if clamped > 0.0:
		_last_nonzero_speed = clamped
	sim_clock.set_speed(clamped)
	building_system.set_sim_speed(clamped)
	var events := _get_events()
	if events != null:
		events.game_speed_changed.emit(clamped)


func toggle_pause() -> void:
	if is_zero_approx(sim_clock.game_speed):
		set_game_speed(_last_nonzero_speed)
	else:
		set_game_speed(0.0)


func _sync_compute_budget() -> void:
	economy_manager.update_compute(
		building_system.get_total_compute_draw(),
		building_system.get_total_compute_bonus()
	)


func build_save_payload() -> Dictionary:
	var cam_data := {"x": 0.0, "y": 0.0, "zoom": 1.0}
	if camera != null:
		cam_data = {
			"x": camera.position.x,
			"y": camera.position.y,
			"zoom": camera.zoom.x,
		}
	var wires_data: Array = wire_system.serialize_wires() if (wire_system != null and wire_system.has_method("serialize_wires")) else []
	var items_data: Array = wire_system.serialize_items() if (wire_system != null and wire_system.has_method("serialize_items")) else []

	return {
		"mode": game_mode,
		"defense_mode_enabled": defense_mode_enabled,
		"sim_clock": sim_clock.serialize(),
		"economy": economy_manager.serialize(),
		"research": research_manager.serialize(),
		"camera": cam_data,
		"buildings": building_system.serialize_buildings(),
		"wires": wires_data,
		"wire_items": items_data,
	}


func load_save_payload(data: Dictionary) -> bool:
	if data.is_empty():
		return false

	_select_building(null)
	_set_idle_tool()

	building_system.clear()
	if wire_system != null and wire_system.has_method("clear"):
		wire_system.clear()
	grid_system.clear()

	game_mode = str(data.get("mode", game_mode))
	if data.has("defense_mode_enabled"):
		defense_mode_enabled = bool(data.get("defense_mode_enabled", false))
		building_system.set_defense_mode(defense_mode_enabled)
		_sync_defense_dummy()

	var clk_d: Variant = data.get("sim_clock", {})
	if clk_d is Dictionary:
		sim_clock.deserialize(clk_d)

	var res_d: Variant = data.get("research", {})
	if res_d is Dictionary:
		research_manager.deserialize(res_d)

	var econ_d: Variant = data.get("economy", {})
	if econ_d is Dictionary:
		economy_manager.deserialize(econ_d)

	var catalog_lookup := _build_catalog_lookup()
	var b_arr: Variant = data.get("buildings", [])
	if b_arr is Array:
		building_system.deserialize_buildings(b_arr, catalog_lookup)
	_ensure_core_placed()

	if wire_system != null and wire_system.has_method("deserialize_wires"):
		var w_arr: Variant = data.get("wires", [])
		if w_arr is Array:
			wire_system.deserialize_wires(w_arr)
	if wire_system != null and wire_system.has_method("deserialize_items"):
		var it_arr: Variant = data.get("wire_items", [])
		if it_arr is Array:
			wire_system.deserialize_items(it_arr)

	var cam_d: Variant = data.get("camera", {})
	if camera != null and cam_d is Dictionary:
		camera.position = Vector2(float(cam_d.get("x", 0.0)), float(cam_d.get("y", 0.0)))
		var z := clampf(float(cam_d.get("zoom", 1.0)), 0.25, 3.0)
		camera.zoom = Vector2(z, z)
		target_zoom = Vector2(z, z)

	_sync_compute_budget()
	set_game_speed(sim_clock.game_speed)
	if hud != null:
		hud.game_mode = game_mode
		hud.defense_mode_enabled = defense_mode_enabled
		hud.refresh_all()
	return true


func save_to_slot(slot: String, is_auto: bool = false) -> bool:
	var sm := _get_save_manager()
	if sm == null:
		return false
	var ok: bool = sm.save_game(slot, build_save_payload())
	if ok:
		_post_toast("Autosaved factory" if is_auto else ("Saved game to %s" % slot), "success")
	else:
		_post_toast("Failed to save game!", "error")
	return ok


func _return_to_main_menu() -> void:
	var sm := _get_save_manager()
	if sm != null and bool(sm.autosave_enabled):
		sm.save_game(sm.SLOT_AUTOSAVE, build_save_payload())
	get_tree().change_scene_to_file("res://main_menu.tscn")


func _wire_kind_to_enum(kind: String) -> int:
	match kind:
		"junction":
			return 1
		"crossing":
			return 2
		_:
			return 0


func _build_catalog_lookup() -> Dictionary:
	var lookup := {}
	var reg := _get_registry()
	var all_defs: Array = reg.get_all_buildings() if reg != null else BuildingDefinition.build_default_catalog()
	for d in all_defs:
		if d is BuildingDefinition:
			lookup[String(d.id)] = d
			lookup[d.id] = d
	return lookup


func _get_building_def(def_id: StringName) -> BuildingDefinition:
	var reg := _get_registry()
	if reg != null:
		var d = reg.get_building(def_id)
		if d is BuildingDefinition:
			return d as BuildingDefinition
	for d in BuildingDefinition.build_default_catalog():
		if d.id == def_id:
			return d
	return null


func _is_text_input_focused() -> bool:
	var fo := get_viewport().gui_get_focus_owner()
	return fo is LineEdit or fo is TextEdit


func _is_mouse_over_ui() -> bool:
	var hovered := get_viewport().gui_get_hovered_control()
	return hovered != null


func _post_toast(text: String, level: String = "info") -> void:
	var events := _get_events()
	if events != null:
		events.post_notification(text, level)
	elif hud != null:
		hud.push_toast(text, level)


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


func _get_save_manager() -> Node:
	var tree := get_tree()
	if tree != null and tree.root != null:
		return tree.root.get_node_or_null("SaveManager")
	return null
