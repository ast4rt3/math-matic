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
	SELECTING,
	PASTING_BLUEPRINT,
}

@onready var ground_layer: TileMapLayer = $GroundLayer
@onready var camera: Camera2D = $Camera2D

var sim_clock: SimClock
var grid_system: GridSystem
var wire_system: Node2D
var building_system: BuildingSystem
var economy_manager: EconomyManager
var research_manager: ResearchManager
var field_guide: FieldGuideManager

var hud: TycoonHUD
var inspector: BuildingInspector
var tech_modal: TechTreeModal
var field_guide_modal: FieldGuideModal
var blueprint_modal: BlueprintModal
var wire_tooltip: WireTooltip
var _overlay_layer: CanvasLayer
var _modal_layer: CanvasLayer
var _drafting_floor: _DraftingFloor
var _floating_popups: _FloatingPopups
var _selection_overlay: _SelectionOverlay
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
var _preferred_wire_tier: int = 0 # 0 = auto highest unlocked basic belt tier
var wire_dir_index: int = 0
var _is_dragging_wire: bool = false
var _is_dragging_delete: bool = false
var _quick_wire_active: bool = false
var _quick_wire_prev_kind: String = "wire"
var _quick_delete_active: bool = false
var _quick_delete_warned_core: bool = false
var _last_quick_delete_tile: Vector2i = INVALID_TILE

# Selection / hover / multi-selection / blueprint
const CLICK_DRAG_THRESHOLD_PX: float = 6.0
var selected_building: BuildingBase = null
var hovered_building: BuildingBase = null
var copied_blueprint: Dictionary = {}
var _clipboard_blueprint: Dictionary = {}
var _clipboard_bp_rev: int = 0

var _m1_drag_pending: bool = false
var _m1_drag_exceeded_threshold: bool = false
var _m1_press_screen_pos: Vector2 = Vector2.ZERO
var _m1_press_world_pos: Vector2 = Vector2.ZERO
var _m1_pressed_building: BuildingBase = null
var _is_dragging_select: bool = false
var _select_drag_start_tile: Vector2i = Vector2i.ZERO
var _select_drag_current_tile: Vector2i = Vector2i.ZERO
var _selected_building_ids: Array[int] = []
var _selected_wire_tiles: Array[Vector2i] = []

var _loaded_unseen_unlocks: Array = []
var _has_loaded_unseen_unlocks: bool = false

# Camera & autosave
var target_zoom: Vector2 = Vector2.ONE
var cam_pan_speed: float = 650.0
var _last_nonzero_speed: float = 1.0
var _autosave_timer: float = 0.0

# Hover / wire inspection throttling & ghost dirty cache
const WIRE_INSPECT_INTERVAL_SEC: float = 0.12
const INVALID_TILE := Vector2i(2147483647, 2147483647)
var _last_wire_inspect_tile: Vector2i = INVALID_TILE
var _wire_inspect_timer: float = 0.0
var _ghost_last_mode: int = 0 # 0=hidden, 1=placing, 2=deleting, 3=blueprint
var _ghost_last_def: BuildingDefinition = null
var _ghost_last_tile: Vector2i = INVALID_TILE
var _ghost_last_rot: int = -1
var _ghost_last_valid: bool = false
var _ghost_last_bp_rev: int = -1
var _ghost_last_bp_reason: String = ""


class _DraftingFloor extends Node2D:
	const COLOR_OUTER_BG := Color(0.028, 0.043, 0.078, 1.0)
	const COLOR_FLOOR_BG := Color(0.043, 0.067, 0.118, 1.0) # #0B111E
	const COLOR_MINOR_GRID := Color(0.11, 0.17, 0.27, 0.45)
	const COLOR_MAJOR_GRID := Color(0.16, 0.25, 0.39, 0.65)
	const COLOR_TICK := Color(0.32, 0.46, 0.66, 0.58)
	const COLOR_AXIS_GLOW := Color(0.957, 0.725, 0.259, 0.14)
	const COLOR_AXIS_CORE := Color(0.957, 0.725, 0.259, 0.46)
	const COLOR_AXIS_TEXT := Color(0.957, 0.725, 0.259, 0.62)
	const COLOR_FRAME_OUTER := Color(0.243, 0.337, 0.494, 0.90) # #3E567E
	const COLOR_FRAME_INNER := Color(0.957, 0.725, 0.259, 0.35)
	const COLOR_FRAME_GOLD := Color(0.957, 0.725, 0.259, 0.85)

	var bounds_rect: Rect2 = Rect2(-1616.0, -1232.0, 3600.0, 2400.0)
	var camera_ref: Camera2D = null
	var _last_cam_pos: Vector2 = Vector2(1e9, 1e9)
	var _last_cam_zoom: Vector2 = Vector2.ZERO
	var _last_vp_size: Vector2 = Vector2.ZERO

	func set_bounds(rect: Rect2) -> void:
		bounds_rect = rect
		queue_redraw()

	func sync_camera(cam: Camera2D) -> void:
		camera_ref = cam
		if cam == null:
			return
		var vp := get_viewport()
		var vp_size := vp.get_visible_rect().size if vp != null else Vector2(1280.0, 720.0)
		if cam.position.distance_squared_to(_last_cam_pos) > 0.25 or cam.zoom.distance_squared_to(_last_cam_zoom) > 0.0001 or vp_size != _last_vp_size:
			_last_cam_pos = cam.position
			_last_cam_zoom = cam.zoom
			_last_vp_size = vp_size
			queue_redraw()

	func _draw() -> void:
		var vp := get_viewport()
		var vp_size := vp.get_visible_rect().size if vp != null else Vector2(1280.0, 720.0)
		var zoom_x := 1.0
		var cam_pos := Vector2.ZERO
		if camera_ref != null:
			zoom_x = maxf(0.1, camera_ref.zoom.x)
			cam_pos = camera_ref.position

		var half_view := (vp_size / zoom_x) * 0.5 + Vector2(256.0, 256.0)
		var vis_rect := Rect2(cam_pos - half_view, half_view * 2.0)

		# Deep Prussian-Indigo background covering viewport, brighter drafting plate inside bounds
		draw_rect(vis_rect, COLOR_OUTER_BG, true)
		var plate := vis_rect.intersection(bounds_rect)
		if plate.size.x > 0.0 and plate.size.y > 0.0:
			draw_rect(plate, COLOR_FLOOR_BG, true)

		var min_x := maxf(bounds_rect.position.x, vis_rect.position.x)
		var max_x := minf(bounds_rect.end.x, vis_rect.end.x)
		var min_y := maxf(bounds_rect.position.y, vis_rect.position.y)
		var max_y := minf(bounds_rect.end.y, vis_rect.end.y)

		if max_x > min_x and max_y > min_y:
			# Subtle 16px minor grid (smooth fade when zoomed far out) — batched into 1 draw_multiline call
			var minor_alpha := clampf((zoom_x - 0.32) / 0.35, 0.0, 1.0)
			if minor_alpha > 0.02:
				var minor_col := Color(COLOR_MINOR_GRID.r, COLOR_MINOR_GRID.g, COLOR_MINOR_GRID.b, COLOR_MINOR_GRID.a * minor_alpha)
				var minor_pts := PackedVector2Array()
				var sx := ceilf(min_x / float(TILE_SIZE)) * float(TILE_SIZE)
				var x := sx
				while x <= max_x:
					if int(round(x)) % 128 != 0:
						minor_pts.append(Vector2(x, min_y))
						minor_pts.append(Vector2(x, max_y))
					x += float(TILE_SIZE)
				var sy := ceilf(min_y / float(TILE_SIZE)) * float(TILE_SIZE)
				var y := sy
				while y <= max_y:
					if int(round(y)) % 128 != 0:
						minor_pts.append(Vector2(min_x, y))
						minor_pts.append(Vector2(max_x, y))
					y += float(TILE_SIZE)
				if minor_pts.size() >= 2:
					draw_multiline(minor_pts, minor_col, 1.0)

			# Crisp 128px (8-tile) major drafting squares — batched into 1 draw_multiline call
			var maj_step := 128.0
			var mx0 := ceilf(min_x / maj_step) * maj_step
			var my0 := ceilf(min_y / maj_step) * maj_step
			var major_pts := PackedVector2Array()
			var mx := mx0
			while mx <= max_x:
				if not is_zero_approx(mx):
					major_pts.append(Vector2(mx, min_y))
					major_pts.append(Vector2(mx, max_y))
				mx += maj_step
			var my := my0
			while my <= max_y:
				if not is_zero_approx(my):
					major_pts.append(Vector2(min_x, my))
					major_pts.append(Vector2(max_x, my))
				my += maj_step
			if major_pts.size() >= 2:
				draw_multiline(major_pts, COLOR_MAJOR_GRID, 1.0)

			# Delicate '+' crosshair ticks at major intersections — batched into 1 draw_multiline call
			if zoom_x >= 0.38:
				var arm := 3.5
				var tick_pts := PackedVector2Array()
				mx = mx0
				while mx <= max_x:
					my = my0
					while my <= max_y:
						tick_pts.append(Vector2(mx - arm, my))
						tick_pts.append(Vector2(mx + arm, my))
						tick_pts.append(Vector2(mx, my - arm))
						tick_pts.append(Vector2(mx, my + arm))
						my += maj_step
					mx += maj_step
				if tick_pts.size() >= 2:
					draw_multiline(tick_pts, COLOR_TICK, 1.0)

			# Luminous faint golden Cartesian axes X (y=0) and Y (x=0)
			if min_y <= 0.0 and max_y >= 0.0:
				draw_line(Vector2(min_x, 0.0), Vector2(max_x, 0.0), COLOR_AXIS_GLOW, 4.0)
				draw_line(Vector2(min_x, 0.0), Vector2(max_x, 0.0), COLOR_AXIS_CORE, 1.2)
			if min_x <= 0.0 and max_x >= 0.0:
				draw_line(Vector2(0.0, min_y), Vector2(0.0, max_y), COLOR_AXIS_GLOW, 4.0)
				draw_line(Vector2(0.0, min_y), Vector2(0.0, max_y), COLOR_AXIS_CORE, 1.2)

			# Coordinate ticks every 8 tiles (128px) & +X/+Y markers
			var font := ThemeDB.fallback_font
			if font != null and zoom_x >= 0.45:
				var font_sz := 10
				var axis_tick_pts := PackedVector2Array()
				if min_y <= 24.0 and max_y >= -24.0:
					mx = mx0
					while mx <= max_x:
						var tile_x := int(round(mx / float(TILE_SIZE)))
						if tile_x != 0:
							axis_tick_pts.append(Vector2(mx, -3.5))
							axis_tick_pts.append(Vector2(mx, 3.5))
							var lbl := "+%d" % tile_x if tile_x > 0 else str(tile_x)
							draw_string(font, Vector2(mx + 4.0, 12.0), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz, COLOR_AXIS_TEXT)
						mx += maj_step
					# +X directional label near right edge of visible axis
					var x_label_pos := minf(bounds_rect.end.x - 28.0, vis_rect.end.x - 40.0)
					if x_label_pos > 96.0:
						draw_string(font, Vector2(x_label_pos, -8.0), "+X", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, COLOR_FRAME_GOLD)

				if min_x <= 28.0 and max_x >= -28.0:
					my = my0
					while my <= max_y:
						var tile_y := int(round(my / float(TILE_SIZE)))
						if tile_y != 0:
							axis_tick_pts.append(Vector2(-3.5, my))
							axis_tick_pts.append(Vector2(3.5, my))
							var lbl := "+%d" % tile_y if tile_y > 0 else str(tile_y)
							draw_string(font, Vector2(6.0, my + 3.5), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz, COLOR_AXIS_TEXT)
						my += maj_step
					var y_label_pos := minf(bounds_rect.end.y - 16.0, vis_rect.end.y - 36.0)
					if y_label_pos > 96.0:
						draw_string(font, Vector2(8.0, y_label_pos), "+Y", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, COLOR_FRAME_GOLD)

				if axis_tick_pts.size() >= 2:
					draw_multiline(axis_tick_pts, COLOR_AXIS_CORE, 1.2)

		# Refined architectural blueprint frame around MapBounds
		var outer := bounds_rect
		var inner := bounds_rect.grow(-6.0)
		draw_rect(outer, COLOR_FRAME_OUTER, false, 2.0)
		draw_rect(inner, COLOR_FRAME_INNER, false, 1.0)
		var b_len := 28.0
		var bracket_pts := PackedVector2Array([
			outer.position, outer.position + Vector2(b_len, 0.0),
			outer.position, outer.position + Vector2(0.0, b_len),
			Vector2(outer.end.x, outer.position.y), Vector2(outer.end.x - b_len, outer.position.y),
			Vector2(outer.end.x, outer.position.y), Vector2(outer.end.x, outer.position.y + b_len),
			Vector2(outer.position.x, outer.end.y), Vector2(outer.position.x + b_len, outer.end.y),
			Vector2(outer.position.x, outer.end.y), Vector2(outer.position.x, outer.end.y - b_len),
			outer.end, outer.end - Vector2(b_len, 0.0),
			outer.end, outer.end - Vector2(0.0, b_len),
		])
		draw_multiline(bracket_pts, COLOR_FRAME_GOLD, 2.5)


class _FloatingPopups extends Node2D:
	const MAX_POPUPS: int = 16
	var _popups: Array[Dictionary] = []

	func spawn(world_pos: Vector2, text: String, color: Color, duration: float = 1.45, font_size: int = 12) -> void:
		if _popups.size() >= MAX_POPUPS:
			_popups.remove_at(0)
		var jitter_x := randf_range(-28.0, 28.0)
		var spawn_pos := world_pos + Vector2(jitter_x, randf_range(-10.0, 6.0))
		# Avoid overlapping vertical stacks by pushing upward past nearby active popups
		for _pass in range(4):
			var bumped := false
			for existing in _popups:
				var ep: Vector2 = existing["pos"]
				if absf(ep.x - spawn_pos.x) < 58.0 and absf(ep.y - spawn_pos.y) < 18.0:
					spawn_pos.y -= 18.0
					bumped = true
			if not bumped:
				break
		_popups.append({
			"pos": spawn_pos,
			"vel": Vector2(randf_range(-5.0, 5.0), -26.0),
			"text": text,
			"color": color,
			"age": 0.0,
			"duration": duration,
			"font_size": font_size,
		})
		queue_redraw()

	func step(delta: float) -> void:
		if _popups.is_empty():
			return
		var i := _popups.size() - 1
		while i >= 0:
			var p: Dictionary = _popups[i]
			p["age"] = float(p["age"]) + delta
			if float(p["age"]) >= float(p["duration"]):
				_popups.remove_at(i)
			else:
				var t := float(p["age"]) / float(p["duration"])
				var drag := 1.0 - t * 0.55
				var cur_pos: Vector2 = p["pos"]
				var cur_vel: Vector2 = p["vel"]
				p["pos"] = cur_pos + cur_vel * drag * delta
			i -= 1
		queue_redraw()

	func _draw() -> void:
		if _popups.is_empty():
			return
		var font := ThemeDB.fallback_font
		if font == null:
			return
		for p in _popups:
			var age: float = float(p["age"])
			var dur: float = maxf(0.1, float(p["duration"]))
			var t := clampf(age / dur, 0.0, 1.0)
			var fade_in := clampf(t / 0.14, 0.0, 1.0)
			var fade_out := clampf((1.0 - t) / 0.35, 0.0, 1.0)
			var alpha := minf(fade_in, fade_out)
			var pos: Vector2 = p["pos"]
			var text: String = str(p["text"])
			var col: Color = p["color"]
			var fsz: int = int(p["font_size"])
			var sz := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz)
			var pill := Rect2(pos - Vector2(sz.x * 0.5 + 6.0, sz.y + 2.0), Vector2(sz.x + 12.0, sz.y + 6.0))
			draw_rect(pill, Color(0.055, 0.086, 0.149, 0.78 * alpha), true)
			draw_rect(pill, Color(col.r, col.g, col.b, 0.65 * alpha), false, 1.0)
			var text_pos := Vector2(pos.x - sz.x * 0.5, pos.y - 1.0)
			draw_string(font, text_pos + Vector2(1.0, 1.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color(0.0, 0.0, 0.0, 0.55 * alpha))
			draw_string(font, text_pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color(col.r, col.g, col.b, alpha))


class _SelectionOverlay extends Node2D:
	const COLOR_MARQUEE_FILL := Color(0.298, 0.788, 0.941, 0.15)
	const COLOR_MARQUEE_BORDER := Color(0.298, 0.788, 0.941, 0.94)
	const COLOR_MARQUEE_BRACKET := Color(0.86, 0.97, 1.0, 0.96)
	const COLOR_SEL_FILL := Color(0.298, 0.788, 0.941, 0.14)
	const COLOR_SEL_BORDER := Color(0.298, 0.788, 0.941, 0.95)
	const COLOR_WIRE_FILL := Color(0.298, 0.788, 0.941, 0.20)
	const COLOR_WIRE_BORDER := Color(0.298, 0.788, 0.941, 0.85)

	var is_dragging: bool = false
	var drag_min_tile: Vector2i = Vector2i.ZERO
	var drag_max_tile: Vector2i = Vector2i.ZERO
	var building_rects: Array[Rect2] = []
	var wire_tiles: Array[Vector2i] = []

	func set_drag_tiles(a: Vector2i, b: Vector2i, dragging: bool) -> void:
		is_dragging = dragging
		drag_min_tile = Vector2i(mini(a.x, b.x), mini(a.y, b.y))
		drag_max_tile = Vector2i(maxi(a.x, b.x), maxi(a.y, b.y))
		queue_redraw()

	func set_selection(b_rects: Array[Rect2], w_tiles: Array[Vector2i]) -> void:
		building_rects = b_rects
		wire_tiles = w_tiles
		queue_redraw()

	func _draw() -> void:
		# Highlight selected wire tiles (batched border lines)
		if not wire_tiles.is_empty():
			var ts := float(TILE_SIZE)
			var wire_lines := PackedVector2Array()
			for t in wire_tiles:
				var p0 := Vector2(t) * ts + Vector2(1.0, 1.0)
				var sz := Vector2(ts - 2.0, ts - 2.0)
				draw_rect(Rect2(p0, sz), COLOR_WIRE_FILL, true)
				var p1 := p0 + Vector2(sz.x, 0.0)
				var p2 := p0 + sz
				var p3 := p0 + Vector2(0.0, sz.y)
				wire_lines.append(p0); wire_lines.append(p1)
				wire_lines.append(p1); wire_lines.append(p2)
				wire_lines.append(p2); wire_lines.append(p3)
				wire_lines.append(p3); wire_lines.append(p0)
			if wire_lines.size() >= 2:
				draw_multiline(wire_lines, COLOR_WIRE_BORDER, 1.2)

		# Highlight selected buildings with crisp cyan frames + corner brackets
		if not building_rects.is_empty():
			var bracket_lines := PackedVector2Array()
			for r in building_rects:
				var frame := r.grow(1.5)
				draw_rect(r, COLOR_SEL_FILL, true)
				draw_rect(frame, COLOR_SEL_BORDER, false, 1.7)
				var arm := minf(6.0, minf(frame.size.x, frame.size.y) * 0.28)
				bracket_lines.append(frame.position); bracket_lines.append(frame.position + Vector2(arm, 0.0))
				bracket_lines.append(frame.position); bracket_lines.append(frame.position + Vector2(0.0, arm))
				bracket_lines.append(Vector2(frame.end.x, frame.position.y)); bracket_lines.append(Vector2(frame.end.x - arm, frame.position.y))
				bracket_lines.append(Vector2(frame.end.x, frame.position.y)); bracket_lines.append(Vector2(frame.end.x, frame.position.y + arm))
				bracket_lines.append(Vector2(frame.position.x, frame.end.y)); bracket_lines.append(Vector2(frame.position.x + arm, frame.end.y))
				bracket_lines.append(Vector2(frame.position.x, frame.end.y)); bracket_lines.append(Vector2(frame.position.x, frame.end.y - arm))
				bracket_lines.append(frame.end); bracket_lines.append(frame.end - Vector2(arm, 0.0))
				bracket_lines.append(frame.end); bracket_lines.append(frame.end - Vector2(0.0, arm))
			if bracket_lines.size() >= 2:
				draw_multiline(bracket_lines, COLOR_MARQUEE_BRACKET, 2.0)

		# Active marquee drag box
		if is_dragging:
			var ts := float(TILE_SIZE)
			var tiles_span := drag_max_tile - drag_min_tile + Vector2i.ONE
			var rect := Rect2(Vector2(drag_min_tile) * ts, Vector2(tiles_span) * ts)
			draw_rect(rect, COLOR_MARQUEE_FILL, true)
			draw_rect(rect, COLOR_MARQUEE_BORDER, false, 1.6)
			var arm := minf(8.0, minf(rect.size.x, rect.size.y) * 0.35)
			var corners := PackedVector2Array([
				rect.position, rect.position + Vector2(arm, 0.0),
				rect.position, rect.position + Vector2(0.0, arm),
				Vector2(rect.end.x, rect.position.y), Vector2(rect.end.x - arm, rect.position.y),
				Vector2(rect.end.x, rect.position.y), Vector2(rect.end.x, rect.position.y + arm),
				Vector2(rect.position.x, rect.end.y), Vector2(rect.position.x + arm, rect.end.y),
				Vector2(rect.position.x, rect.end.y), Vector2(rect.position.x, rect.end.y - arm),
				rect.end, rect.end - Vector2(arm, 0.0),
				rect.end, rect.end - Vector2(0.0, arm),
			])
			draw_multiline(corners, COLOR_MARQUEE_BRACKET, 2.0)
			var font := ThemeDB.fallback_font
			if font != null and (tiles_span.x > 1 or tiles_span.y > 1):
				var dim_txt := "%d×%d" % [tiles_span.x, tiles_span.y]
				var sz := font.get_string_size(dim_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10)
				var pill := Rect2(rect.end + Vector2(4.0, -sz.y - 2.0), Vector2(sz.x + 8.0, sz.y + 4.0))
				draw_rect(pill, Color(0.055, 0.086, 0.149, 0.88), true)
				draw_rect(pill, COLOR_MARQUEE_BORDER, false, 1.0)
				draw_string(font, pill.position + Vector2(4.0, sz.y), dim_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, COLOR_MARQUEE_BRACKET)


class _PlacementGhost extends Node2D:
	const COLOR_PORT_IN := Color(0.180, 0.769, 0.714, 0.96) # Teal #2EC4B6
	const COLOR_PORT_OUT := Color(0.957, 0.725, 0.259, 0.96) # Gold #F4B942

	var def: BuildingDefinition = null
	var origin_tile: Vector2i = Vector2i.ZERO
	var rot_steps: int = 0
	var is_valid: bool = false
	var delete_tile: Vector2i = Vector2i.ZERO
	var show_delete_cursor: bool = false

	# Multi-entity blueprint preview data
	var show_blueprint: bool = false
	var bp_origin: Vector2i = Vector2i.ZERO
	var bp_size: Vector2i = Vector2i.ONE
	var bp_buildings: Array[Dictionary] = []
	var bp_wires: Array[Dictionary] = []
	var bp_valid: bool = false
	var bp_cost: float = 0.0
	var bp_cost_free: bool = false
	var bp_nerdy: bool = false
	var bp_reason: String = ""

	func _draw_dashed_rect(rect: Rect2, col: Color, dash: float = 5.0, gap: float = 3.5, width: float = 1.2) -> void:
		var corners := [
			rect.position,
			Vector2(rect.end.x, rect.position.y),
			rect.end,
			Vector2(rect.position.x, rect.end.y),
		]
		for edge_i in range(4):
			var a: Vector2 = corners[edge_i]
			var b: Vector2 = corners[(edge_i + 1) % 4]
			var total := a.distance_to(b)
			if total <= 0.1:
				continue
			var dir := (b - a) / total
			var d := 0.0
			while d < total:
				var seg_end := minf(d + dash, total)
				draw_line(a + dir * d, a + dir * seg_end, col, width, true)
				d += dash + gap

	func _draw_rounded_box(rect: Rect2, radius: float, fill: Color, border: Color, border_w: float) -> void:
		var r := minf(radius, minf(rect.size.x, rect.size.y) * 0.25)
		var pts := PackedVector2Array()
		var segs := 4
		var centers := [
			Vector2(rect.end.x - r, rect.position.y + r),
			Vector2(rect.end.x - r, rect.end.y - r),
			Vector2(rect.position.x + r, rect.end.y - r),
			Vector2(rect.position.x + r, rect.position.y + r),
		]
		var start_angles := [-PI * 0.5, 0.0, PI * 0.5, PI]
		for c_i in range(4):
			var c: Vector2 = centers[c_i]
			var a0: float = start_angles[c_i]
			for s in range(segs + 1):
				var ang := a0 + (PI * 0.5) * (float(s) / float(segs))
				pts.append(c + Vector2(cos(ang), sin(ang)) * r)
		draw_colored_polygon(pts, fill)
		pts.append(pts[0])
		draw_polyline(pts, border, border_w, true)

	func _draw_building_ports(b_def: BuildingDefinition, b_origin: Vector2i, b_rot: int, font: Font) -> void:
		for i in range(b_def.ports.size()):
			var port := b_def.ports[i]
			var local_t := BuildingBase.rotate_tile(port.local_tile, b_def.footprint, b_rot)
			var facing := BuildingBase.rotate_dir(port.facing, b_rot)
			var center := (Vector2(b_origin + local_t) + Vector2(0.5, 0.5)) * float(TILE_SIZE)
			var edge := center + Vector2(facing) * (float(TILE_SIZE) * 0.48)
			var dir_v := Vector2(facing)
			if port.role == PortDef.Role.INPUT:
				dir_v = -dir_v
			var perp := Vector2(-dir_v.y, dir_v.x)
			var pcol := COLOR_PORT_IN if port.role == PortDef.Role.INPUT else COLOR_PORT_OUT

			draw_circle(edge, 4.4, Color(0.055, 0.086, 0.149, 0.90))
			draw_arc(edge, 4.4, 0.0, TAU, 14, pcol, 1.2, true)
			var tip := edge + dir_v * 3.8
			var base := edge - dir_v * 2.6
			var tri := PackedVector2Array([tip, base + perp * 3.4, base - perp * 3.4])
			draw_colored_polygon(tri, pcol)

			if font != null and not port.label.is_empty():
				var lbl_pos := center - Vector2(facing) * 2.0 + Vector2(-3.0, 3.5)
				draw_string(font, lbl_pos, port.label, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, pcol)

	func _draw() -> void:
		if show_delete_cursor:
			var r := Rect2(Vector2(delete_tile) * float(TILE_SIZE), Vector2(TILE_SIZE, TILE_SIZE))
			_draw_rounded_box(r, 3.0, Color(0.97, 0.44, 0.44, 0.24), Color(0.973, 0.443, 0.443, 0.92), 1.6)
			_draw_dashed_rect(r.grow(2.0), Color(0.973, 0.443, 0.443, 0.65), 3.0, 2.5, 1.0)
			draw_line(r.position + Vector2(4, 4), r.end - Vector2(4, 4), Color(0.973, 0.443, 0.443, 0.95), 1.6, true)
			draw_line(Vector2(r.end.x - 4, r.position.y + 4), Vector2(r.position.x + 4, r.end.y - 4), Color(0.973, 0.443, 0.443, 0.95), 1.6, true)
			return

		if show_blueprint:
			var ts := float(TILE_SIZE)
			var outer_rect := Rect2(Vector2(bp_origin) * ts, Vector2(bp_size) * ts)
			var fill_ok := Color(0.204, 0.827, 0.600, 0.24)
			var fill_bad := Color(0.973, 0.443, 0.443, 0.28)
			var border_ok := Color(0.204, 0.827, 0.600, 0.94)
			var border_bad := Color(0.973, 0.443, 0.443, 0.95)
			var wire_col := Color(0.204, 0.827, 0.600, 0.88) if bp_valid else Color(0.973, 0.443, 0.443, 0.88)
			var wire_fill := Color(0.204, 0.827, 0.600, 0.18) if bp_valid else Color(0.973, 0.443, 0.443, 0.22)
			var dash_col := Color(0.204, 0.827, 0.600, 0.68) if bp_valid else Color(0.973, 0.443, 0.443, 0.72)

			_draw_dashed_rect(outer_rect.grow(3.0), dash_col, 6.0, 3.5, 1.3)
			var arm := 7.0
			var b_col := border_ok if bp_valid else border_bad
			var brk := PackedVector2Array([
				outer_rect.position, outer_rect.position + Vector2(arm, 0.0),
				outer_rect.position, outer_rect.position + Vector2(0.0, arm),
				Vector2(outer_rect.end.x, outer_rect.position.y), Vector2(outer_rect.end.x - arm, outer_rect.position.y),
				Vector2(outer_rect.end.x, outer_rect.position.y), Vector2(outer_rect.end.x, outer_rect.position.y + arm),
				Vector2(outer_rect.position.x, outer_rect.end.y), Vector2(outer_rect.position.x + arm, outer_rect.end.y),
				Vector2(outer_rect.position.x, outer_rect.end.y), Vector2(outer_rect.position.x, outer_rect.end.y - arm),
				outer_rect.end, outer_rect.end - Vector2(arm, 0.0),
				outer_rect.end, outer_rect.end - Vector2(0.0, arm),
			])
			draw_multiline(brk, b_col, 2.0)

			# Wire previews
			var wire_lines := PackedVector2Array()
			for w in bp_wires:
				var wt: Vector2i = bp_origin + (w["rel_tile"] as Vector2i)
				var wr := Rect2(Vector2(wt) * ts + Vector2(1.5, 1.5), Vector2(ts - 3.0, ts - 3.0))
				draw_rect(wr, wire_fill, true)
				var wc := (Vector2(wt) + Vector2(0.5, 0.5)) * ts
				var wtype: String = str(w.get("type", "wire"))
				if wtype == "crossing":
					wire_lines.append(wc + Vector2(-5.5, 0.0)); wire_lines.append(wc + Vector2(5.5, 0.0))
					wire_lines.append(wc + Vector2(0.0, -5.5)); wire_lines.append(wc + Vector2(0.0, 5.5))
				else:
					var dirs: Array = w.get("dirs", [])
					if wtype == "junction":
						draw_circle(wc, 2.6, wire_col)
					for d_var in dirs:
						if d_var is Vector2i:
							var dv := Vector2(d_var as Vector2i).normalized()
							var start_p := wc - dv * (4.5 if wtype == "wire" else 0.0)
							var end_p := wc + dv * 6.0
							wire_lines.append(start_p); wire_lines.append(end_p)
							var perp := Vector2(-dv.y, dv.x)
							var tip := wc + dv * 6.2
							var base := wc + dv * 2.2
							draw_colored_polygon(PackedVector2Array([tip, base + perp * 2.5, base - perp * 2.5]), wire_col)
			if wire_lines.size() >= 2:
				draw_multiline(wire_lines, wire_col, 2.0)

			# Building previews
			var font := ThemeDB.fallback_font
			for b_entry in bp_buildings:
				var b_def: BuildingDefinition = b_entry.get("def", null) as BuildingDefinition
				if b_def == null:
					continue
				var b_origin: Vector2i = bp_origin + (b_entry["rel_tile"] as Vector2i)
				var b_rot: int = int(b_entry.get("rot", 0))
				var b_fp: Vector2i = b_entry["fp"] as Vector2i
				var brect := Rect2(Vector2(b_origin) * ts, Vector2(b_fp) * ts)
				_draw_rounded_box(brect.grow(-1.0), 4.0, fill_ok if bp_valid else fill_bad, border_ok if bp_valid else border_bad, 1.8)
				if font != null:
					var lbl := b_def.display_name.left(7)
					var lsz := font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 8)
					var lpos := brect.get_center() + Vector2(-lsz.x * 0.5, lsz.y * 0.32)
					draw_string(font, lpos, lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.95, 0.98, 1.0, 0.92))
				_draw_building_ports(b_def, b_origin, b_rot, font)

			# Compact cost / status badge above top-left corner
			if font != null:
				var badge_txt := ""
				if bp_valid:
					if bp_cost_free or bp_cost <= 0.0:
						badge_txt = "Free | Rotate (R)"
					else:
						var unit := "Proofs" if bp_nerdy else "Coins"
						badge_txt = "%.0f %s | Rotate (R)" % [bp_cost, unit]
				else:
					badge_txt = bp_reason if not bp_reason.is_empty() else "Cannot place here"
				var bsz := font.get_string_size(badge_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10)
				var pill := Rect2(outer_rect.position + Vector2(0.0, -bsz.y - 10.0), Vector2(bsz.x + 12.0, bsz.y + 6.0))
				draw_rect(pill, Color(0.055, 0.086, 0.149, 0.92), true)
				draw_rect(pill, border_ok if bp_valid else border_bad, false, 1.2)
				draw_string(font, pill.position + Vector2(6.0, bsz.y + 1.0), badge_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, border_ok if bp_valid else border_bad)
			return

		if def == null:
			return

		var fp := BuildingBase.get_rotated_footprint(def.footprint, rot_steps)
		var rect := Rect2(Vector2(origin_tile) * float(TILE_SIZE), Vector2(fp) * float(TILE_SIZE))
		var fill_col := Color(0.18, 0.77, 0.71, 0.22) if is_valid else Color(0.97, 0.44, 0.44, 0.26)
		var border_col := Color(0.30, 0.79, 0.94, 0.92) if is_valid else Color(0.973, 0.443, 0.443, 0.95)
		var dash_col := Color(0.957, 0.725, 0.259, 0.55) if is_valid else Color(0.973, 0.443, 0.443, 0.65)

		_draw_rounded_box(rect.grow(-1.0), 4.0, fill_col, border_col, 1.8)
		_draw_dashed_rect(rect.grow(3.0), dash_col, 5.0, 3.5, 1.1)

		# Subtle corner registration brackets
		var arm := 6.0
		var b_col := Color(0.957, 0.725, 0.259, 0.90) if is_valid else Color(0.973, 0.443, 0.443, 0.95)
		draw_line(rect.position, rect.position + Vector2(arm, 0), b_col, 2.0)
		draw_line(rect.position, rect.position + Vector2(0, arm), b_col, 2.0)
		draw_line(Vector2(rect.end.x, rect.position.y), Vector2(rect.end.x - arm, rect.position.y), b_col, 2.0)
		draw_line(Vector2(rect.end.x, rect.position.y), Vector2(rect.end.x, rect.position.y + arm), b_col, 2.0)
		draw_line(Vector2(rect.position.x, rect.end.y), Vector2(rect.position.x + arm, rect.end.y), b_col, 2.0)
		draw_line(Vector2(rect.position.x, rect.end.y), Vector2(rect.position.x, rect.end.y - arm), b_col, 2.0)
		draw_line(rect.end, rect.end - Vector2(arm, 0), b_col, 2.0)
		draw_line(rect.end, rect.end - Vector2(0, arm), b_col, 2.0)

		# Draw crisp Teal (Input) / Gold (Output) directional port chevrons
		_draw_building_ports(def, origin_tile, rot_steps, ThemeDB.fallback_font)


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

	field_guide = FieldGuideManager.new()
	field_guide.name = "FieldGuideManager"
	add_child(field_guide)

	building_system = BuildingSystem.new()
	building_system.name = "BuildingSystem"
	building_system.grid_system = grid_system
	building_system.wire_system = wire_system
	building_system.field_guide = field_guide
	building_system.set_managers(economy_manager, research_manager)
	add_child(building_system)

	_drafting_floor = _DraftingFloor.new()
	_drafting_floor.name = "DraftingFloor"
	_drafting_floor.z_index = -10
	add_child(_drafting_floor)

	_floating_popups = _FloatingPopups.new()
	_floating_popups.name = "FloatingPopups"
	_floating_popups.z_index = 95
	add_child(_floating_popups)

	_selection_overlay = _SelectionOverlay.new()
	_selection_overlay.name = "SelectionOverlay"
	_selection_overlay.z_index = 25
	add_child(_selection_overlay)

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

	if _drafting_floor != null:
		var b_rect := Rect2(
			Vector2(grid_system.limit_left, grid_system.limit_top),
			Vector2(grid_system.limit_right - grid_system.limit_left, grid_system.limit_bottom - grid_system.limit_top)
		)
		_drafting_floor.set_bounds(b_rect)
		_drafting_floor.sync_camera(camera)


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

	field_guide_modal = FieldGuideModal.new()
	_modal_layer.add_child(field_guide_modal)
	field_guide_modal.setup(field_guide)

	blueprint_modal = BlueprintModal.new()
	_modal_layer.add_child(blueprint_modal)
	blueprint_modal.blueprint_load_requested.connect(_on_blueprint_load_requested)
	blueprint_modal.blueprint_save_current_requested.connect(_on_blueprint_save_current_requested)

	# Connect HUD actions (guarded via has_signal so HUD layout updates stay safe)
	if hud.has_signal("building_tool_selected"):
		hud.connect("building_tool_selected", _on_select_building_tool)
	if hud.has_signal("wire_tool_selected"):
		hud.connect("wire_tool_selected", _on_select_wire_tool)
	if hud.has_signal("delete_tool_selected"):
		hud.connect("delete_tool_selected", _on_select_delete_tool)
	if hud.has_signal("speed_selected"):
		hud.connect("speed_selected", set_game_speed)
	if hud.has_signal("tech_tree_requested"):
		hud.connect("tech_tree_requested", _toggle_tech_modal)
	if hud.has_signal("field_guide_requested"):
		hud.connect("field_guide_requested", _toggle_field_guide_modal)
	if hud.has_signal("pack_line_requested"):
		hud.connect("pack_line_requested", pack_selected_chain_into_recipe_box)
	if hud.has_signal("blueprint_copy_requested"):
		hud.connect("blueprint_copy_requested", copy_selected_blueprint)
	if hud.has_signal("blueprint_paste_requested"):
		hud.connect("blueprint_paste_requested", paste_blueprint)
	if hud.has_signal("save_requested"):
		hud.connect("save_requested", func(): save_to_slot("slot_1", false))
	if hud.has_signal("menu_requested"):
		hud.connect("menu_requested", _return_to_main_menu)
	if hud.has_signal("select_tool_requested"):
		hud.connect("select_tool_requested", _on_select_select_tool)
	if hud.has_signal("blueprints_requested"):
		hud.connect("blueprints_requested", func(): _toggle_blueprint_modal(false))
	if hud.has_signal("selection_copy_requested"):
		hud.connect("selection_copy_requested", copy_selected_blueprint)
	if hud.has_signal("selection_cut_requested"):
		hud.connect("selection_cut_requested", _cut_selection)
	if hud.has_signal("selection_delete_requested"):
		hud.connect("selection_delete_requested", _delete_multi_selection)
	if hud.has_signal("selection_save_blueprint_requested"):
		hud.connect("selection_save_blueprint_requested", _open_save_blueprint_modal)
	if hud.has_signal("selection_clear_requested"):
		hud.connect("selection_clear_requested", _clear_multi_selection)

	# Connect Inspector actions
	inspector.rotate_requested.connect(_rotate_placed_building)
	inspector.demolish_requested.connect(_demolish_building)
	inspector.blueprint_copy_requested.connect(func(b: BuildingBase):
		selected_building = b
		copy_selected_blueprint()
	)
	inspector.closed.connect(func():
		selected_building = null
		_sync_blueprint_modal_selection()
	)

	var events := _get_events()
	if events != null:
		events.defense_mode_changed.connect(_on_defense_mode_changed)
		events.tech_unlocked.connect(_on_world_tech_unlocked)
		events.number_delivered_to_core.connect(_on_number_delivered_popup)
		events.contract_completed.connect(_on_contract_completed_popup)
		if events.has_signal("nerdy_mode_changed"):
			events.connect("nerdy_mode_changed", _on_nerdy_mode_changed)
		if events.has_signal("aha_sticker_unlocked"):
			events.connect("aha_sticker_unlocked", _on_aha_sticker_popup)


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

	hud.set_field_guide(field_guide)
	hud.setup(economy_manager, research_manager, game_mode, defense_mode_enabled)
	if _has_loaded_unseen_unlocks and hud.has_method("set_unseen_unlocks"):
		hud.call("set_unseen_unlocks", _loaded_unseen_unlocks)
		_has_loaded_unseen_unlocks = false
	_sync_compute_budget()
	set_game_speed(sim_clock.game_speed)

	if loaded:
		_post_toast("Restored workshop save '%s'" % load_slot, "success")
	elif game_mode == "sandbox":
		_post_toast("Free Sandbox: Everything Unlocked & Free Building!", "info")
	else:
		_post_toast("Workshop Open! Connect Miners & Belts to your Delivery Hub!", "info")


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


var _popup_cooldown: float = 0.0


func _get_nexus_popup_anchor() -> Vector2:
	if building_system != null:
		var core := building_system.get_core_building()
		if core != null and is_instance_valid(core):
			var fp := BuildingBase.get_rotated_footprint(core.definition.footprint, core.rotation_steps) if core.definition != null else Vector2i(4, 4)
			return (Vector2(core.origin_tile) + Vector2(fp.x * 0.5, 0.0)) * float(TILE_SIZE) + Vector2(0.0, -8.0)
	return Vector2(0.0, -36.0)


func _on_nerdy_mode_changed(_enabled: bool) -> void:
	if building_system != null:
		for b in building_system.buildings_by_id.values():
			if is_instance_valid(b):
				b.queue_redraw()


func _toggle_tech_modal() -> void:
	if field_guide_modal != null and field_guide_modal.visible:
		field_guide_modal.close_modal()
	if blueprint_modal != null and blueprint_modal.visible:
		blueprint_modal.close_modal()
	if tech_modal != null:
		tech_modal.toggle_modal()


func _toggle_field_guide_modal() -> void:
	if tech_modal != null and tech_modal.visible:
		tech_modal.close_modal()
	if blueprint_modal != null and blueprint_modal.visible:
		blueprint_modal.close_modal()
	if field_guide_modal != null:
		field_guide_modal.toggle_modal()


func _toggle_blueprint_modal(focus_save: bool = false) -> void:
	if tech_modal != null and tech_modal.visible:
		tech_modal.close_modal()
	if field_guide_modal != null and field_guide_modal.visible:
		field_guide_modal.close_modal()
	if blueprint_modal == null:
		return
	_sync_blueprint_modal_selection()
	if focus_save:
		blueprint_modal.open_modal(true)
	else:
		blueprint_modal.toggle_modal()


func _open_save_blueprint_modal() -> void:
	_toggle_blueprint_modal(_can_save_blueprint_selection())


func _is_any_modal_open() -> bool:
	return (
		(tech_modal != null and tech_modal.visible)
		or (field_guide_modal != null and field_guide_modal.visible)
		or (blueprint_modal != null and blueprint_modal.visible)
	)


func _is_nerdy_mode() -> bool:
	var sm := _get_save_manager()
	if sm != null and sm.get("nerdy_mode") != null:
		return bool(sm.get("nerdy_mode"))
	return false


func _on_number_delivered_popup(value) -> void:
	if field_guide != null and value != null:
		field_guide.on_number_delivered(value)
	if _floating_popups == null or value == null or not (value is MathValue):
		return
	var mv: MathValue = value as MathValue
	var anchor := _get_nexus_popup_anchor()
	var nerdy := _is_nerdy_mode()
	if mv.is_error():
		if _popup_cooldown <= 0.0:
			_popup_cooldown = 0.4
			var err_txt := "Err +1" if nerdy else "Scrap Bin +1"
			_floating_popups.spawn(anchor, err_txt, Color(0.984, 0.749, 0.141), 1.35, 11)
		return
	if mv.is_int() and mv.is_prime():
		if _popup_cooldown <= 0.15:
			_popup_cooldown = 0.28
			var prime_txt := ("Prime %s" % mv.canonical_key()) if nerdy else ("Unbreakable! %s" % mv.canonical_key())
			_floating_popups.spawn(anchor, prime_txt, Color(0.957, 0.725, 0.259), 1.5, 12)
		return
	if mv.is_rational():
		if _popup_cooldown <= 0.0:
			_popup_cooldown = 0.35
			var rat_txt := ("Q %s" % mv.canonical_key()) if nerdy else ("+%s" % mv.canonical_key())
			_floating_popups.spawn(anchor, rat_txt, Color(0.180, 0.769, 0.714), 1.4, 11)
		return
	if (mv.complexity >= 2 or absf(mv.to_float()) >= 10.0) and _popup_cooldown <= 0.0:
		_popup_cooldown = 0.45
		_floating_popups.spawn(anchor, "+%s" % mv.canonical_key(), Color(0.298, 0.788, 0.941), 1.35, 11)


func _on_contract_completed_popup(_contract_id: String, reward: float) -> void:
	if _floating_popups == null:
		return
	var nerdy := _is_nerdy_mode()
	var txt := ("Commission +%.0f" % reward) if nerdy else ("Order +%.0f" % reward)
	_floating_popups.spawn(_get_nexus_popup_anchor() + Vector2(0.0, -14.0), txt, Color(0.957, 0.725, 0.259), 2.0, 13)


func _on_aha_sticker_popup(_id: StringName, title: String, _math_name: String, _blurb: String) -> void:
	if _floating_popups == null:
		return
	_floating_popups.spawn(_get_nexus_popup_anchor() + Vector2(0.0, -28.0), "New Sticker: %s" % title, Color(0.957, 0.725, 0.259), 2.4, 13)


func _on_world_tech_unlocked(tech_id: StringName) -> void:
	_sync_compute_budget()
	if research_manager != null:
		var unlocked_tn := research_manager.get_tech(tech_id)
		if unlocked_tn != null and (unlocked_tn.unlocks_buildings.has(&"wire_mk2") or unlocked_tn.unlocks_buildings.has(&"wire_mk3")):
			_preferred_wire_tier = 0
	if _floating_popups == null:
		return
	var title := String(tech_id)
	if research_manager != null:
		var tn := research_manager.get_tech(tech_id)
		if tn != null:
			title = tn.title
	var verb := "Proved" if _is_nerdy_mode() else "Unlocked"
	_floating_popups.spawn(_get_nexus_popup_anchor() + Vector2(0.0, -24.0), "%s: %s" % [verb, title], Color(0.702, 0.533, 1.0), 2.3, 13)


func _get_camera_view_rect(margin: float = 64.0) -> Rect2:
	var vp_size := get_viewport_rect().size
	var cam_pos := camera.position if camera != null else Vector2.ZERO
	var zoom_x := maxf(0.1, camera.zoom.x) if camera != null else 1.0
	var zoom_y := maxf(0.1, camera.zoom.y) if camera != null else 1.0
	var half_view := Vector2((vp_size.x / zoom_x) * 0.5 + margin, (vp_size.y / zoom_y) * 0.5 + margin)
	return Rect2(cam_pos - half_view, half_view * 2.0)


func _process(delta: float) -> void:
	_update_camera(delta)
	if _drafting_floor != null:
		_drafting_floor.sync_camera(camera)
	if _popup_cooldown > 0.0:
		_popup_cooldown = maxf(0.0, _popup_cooldown - delta)
	if _floating_popups != null:
		_floating_popups.step(delta)
	_step_simulation(delta)
	_update_autosave(delta)
	_update_hover_and_ghost(delta)
	if building_system != null and building_system.has_method("update_visuals"):
		building_system.update_visuals(delta, _get_camera_view_rect(64.0))


func _update_camera(delta: float) -> void:
	if camera == null:
		return

	var modal_open := _is_any_modal_open()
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
	if camera.zoom.distance_squared_to(target_zoom) < 0.00000025:
		camera.zoom = target_zoom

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


func _update_hover_and_ghost(delta: float = 0.0) -> void:
	var modal_open := _is_any_modal_open()
	if modal_open:
		_ghost_overlay.visible = false
		_ghost_last_mode = 0
		wire_tooltip.hide_tooltip()
		_last_wire_inspect_tile = INVALID_TILE
		_wire_inspect_timer = 0.0
		_set_hovered_building(null)
		return

	var world_pos := get_global_mouse_position()
	var tile := grid_system.pos_to_tile(world_pos)
	var mouse_over_ui := _is_mouse_over_ui()

	if current_state == ToolState.PLACING_BUILDING and placing_def != null and not mouse_over_ui:
		var eff_fp := BuildingBase.get_rotated_footprint(placing_def.footprint, placing_rot)
		var origin := grid_system.world_to_origin_tile(world_pos, eff_fp)
		var valid := grid_system.can_place(origin, eff_fp) and economy_manager.can_afford(placing_def.build_cost_credits)
		if _ghost_last_mode != 1 or _ghost_last_def != placing_def or _ghost_last_tile != origin or _ghost_last_rot != placing_rot or _ghost_last_valid != valid:
			_ghost_last_mode = 1
			_ghost_last_def = placing_def
			_ghost_last_tile = origin
			_ghost_last_rot = placing_rot
			_ghost_last_valid = valid
			_ghost_overlay.def = placing_def
			_ghost_overlay.origin_tile = origin
			_ghost_overlay.rot_steps = placing_rot
			_ghost_overlay.is_valid = valid
			_ghost_overlay.show_delete_cursor = false
			_ghost_overlay.show_blueprint = false
			_ghost_overlay.visible = true
			_ghost_overlay.queue_redraw()
		wire_tooltip.hide_tooltip()
		_last_wire_inspect_tile = INVALID_TILE
		_wire_inspect_timer = 0.0
		_set_hovered_building(null)
		_clear_wire_hover()
		return

	if current_state == ToolState.PASTING_BLUEPRINT and not _clipboard_blueprint.is_empty() and not mouse_over_ui:
		var bp_size := _get_blueprint_size(_clipboard_blueprint)
		var anchor := grid_system.world_to_origin_tile(world_pos, bp_size)
		var check := _validate_blueprint_placement(_clipboard_blueprint, anchor)
		var valid := bool(check["valid"])
		var reason := str(check["reason"])
		if _ghost_last_mode != 3 or _ghost_last_tile != anchor or _ghost_last_valid != valid or _ghost_last_bp_rev != _clipboard_bp_rev or _ghost_last_bp_reason != reason:
			_ghost_last_mode = 3
			_ghost_last_tile = anchor
			_ghost_last_valid = valid
			_ghost_last_bp_rev = _clipboard_bp_rev
			_ghost_last_bp_reason = reason
			_sync_ghost_blueprint_data(anchor, bp_size, valid, float(check["total_cost"]), reason)
			_ghost_overlay.def = null
			_ghost_overlay.show_delete_cursor = false
			_ghost_overlay.show_blueprint = true
			_ghost_overlay.visible = true
			_ghost_overlay.queue_redraw()
		wire_tooltip.hide_tooltip()
		_last_wire_inspect_tile = INVALID_TILE
		_wire_inspect_timer = 0.0
		_set_hovered_building(null)
		_clear_wire_hover()
		return

	if current_state == ToolState.DELETING and not mouse_over_ui:
		if _ghost_last_mode != 2 or _ghost_last_tile != tile:
			_ghost_last_mode = 2
			_ghost_last_tile = tile
			_ghost_overlay.def = null
			_ghost_overlay.delete_tile = tile
			_ghost_overlay.show_delete_cursor = true
			_ghost_overlay.show_blueprint = false
			_ghost_overlay.visible = true
			_ghost_overlay.queue_redraw()
		var b := building_system.get_building_at_tile(tile)
		_set_hovered_building(b)
		wire_tooltip.hide_tooltip()
		_last_wire_inspect_tile = INVALID_TILE
		_wire_inspect_timer = 0.0
		_clear_wire_hover()
		return

	if _ghost_last_mode != 0:
		_ghost_overlay.visible = false
		_ghost_overlay.show_blueprint = false
		_ghost_last_mode = 0

	var quick_wire_hover := (
		current_state == ToolState.IDLE
		and not _is_dragging_select
		and not _m1_drag_pending
		and not _quick_delete_active
		and not _is_text_input_focused()
		and Input.is_key_pressed(KEY_SHIFT)
	)
	if (current_state == ToolState.DRAWING_WIRE or _quick_wire_active or quick_wire_hover) and not mouse_over_ui:
		_set_hovered_building(null)
		wire_tooltip.hide_tooltip()
		_last_wire_inspect_tile = INVALID_TILE
		_wire_inspect_timer = 0.0
		if wire_system != null and wire_system.has_method("set_hover_tile"):
			var use_quick := _quick_wire_active or quick_wire_hover
			wire_system.set_hover_tile(tile)
			wire_system.set("preview_tier", _get_quick_wire_tier() if use_quick else active_wire_tier)
			wire_system.set("preview_wire_type", _wire_kind_to_enum("wire" if use_quick else active_wire_kind))
			wire_system.set("current_wire_dir_index", wire_dir_index)
		return

	if current_state == ToolState.SELECTING or _is_dragging_select:
		_set_hovered_building(null)
		wire_tooltip.hide_tooltip()
		_last_wire_inspect_tile = INVALID_TILE
		_wire_inspect_timer = 0.0
		_clear_wire_hover()
		return

	_clear_wire_hover()
	if mouse_over_ui:
		_set_hovered_building(null)
		wire_tooltip.hide_tooltip()
		_last_wire_inspect_tile = INVALID_TILE
		_wire_inspect_timer = 0.0
		return

	var hov_b := building_system.get_building_at_tile(tile)
	_set_hovered_building(hov_b)
	if hov_b != null:
		wire_tooltip.hide_tooltip()
		_last_wire_inspect_tile = INVALID_TILE
		_wire_inspect_timer = 0.0
	elif wire_system != null and wire_system.has_method("inspect_wire") and wire_system.has_wire(tile):
		_wire_inspect_timer += delta
		var tile_changed := (tile != _last_wire_inspect_tile)
		if tile_changed or _wire_inspect_timer >= WIRE_INSPECT_INTERVAL_SEC:
			_last_wire_inspect_tile = tile
			_wire_inspect_timer = 0.0
			var info: Dictionary = wire_system.inspect_wire(tile)
			wire_tooltip.update_inspection(info, get_viewport().get_mouse_position())
		elif wire_tooltip.visible:
			wire_tooltip.reposition(get_viewport().get_mouse_position())
	else:
		wire_tooltip.hide_tooltip()
		_last_wire_inspect_tile = INVALID_TILE
		_wire_inspect_timer = 0.0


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
	# Always capture LMB / RMB release globally so dragging over UI never sticks!
	if event is InputEventMouseButton and not event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if _m1_drag_pending:
				var clicked_b := _m1_pressed_building
				_m1_drag_pending = false
				_m1_pressed_building = null
				_m1_drag_exceeded_threshold = false
				if clicked_b != null and is_instance_valid(clicked_b):
					_clear_multi_selection()
					_select_building(clicked_b)
			elif _is_dragging_select:
				var drag_dist := get_viewport().get_mouse_position().distance_to(_m1_press_screen_pos)
				if current_state == ToolState.IDLE and not _m1_drag_exceeded_threshold and drag_dist < CLICK_DRAG_THRESHOLD_PX:
					_cancel_select_drag()
					var click_tile := grid_system.pos_to_tile(_m1_press_world_pos)
					var b_click := building_system.get_building_at_tile(click_tile)
					if b_click != null and is_instance_valid(b_click):
						_clear_multi_selection()
						_select_building(b_click)
					else:
						_clear_multi_selection()
						if selected_building != null:
							_select_building(null)
				else:
					_finish_select_drag()
			if _is_dragging_wire:
				_commit_wire_drag()
			_is_dragging_delete = false
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_quick_delete_active = false
			_quick_delete_warned_core = false
			_last_quick_delete_tile = INVALID_TILE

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
			elif event.keycode == KEY_X and not _is_text_input_focused():
				_cut_selection()
				get_viewport().set_input_as_handled()
				return
			elif event.keycode == KEY_V and not _is_text_input_focused():
				paste_blueprint()
				get_viewport().set_input_as_handled()
				return
			elif event.keycode == KEY_B and not _is_text_input_focused():
				_open_save_blueprint_modal()
				get_viewport().set_input_as_handled()
				return
			elif event.keycode == KEY_P and not _is_text_input_focused():
				pack_selected_chain_into_recipe_box()
				get_viewport().set_input_as_handled()
				return

		if event.keycode == KEY_ESCAPE:
			if _is_text_input_focused():
				var fo := get_viewport().gui_get_focus_owner()
				if fo != null:
					fo.release_focus()
				get_viewport().set_input_as_handled()
				return
			if blueprint_modal != null and blueprint_modal.visible:
				blueprint_modal.close_modal()
				get_viewport().set_input_as_handled()
				return
			if field_guide_modal != null and field_guide_modal.visible:
				field_guide_modal.close_modal()
				get_viewport().set_input_as_handled()
				return
			if tech_modal != null and tech_modal.visible:
				tech_modal.close_modal()
				get_viewport().set_input_as_handled()
				return
			if _is_dragging_wire:
				_cancel_wire_drag()
				get_viewport().set_input_as_handled()
				return
			if _is_dragging_select or _m1_drag_pending:
				_cancel_select_drag()
				get_viewport().set_input_as_handled()
				return
			if current_state != ToolState.IDLE:
				_set_idle_tool(true)
				get_viewport().set_input_as_handled()
				return
			if _has_multi_selection():
				_clear_multi_selection()
				get_viewport().set_input_as_handled()
				return
			if selected_building != null:
				_select_building(null)
				get_viewport().set_input_as_handled()
				return


func _unhandled_input(event: InputEvent) -> void:
	if blueprint_modal != null and blueprint_modal.visible:
		if event is InputEventKey and event.pressed and not event.echo and not _is_text_input_focused() and event.keycode == KEY_B and not event.ctrl_pressed:
			blueprint_modal.close_modal()
			get_viewport().set_input_as_handled()
		return
	if field_guide_modal != null and field_guide_modal.visible:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_G:
			field_guide_modal.close_modal()
			get_viewport().set_input_as_handled()
		return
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
				_toggle_tech_modal()
				return
			KEY_G:
				_toggle_field_guide_modal()
				return
			KEY_B:
				if not event.ctrl_pressed and not event.alt_pressed:
					_toggle_blueprint_modal(false)
					return
			KEY_F:
				if not event.ctrl_pressed and not event.alt_pressed:
					_on_select_wire_tool("wire", active_wire_tier if active_wire_kind == "wire" else _get_quick_wire_tier())
					return
			KEY_X:
				if not event.ctrl_pressed:
					if research_manager.is_building_unlocked(&"crossing") or research_manager.sandbox_unlocked:
						_on_select_wire_tool("crossing", 1)
					else:
						_post_toast("Unlock Belt Overpasses in Upgrades", "warning")
					return
			KEY_DELETE, KEY_BACKSPACE:
				if _has_multi_selection():
					_delete_multi_selection()
				elif selected_building != null and is_instance_valid(selected_building):
					_demolish_building(selected_building, true)
				return
			KEY_R:
				if current_state == ToolState.PLACING_BUILDING:
					if placing_def != null and placing_def.rotatable:
						placing_rot = (placing_rot + 1) % 4
				elif current_state == ToolState.PASTING_BLUEPRINT and not _clipboard_blueprint.is_empty():
					_clipboard_blueprint = _rotate_blueprint_cw(_clipboard_blueprint)
					_clipboard_bp_rev += 1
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

	# Mouse motion (MMB pan, select marquee, wire drag, delete drag, quick delete)
	if event is InputEventMouseMotion:
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE) and camera != null:
			camera.position -= event.relative / maxf(0.05, camera.zoom.x)
		if _m1_drag_pending:
			if get_viewport().get_mouse_position().distance_to(_m1_press_screen_pos) >= CLICK_DRAG_THRESHOLD_PX:
				_m1_drag_pending = false
				_m1_pressed_building = null
				_m1_drag_exceeded_threshold = true
				_start_marquee_selection(_m1_press_world_pos)
				_update_select_drag(get_global_mouse_position())
		elif _is_dragging_select:
			if not _m1_drag_exceeded_threshold and get_viewport().get_mouse_position().distance_to(_m1_press_screen_pos) >= CLICK_DRAG_THRESHOLD_PX:
				_m1_drag_exceeded_threshold = true
			_update_select_drag(get_global_mouse_position())
		elif _is_dragging_wire and (current_state == ToolState.DRAWING_WIRE or _quick_wire_active):
			_extend_wire_drag(grid_system.pos_to_tile(get_global_mouse_position()))
		elif _is_dragging_delete and current_state == ToolState.DELETING:
			_delete_at_tile(grid_system.pos_to_tile(get_global_mouse_position()))
		elif _quick_delete_active and current_state == ToolState.IDLE:
			var qtile := grid_system.pos_to_tile(get_global_mouse_position())
			if qtile != _last_quick_delete_tile:
				_last_quick_delete_tile = qtile
				_quick_delete_at_tile(qtile)

	# Mouse buttons
	if event is InputEventMouseButton:
		var world_pos := get_global_mouse_position()
		var tile := grid_system.pos_to_tile(world_pos)

		if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			if _is_dragging_wire:
				_cancel_wire_drag()
			elif _is_dragging_select or _m1_drag_pending:
				_cancel_select_drag()
			elif current_state != ToolState.IDLE:
				_set_idle_tool(true)
			else:
				# Default M2 in IDLE: instant delete on wire or building (and drag-delete while held)
				var b_rmb := building_system.get_building_at_tile(tile)
				var has_w_rmb: bool = wire_system != null and wire_system.has_method("has_wire") and bool(wire_system.has_wire(tile))
				_quick_delete_active = true
				_quick_delete_warned_core = false
				_last_quick_delete_tile = tile
				if b_rmb != null or has_w_rmb:
					_quick_delete_at_tile(tile)
				else:
					if _has_multi_selection():
						_clear_multi_selection()
					if selected_building != null:
						_select_building(null)
			return

		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			match current_state:
				ToolState.IDLE:
					if event.shift_pressed:
						if grid_system.is_tile_in_bounds(tile):
							_begin_wire_drag(tile)
					else:
						_m1_press_screen_pos = get_viewport().get_mouse_position()
						_m1_press_world_pos = world_pos
						_m1_drag_exceeded_threshold = false
						var b := building_system.get_building_at_tile(tile)
						if b != null:
							_m1_pressed_building = b
							_m1_drag_pending = true
						else:
							_m1_pressed_building = null
							_m1_drag_pending = false
							_start_marquee_selection(world_pos)
				ToolState.PLACING_BUILDING:
					_try_place_active_building(world_pos)
				ToolState.DRAWING_WIRE:
					_begin_wire_action(tile)
				ToolState.DELETING:
					_is_dragging_delete = true
					_delete_at_tile(tile)
				ToolState.SELECTING:
					_m1_press_screen_pos = get_viewport().get_mouse_position()
					_m1_press_world_pos = world_pos
					_m1_drag_exceeded_threshold = false
					_start_marquee_selection(world_pos)
				ToolState.PASTING_BLUEPRINT:
					_try_stamp_blueprint(world_pos)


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
		_set_idle_tool(false)
		return
	_cancel_wire_drag()
	_cancel_select_drag()
	_clear_multi_selection()
	_quick_delete_active = false
	current_state = ToolState.PLACING_BUILDING
	placing_def = def
	placing_rot = 0
	placing_blueprint_config = {}
	hud.set_active_tool(tool_key)


func _on_select_wire_tool(kind: String, tier: int) -> void:
	var tool_key := "w:%s:%d" % [kind, tier]
	if current_state == ToolState.DRAWING_WIRE and active_wire_kind == kind and active_wire_tier == tier:
		_set_idle_tool(false)
		return
	_cancel_wire_drag()
	_cancel_select_drag()
	_clear_multi_selection()
	_quick_delete_active = false
	current_state = ToolState.DRAWING_WIRE
	active_wire_kind = kind
	active_wire_tier = clampi(tier, 1, 3)
	if kind == "wire":
		_preferred_wire_tier = active_wire_tier
	placing_def = null
	placing_blueprint_config = {}
	hud.set_active_tool(tool_key)


func _on_select_delete_tool() -> void:
	if current_state == ToolState.DELETING:
		_set_idle_tool(false)
		return
	_cancel_wire_drag()
	_cancel_select_drag()
	_clear_multi_selection()
	_quick_delete_active = false
	current_state = ToolState.DELETING
	placing_def = null
	placing_blueprint_config = {}
	hud.set_active_tool("delete")


func _on_select_select_tool() -> void:
	if current_state == ToolState.SELECTING:
		_set_idle_tool(true)
		return
	_cancel_wire_drag()
	_cancel_select_drag()
	_quick_delete_active = false
	current_state = ToolState.SELECTING
	placing_def = null
	placing_blueprint_config = {}
	hud.set_active_tool("select")


func _set_idle_tool(clear_selection: bool = true) -> void:
	_cancel_wire_drag()
	_cancel_select_drag()
	_is_dragging_delete = false
	_quick_delete_active = false
	_quick_delete_warned_core = false
	_last_quick_delete_tile = INVALID_TILE
	current_state = ToolState.IDLE
	placing_def = null
	placing_blueprint_config = {}
	if clear_selection:
		_clear_multi_selection()
	hud.set_active_tool("")


func _select_building(b: BuildingBase) -> void:
	selected_building = b
	var events := _get_events()
	if events != null:
		events.building_selected.emit(b)
	else:
		inspector.inspect_building(b)
	_sync_blueprint_modal_selection()


func _try_place_active_building(world_pos: Vector2) -> void:
	if placing_def == null:
		return
	var eff_fp := BuildingBase.get_rotated_footprint(placing_def.footprint, placing_rot)
	var origin := grid_system.world_to_origin_tile(world_pos, eff_fp)
	if not grid_system.can_place(origin, eff_fp):
		_post_toast("Cannot place here: blocked or out of bounds", "warning")
		return
	if not economy_manager.can_afford(placing_def.build_cost_credits):
		var unit := "Proofs" if _is_nerdy_mode() else "Coins"
		_post_toast("Need %.0f %s to build %s" % [placing_def.build_cost_credits, unit, placing_def.display_name], "warning")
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


func _demolish_building(b: BuildingBase, show_toast: bool = false) -> void:
	if b == null or not is_instance_valid(b) or b.definition == null:
		return
	if b.definition.id == &"core":
		_post_toast("Delivery Hub cannot be removed", "warning")
		return
	var b_name := b.definition.display_name
	var bid := b.building_id
	var refund := b.definition.build_cost_credits * b.definition.refund_ratio
	var was_selected := (selected_building == b)
	if hovered_building == b:
		_set_hovered_building(null)
	if building_system.remove_building(bid):
		if not economy_manager.sandbox_free_mode and refund > 0.0:
			economy_manager.add_credits(refund)
		if was_selected:
			_select_building(null)
		var sel_idx := _selected_building_ids.find(bid)
		if sel_idx != -1:
			_selected_building_ids.remove_at(sel_idx)
			_sync_selection_ui()
		_sync_compute_budget()
		if show_toast:
			if not economy_manager.sandbox_free_mode and refund > 0.0:
				_post_toast("Removed %s (+%.0f)" % [b_name, refund], "info")
			else:
				_post_toast("Removed %s" % b_name, "info")


func _delete_at_tile(tile: Vector2i) -> void:
	if not grid_system.is_tile_in_bounds(tile):
		return
	var b := building_system.get_building_at_tile(tile)
	if b != null:
		if b.definition != null and b.definition.id != &"core":
			_demolish_building(b, false)
		return
	if wire_system != null and wire_system.has_method("has_wire") and wire_system.has_wire(tile):
		wire_system.remove_wire(tile)
		var w_idx := _selected_wire_tiles.find(tile)
		if w_idx != -1:
			_selected_wire_tiles.remove_at(w_idx)
			_sync_selection_ui()


func _quick_delete_at_tile(tile: Vector2i) -> void:
	if not grid_system.is_tile_in_bounds(tile):
		return
	var b := building_system.get_building_at_tile(tile)
	if b != null:
		if b.definition != null and b.definition.id == &"core":
			if not _quick_delete_warned_core:
				_quick_delete_warned_core = true
				_post_toast("Delivery Hub cannot be removed", "warning")
			return
		_demolish_building(b, true)
		return
	if wire_system != null and wire_system.has_method("has_wire") and wire_system.has_wire(tile):
		wire_system.remove_wire(tile)
		var w_idx := _selected_wire_tiles.find(tile)
		if w_idx != -1:
			_selected_wire_tiles.remove_at(w_idx)
			_sync_selection_ui()


func _is_wire_tier_unlocked(tier: int) -> bool:
	if tier <= 1:
		return true
	if research_manager == null or research_manager.sandbox_unlocked:
		return true
	if tier == 2:
		return research_manager.is_building_unlocked(&"wire_mk2")
	if tier == 3:
		return research_manager.is_building_unlocked(&"wire_mk3")
	return false


func _get_highest_unlocked_wire_tier() -> int:
	if _is_wire_tier_unlocked(3):
		return 3
	if _is_wire_tier_unlocked(2):
		return 2
	return 1


func _get_quick_wire_tier() -> int:
	if _preferred_wire_tier > 0 and _is_wire_tier_unlocked(_preferred_wire_tier):
		return _preferred_wire_tier
	return _get_highest_unlocked_wire_tier()


func _begin_wire_drag(tile: Vector2i) -> void:
	if wire_system == null or not grid_system.is_tile_in_bounds(tile):
		return
	_cancel_select_drag()
	_clear_multi_selection()
	_quick_wire_prev_kind = active_wire_kind
	active_wire_kind = "wire"
	active_wire_tier = _get_quick_wire_tier()
	_quick_wire_active = true
	_is_dragging_wire = true
	wire_system.set("is_previewing", true)
	wire_system.set("preview_tier", active_wire_tier)
	wire_system.set("preview_wire_type", 0)
	wire_system.set("preview_points", [tile])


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
	if _quick_wire_active:
		_quick_wire_active = false
		active_wire_kind = _quick_wire_prev_kind
	if wire_system != null and wire_system.has_method("set_preview_points"):
		wire_system.set("is_previewing", false)
		wire_system.set("preview_points", [])


func _has_multi_selection() -> bool:
	return not _selected_building_ids.is_empty() or not _selected_wire_tiles.is_empty()


func _can_save_blueprint_selection() -> bool:
	if _has_multi_selection():
		return true
	return (
		selected_building != null
		and is_instance_valid(selected_building)
		and selected_building.definition != null
		and selected_building.definition.id != &"core"
	)


func _start_marquee_selection(world_pos: Vector2) -> void:
	_cancel_wire_drag()
	_quick_delete_active = false
	if selected_building != null:
		_select_building(null)
	_is_dragging_select = true
	_select_drag_start_tile = grid_system.pos_to_tile(world_pos)
	_select_drag_current_tile = _select_drag_start_tile
	if _selection_overlay != null:
		_selection_overlay.set_drag_tiles(_select_drag_start_tile, _select_drag_current_tile, true)


func _update_select_drag(world_pos: Vector2) -> void:
	if not _is_dragging_select:
		return
	var tile := grid_system.pos_to_tile(world_pos)
	if tile == _select_drag_current_tile:
		return
	_select_drag_current_tile = tile
	if _selection_overlay != null:
		_selection_overlay.set_drag_tiles(_select_drag_start_tile, _select_drag_current_tile, true)


func _cancel_select_drag() -> void:
	_m1_drag_pending = false
	_m1_pressed_building = null
	_m1_drag_exceeded_threshold = false
	if not _is_dragging_select:
		return
	_is_dragging_select = false
	if _selection_overlay != null:
		_selection_overlay.is_dragging = false
		_selection_overlay.queue_redraw()


func _finish_select_drag() -> void:
	_m1_drag_pending = false
	_m1_pressed_building = null
	_m1_drag_exceeded_threshold = false
	if not _is_dragging_select:
		return
	_is_dragging_select = false
	if _selection_overlay != null:
		_selection_overlay.is_dragging = false

	var min_x := maxi(grid_system.tile_min.x, mini(_select_drag_start_tile.x, _select_drag_current_tile.x))
	var max_x := mini(grid_system.tile_max.x - 1, maxi(_select_drag_start_tile.x, _select_drag_current_tile.x))
	var min_y := maxi(grid_system.tile_min.y, mini(_select_drag_start_tile.y, _select_drag_current_tile.y))
	var max_y := mini(grid_system.tile_max.y - 1, maxi(_select_drag_start_tile.y, _select_drag_current_tile.y))

	_selected_building_ids.clear()
	_selected_wire_tiles.clear()

	if min_x <= max_x and min_y <= max_y:
		for b_val in building_system.buildings_by_id.values():
			var b := b_val as BuildingBase
			if b == null or not is_instance_valid(b) or b.definition == null:
				continue
			if b.definition.id == &"core":
				continue
			var fp := BuildingBase.get_rotated_footprint(b.definition.footprint, b.rotation_steps)
			var b_min := b.origin_tile
			var b_max := b.origin_tile + fp - Vector2i.ONE
			if b_min.x <= max_x and b_max.x >= min_x and b_min.y <= max_y and b_max.y >= min_y:
				_selected_building_ids.append(b.building_id)

		if wire_system != null and wire_system.has_method("has_wire"):
			for x in range(min_x, max_x + 1):
				for y in range(min_y, max_y + 1):
					var t := Vector2i(x, y)
					if wire_system.has_wire(t):
						_selected_wire_tiles.append(t)

	_sync_selection_ui()


func _clear_multi_selection() -> void:
	var had_any := _has_multi_selection()
	_selected_building_ids.clear()
	_selected_wire_tiles.clear()
	if _selection_overlay != null:
		_selection_overlay.set_selection([], [])
	if hud != null and hud.has_method("set_selection_bar"):
		hud.call("set_selection_bar", false, 0, 0)
	if had_any or blueprint_modal != null:
		_sync_blueprint_modal_selection()


func _sync_selection_ui() -> void:
	var valid_ids: Array[int] = []
	var b_rects: Array[Rect2] = []
	var ts := float(TILE_SIZE)
	for bid in _selected_building_ids:
		var b := building_system.buildings_by_id.get(bid, null) as BuildingBase
		if b == null or not is_instance_valid(b) or b.definition == null or b.definition.id == &"core":
			continue
		valid_ids.append(bid)
		var fp := BuildingBase.get_rotated_footprint(b.definition.footprint, b.rotation_steps)
		b_rects.append(Rect2(Vector2(b.origin_tile) * ts, Vector2(fp) * ts))
	_selected_building_ids = valid_ids

	var valid_wires: Array[Vector2i] = []
	if wire_system != null and wire_system.has_method("has_wire"):
		for t in _selected_wire_tiles:
			if wire_system.has_wire(t):
				valid_wires.append(t)
	_selected_wire_tiles = valid_wires

	if _selection_overlay != null:
		_selection_overlay.set_selection(b_rects, _selected_wire_tiles)

	var b_count := _selected_building_ids.size()
	var w_count := _selected_wire_tiles.size()
	var has_sel := (b_count > 0 or w_count > 0)
	if hud != null and hud.has_method("set_selection_bar"):
		hud.call("set_selection_bar", has_sel, b_count, w_count)
	_sync_blueprint_modal_selection()


func _format_selection_summary(b_count: int, w_count: int) -> String:
	var parts: Array[String] = []
	if b_count > 0:
		parts.append("%d %s" % [b_count, "building" if b_count == 1 else "buildings"])
	if w_count > 0:
		parts.append("%d %s" % [w_count, "belt" if w_count == 1 else "belts"])
	return " & ".join(parts)


func _sync_blueprint_modal_selection() -> void:
	if blueprint_modal == null or not blueprint_modal.has_method("set_has_selection"):
		return
	if _has_multi_selection():
		blueprint_modal.set_has_selection(true, _format_selection_summary(_selected_building_ids.size(), _selected_wire_tiles.size()))
	elif selected_building != null and is_instance_valid(selected_building) and selected_building.definition != null and selected_building.definition.id != &"core":
		blueprint_modal.set_has_selection(true, selected_building.definition.display_name)
	else:
		blueprint_modal.set_has_selection(false, "")


func _delete_multi_selection() -> void:
	if not _has_multi_selection():
		return
	var w_removed := 0
	if wire_system != null and wire_system.has_method("has_wire"):
		for t in _selected_wire_tiles:
			if wire_system.has_wire(t):
				wire_system.remove_wire(t)
				w_removed += 1

	var b_removed := 0
	var total_refund := 0.0
	for bid in _selected_building_ids:
		var b := building_system.buildings_by_id.get(bid, null) as BuildingBase
		if b == null or not is_instance_valid(b) or b.definition == null or b.definition.id == &"core":
			continue
		var refund := b.definition.build_cost_credits * b.definition.refund_ratio
		if selected_building == b:
			_select_building(null)
		if hovered_building == b:
			_set_hovered_building(null)
		if building_system.remove_building(bid):
			b_removed += 1
			total_refund += refund

	if not economy_manager.sandbox_free_mode and total_refund > 0.0:
		economy_manager.add_credits(total_refund)
	_sync_compute_budget()
	_clear_multi_selection()

	if b_removed > 0 or w_removed > 0:
		if not economy_manager.sandbox_free_mode and total_refund > 0.0:
			_post_toast("Removed %d buildings & %d belts (+%.0f)" % [b_removed, w_removed, total_refund], "info")
		else:
			_post_toast("Removed %d buildings & %d belts" % [b_removed, w_removed], "info")


func _extract_building_blueprint_config(b: BuildingBase) -> Dictionary:
	if b == null or not is_instance_valid(b):
		return {}
	var cfg: Dictionary = b.serialize_state()
	# Strip transient runtime buffers & counters so stamped machines start clean
	var transient_keys := [
		"input_buffers",
		"output_buffers",
		"cycle_progress",
		"seq_index",
		"fib_a",
		"fib_b",
		"last_prime",
		"rr_counter",
		"halted_on_error",
		"memory_emitted_seed",
		"running_total",
		"last_input",
		"window_values",
		"history",
		"last_u_str",
		"last_v_str",
		"last_result_str",
	]
	for k in transient_keys:
		cfg.erase(k)
	return cfg


func _build_blueprint_from_current_selection() -> Dictionary:
	var buildings_src: Array[BuildingBase] = []
	var wire_tiles_src: Array[Vector2i] = []

	if _has_multi_selection():
		for bid in _selected_building_ids:
			var b := building_system.buildings_by_id.get(bid, null) as BuildingBase
			if b != null and is_instance_valid(b) and b.definition != null and b.definition.id != &"core":
				buildings_src.append(b)
		if wire_system != null and wire_system.has_method("has_wire"):
			for t in _selected_wire_tiles:
				if wire_system.has_wire(t):
					wire_tiles_src.append(t)
	elif selected_building != null and is_instance_valid(selected_building) and selected_building.definition != null and selected_building.definition.id != &"core":
		buildings_src.append(selected_building)

	if buildings_src.is_empty() and wire_tiles_src.is_empty():
		return {}

	var min_x := 2147483647
	var min_y := 2147483647
	var max_x := -2147483648
	var max_y := -2147483648

	for b in buildings_src:
		var fp := BuildingBase.get_rotated_footprint(b.definition.footprint, b.rotation_steps)
		min_x = mini(min_x, b.origin_tile.x)
		min_y = mini(min_y, b.origin_tile.y)
		max_x = maxi(max_x, b.origin_tile.x + fp.x - 1)
		max_y = maxi(max_y, b.origin_tile.y + fp.y - 1)

	for t in wire_tiles_src:
		min_x = mini(min_x, t.x)
		min_y = mini(min_y, t.y)
		max_x = maxi(max_x, t.x)
		max_y = maxi(max_y, t.y)

	var bp_w := maxi(1, max_x - min_x + 1)
	var bp_h := maxi(1, max_y - min_y + 1)

	var b_list: Array = []
	for b in buildings_src:
		b_list.append({
			"def_id": String(b.definition.id),
			"rel_tile": [b.origin_tile.x - min_x, b.origin_tile.y - min_y],
			"rot": b.rotation_steps,
			"config": _extract_building_blueprint_config(b),
		})

	var w_list: Array = []
	for t in wire_tiles_src:
		var wtype := str(wire_system.get_wire_type(t))
		var tier := clampi(int(wire_system.get_wire_tier(t)), 1, 3)
		var dirs_arr: Array = []
		if wtype == "wire":
			var d: Vector2i = wire_system.get_wire_dir(t)
			dirs_arr.append([d.x, d.y])
		elif wtype == "junction":
			var raw_dirs: Array = wire_system.get_wire_dirs(t)
			for d_var in raw_dirs:
				if d_var is Vector2i:
					var dv := d_var as Vector2i
					dirs_arr.append([dv.x, dv.y])
		w_list.append({
			"rel_tile": [t.x - min_x, t.y - min_y],
			"type": wtype,
			"tier": tier,
			"dirs": dirs_arr,
		})

	return {
		"size": [bp_w, bp_h],
		"buildings": b_list,
		"wires": w_list,
	}


func _parse_vec2i(val: Variant, fallback: Vector2i = Vector2i.ZERO) -> Vector2i:
	if val is Vector2i:
		return val as Vector2i
	if val is Vector2:
		var v2 := val as Vector2
		return Vector2i(int(round(v2.x)), int(round(v2.y)))
	if val is Array and (val as Array).size() >= 2:
		var arr := val as Array
		return Vector2i(int(arr[0]), int(arr[1]))
	return fallback


func _parse_vec2i_array(val: Variant) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if val is Array:
		for item in (val as Array):
			out.append(_parse_vec2i(item, Vector2i(1, 0)))
	return out


func _get_blueprint_size(bp: Dictionary) -> Vector2i:
	var sz := _parse_vec2i(bp.get("size", [1, 1]), Vector2i(1, 1))
	return Vector2i(maxi(1, sz.x), maxi(1, sz.y))


func _rotate_blueprint_cw(bp: Dictionary) -> Dictionary:
	var sz := _get_blueprint_size(bp)
	var old_w := sz.x
	var old_h := sz.y

	var new_buildings: Array = []
	var raw_buildings: Variant = bp.get("buildings", [])
	if raw_buildings is Array:
		for b_var in (raw_buildings as Array):
			if not (b_var is Dictionary):
				continue
			var b_entry := b_var as Dictionary
			var def_id_str := str(b_entry.get("def_id", ""))
			var def := _get_building_def(StringName(def_id_str))
			var rot := posmod(int(b_entry.get("rot", 0)), 4)
			var base_fp := def.footprint if def != null else Vector2i(2, 2)
			var eff_fp := BuildingBase.get_rotated_footprint(base_fp, rot)
			var rel := _parse_vec2i(b_entry.get("rel_tile", [0, 0]))
			var new_rx := old_h - (rel.y + eff_fp.y)
			var new_ry := rel.x
			var new_rot := (rot + 1) % 4 if (def == null or def.rotatable) else rot
			var cfg_var: Variant = b_entry.get("config", {})
			var cfg_copy: Dictionary = (cfg_var as Dictionary).duplicate(true) if cfg_var is Dictionary else {}
			new_buildings.append({
				"def_id": def_id_str,
				"rel_tile": [new_rx, new_ry],
				"rot": new_rot,
				"config": cfg_copy,
			})

	var new_wires: Array = []
	var raw_wires: Variant = bp.get("wires", [])
	if raw_wires is Array:
		for w_var in (raw_wires as Array):
			if not (w_var is Dictionary):
				continue
			var w_entry := w_var as Dictionary
			var rel := _parse_vec2i(w_entry.get("rel_tile", [0, 0]))
			var new_rx := old_h - 1 - rel.y
			var new_ry := rel.x
			var dirs := _parse_vec2i_array(w_entry.get("dirs", []))
			var new_dirs: Array = []
			for d in dirs:
				new_dirs.append([-d.y, d.x])
			new_wires.append({
				"rel_tile": [new_rx, new_ry],
				"type": str(w_entry.get("type", "wire")),
				"tier": clampi(int(w_entry.get("tier", 1)), 1, 3),
				"dirs": new_dirs,
			})

	var out := {
		"size": [old_h, old_w],
		"buildings": new_buildings,
		"wires": new_wires,
	}
	if bp.has("name"):
		out["name"] = str(bp["name"])
	return out


func _validate_blueprint_placement(bp: Dictionary, anchor_origin: Vector2i) -> Dictionary:
	var total_cost := 0.0
	var reason := ""
	var valid := true
	var occupied_internal := {}

	var raw_buildings: Variant = bp.get("buildings", [])
	if raw_buildings is Array:
		for b_var in (raw_buildings as Array):
			if not (b_var is Dictionary):
				continue
			var b_entry := b_var as Dictionary
			var def_id := StringName(str(b_entry.get("def_id", "")))
			var def := _get_building_def(def_id)
			if def == null:
				valid = false
				if reason.is_empty():
					reason = "Unknown machine in blueprint"
				continue
			if not research_manager.sandbox_unlocked and def.required_tech != &"" and not research_manager.is_building_unlocked(def.id):
				valid = false
				if reason.is_empty():
					reason = "Locked: %s" % def.display_name
			var rot := posmod(int(b_entry.get("rot", 0)), 4)
			var eff_fp := BuildingBase.get_rotated_footprint(def.footprint, rot)
			var rel := _parse_vec2i(b_entry.get("rel_tile", [0, 0]))
			var b_origin := anchor_origin + rel
			total_cost += def.build_cost_credits
			if not grid_system.can_place(b_origin, eff_fp):
				valid = false
				if reason.is_empty():
					reason = "Blocked or out of bounds"
			for x in range(eff_fp.x):
				for y in range(eff_fp.y):
					var t := b_origin + Vector2i(x, y)
					if occupied_internal.has(t):
						valid = false
						if reason.is_empty():
							reason = "Overlapping blueprint tiles"
					occupied_internal[t] = true

	var raw_wires: Variant = bp.get("wires", [])
	if raw_wires is Array:
		for w_var in (raw_wires as Array):
			if not (w_var is Dictionary):
				continue
			var w_entry := w_var as Dictionary
			var rel := _parse_vec2i(w_entry.get("rel_tile", [0, 0]))
			var w_tile := anchor_origin + rel
			var wtype := str(w_entry.get("type", "wire"))
			var tier := clampi(int(w_entry.get("tier", 1)), 1, 3)
			if not grid_system.is_tile_in_bounds(w_tile) or grid_system.get_building_id_at(w_tile) != -1 or occupied_internal.has(w_tile):
				valid = false
				if reason.is_empty():
					reason = "Blocked or out of bounds"
			if wtype == "crossing" and not (research_manager.sandbox_unlocked or research_manager.is_building_unlocked(&"crossing")):
				valid = false
				if reason.is_empty():
					reason = "Locked: Belt Overpass"
			elif not _is_wire_tier_unlocked(tier):
				valid = false
				if reason.is_empty():
					reason = "Locked: Belt Mk %d" % tier

	if not economy_manager.can_afford(total_cost):
		valid = false
		if reason.is_empty():
			var unit := "Proofs" if _is_nerdy_mode() else "Coins"
			reason = "Need %.0f %s" % [total_cost, unit]

	return {
		"valid": valid,
		"total_cost": total_cost,
		"reason": reason,
	}


func _sync_ghost_blueprint_data(anchor: Vector2i, bp_size: Vector2i, valid: bool, total_cost: float, reason: String) -> void:
	var g_buildings: Array[Dictionary] = []
	var raw_buildings: Variant = _clipboard_blueprint.get("buildings", [])
	if raw_buildings is Array:
		for b_var in (raw_buildings as Array):
			if not (b_var is Dictionary):
				continue
			var b_entry := b_var as Dictionary
			var def := _get_building_def(StringName(str(b_entry.get("def_id", ""))))
			if def == null:
				continue
			var rot := posmod(int(b_entry.get("rot", 0)), 4)
			var fp := BuildingBase.get_rotated_footprint(def.footprint, rot)
			g_buildings.append({
				"def": def,
				"rel_tile": _parse_vec2i(b_entry.get("rel_tile", [0, 0])),
				"rot": rot,
				"fp": fp,
			})

	var g_wires: Array[Dictionary] = []
	var raw_wires: Variant = _clipboard_blueprint.get("wires", [])
	if raw_wires is Array:
		for w_var in (raw_wires as Array):
			if not (w_var is Dictionary):
				continue
			var w_entry := w_var as Dictionary
			g_wires.append({
				"rel_tile": _parse_vec2i(w_entry.get("rel_tile", [0, 0])),
				"type": str(w_entry.get("type", "wire")),
				"tier": clampi(int(w_entry.get("tier", 1)), 1, 3),
				"dirs": _parse_vec2i_array(w_entry.get("dirs", [])),
			})

	_ghost_overlay.bp_origin = anchor
	_ghost_overlay.bp_size = bp_size
	_ghost_overlay.bp_buildings = g_buildings
	_ghost_overlay.bp_wires = g_wires
	_ghost_overlay.bp_valid = valid
	_ghost_overlay.bp_cost = total_cost
	_ghost_overlay.bp_cost_free = economy_manager.sandbox_free_mode
	_ghost_overlay.bp_nerdy = _is_nerdy_mode()
	_ghost_overlay.bp_reason = reason


func _enter_paste_blueprint_mode(bp: Dictionary) -> void:
	if bp.is_empty():
		return
	var b_arr: Variant = bp.get("buildings", [])
	var w_arr: Variant = bp.get("wires", [])
	var b_count := (b_arr as Array).size() if b_arr is Array else 0
	var w_count := (w_arr as Array).size() if w_arr is Array else 0
	if b_count == 0 and w_count == 0:
		return
	_clipboard_blueprint = bp.duplicate(true)
	_clipboard_bp_rev += 1
	_cancel_wire_drag()
	_cancel_select_drag()
	_quick_delete_active = false
	_clear_multi_selection()
	if selected_building != null:
		_select_building(null)
	current_state = ToolState.PASTING_BLUEPRINT
	placing_def = null
	placing_blueprint_config = {}
	_ghost_last_tile = INVALID_TILE
	hud.set_active_tool("blueprint")


func _try_stamp_blueprint(world_pos: Vector2) -> void:
	if _clipboard_blueprint.is_empty():
		_set_idle_tool(true)
		return
	var bp_size := _get_blueprint_size(_clipboard_blueprint)
	var anchor := grid_system.world_to_origin_tile(world_pos, bp_size)
	var check := _validate_blueprint_placement(_clipboard_blueprint, anchor)
	if not bool(check["valid"]):
		_post_toast(str(check["reason"]) if not str(check["reason"]).is_empty() else "Cannot place blueprint here", "warning")
		return

	var total_cost: float = float(check["total_cost"])
	if not economy_manager.sandbox_free_mode and total_cost > 0.0:
		if not economy_manager.spend_credits(total_cost):
			_post_toast("Not enough Coins to place blueprint", "warning")
			return

	var raw_buildings: Variant = _clipboard_blueprint.get("buildings", [])
	if raw_buildings is Array:
		for b_var in (raw_buildings as Array):
			if not (b_var is Dictionary):
				continue
			var b_entry := b_var as Dictionary
			var def := _get_building_def(StringName(str(b_entry.get("def_id", ""))))
			if def == null:
				continue
			var rel := _parse_vec2i(b_entry.get("rel_tile", [0, 0]))
			var rot := posmod(int(b_entry.get("rot", 0)), 4)
			var placed := building_system.place_building(def, anchor + rel, rot)
			if placed != null:
				var cfg_var: Variant = b_entry.get("config", {})
				if cfg_var is Dictionary and not (cfg_var as Dictionary).is_empty():
					placed.deserialize_state(cfg_var as Dictionary)

	if wire_system != null:
		var raw_wires: Variant = _clipboard_blueprint.get("wires", [])
		if raw_wires is Array:
			for w_var in (raw_wires as Array):
				if not (w_var is Dictionary):
					continue
				var w_entry := w_var as Dictionary
				var rel := _parse_vec2i(w_entry.get("rel_tile", [0, 0]))
				var tile := anchor + rel
				var wtype := str(w_entry.get("type", "wire"))
				var tier := clampi(int(w_entry.get("tier", 1)), 1, 3)
				var dirs := _parse_vec2i_array(w_entry.get("dirs", []))
				if wtype == "crossing":
					if wire_system.has_method("set_crossing"):
						wire_system.set_crossing(tile, tier)
				elif wtype == "junction":
					var j_dirs: Array[Vector2i] = dirs if not dirs.is_empty() else [Vector2i(1, 0)]
					if wire_system.has_method("set_junction"):
						wire_system.set_junction(tile, [j_dirs[0]], tier)
						for i in range(1, j_dirs.size()):
							if wire_system.has_method("add_junction_dir"):
								wire_system.add_junction_dir(tile, j_dirs[i])
				else:
					var d := dirs[0] if not dirs.is_empty() else Vector2i(1, 0)
					if wire_system.has_method("set_wire"):
						wire_system.set_wire(tile, d, tier)

	_sync_compute_budget()
	_ghost_last_tile = INVALID_TILE


func _on_blueprint_load_requested(bp_data: Dictionary) -> void:
	if bp_data.is_empty():
		return
	if blueprint_modal != null and blueprint_modal.visible:
		blueprint_modal.close_modal()
	var bp_name := str(bp_data.get("name", "Blueprint"))
	var b_arr: Variant = bp_data.get("buildings", [])
	var w_arr: Variant = bp_data.get("wires", [])
	var b_count := (b_arr as Array).size() if b_arr is Array else 0
	var w_count := (w_arr as Array).size() if w_arr is Array else 0
	if b_count == 0 and w_count == 0:
		_post_toast("Blueprint '%s' is empty" % bp_name, "warning")
		return
	if hud != null and hud.has_method("set_blueprint_available"):
		hud.set_blueprint_available(true, bp_name)
	_enter_paste_blueprint_mode(bp_data)
	_post_toast("Loaded '%s' (%d buildings & %d belts) — click to place or press R to rotate" % [bp_name, b_count, w_count], "info")


func _on_blueprint_save_current_requested(bp_name: String) -> void:
	var bp := _build_blueprint_from_current_selection()
	if bp.is_empty():
		_post_toast("Select machines or drag-select a region first!", "warning")
		return
	var sm := _get_save_manager()
	if sm == null or not sm.has_method("save_blueprint"):
		_post_toast("Blueprint storage unavailable", "error")
		return
	var saved: Dictionary = sm.save_blueprint(bp_name, bp)
	if saved.is_empty():
		_post_toast("Failed to save blueprint!", "error")
		return
	if blueprint_modal != null and blueprint_modal.has_method("rebuild"):
		blueprint_modal.rebuild()
	var saved_name := str(saved.get("name", bp_name))
	var b_count := (bp["buildings"] as Array).size()
	var w_count := (bp["wires"] as Array).size()
	_post_toast("Saved blueprint '%s' (%d buildings & %d belts)" % [saved_name, b_count, w_count], "success")


func copy_selected_blueprint() -> void:
	var bp := _build_blueprint_from_current_selection()
	if bp.is_empty():
		if selected_building != null and is_instance_valid(selected_building) and selected_building.definition != null and selected_building.definition.id == &"core":
			_post_toast("Delivery Hub cannot be blueprinted", "warning")
		else:
			_post_toast("Select a machine or drag-select a region (Drag M1) to copy", "warning")
		return
	var b_count := (bp["buildings"] as Array).size()
	var w_count := (bp["wires"] as Array).size()
	var label := _format_selection_summary(b_count, w_count)
	if b_count == 1 and w_count == 0:
		var single_def := _get_building_def(StringName(str((bp["buildings"][0] as Dictionary).get("def_id", ""))))
		if single_def != null:
			label = single_def.display_name
	if hud != null and hud.has_method("set_blueprint_available"):
		hud.set_blueprint_available(true, label)
	_enter_paste_blueprint_mode(bp)
	_post_toast("Copied %d buildings & %d belts — click to place or press R to rotate" % [b_count, w_count], "info")


func _cut_selection() -> void:
	var bp := _build_blueprint_from_current_selection()
	if bp.is_empty():
		if selected_building != null and is_instance_valid(selected_building) and selected_building.definition != null and selected_building.definition.id == &"core":
			_post_toast("Delivery Hub cannot be cut", "warning")
		else:
			_post_toast("Select a machine or drag-select a region (Drag M1) to cut", "warning")
		return

	var b_count := (bp["buildings"] as Array).size()
	var w_count := (bp["wires"] as Array).size()
	var label := _format_selection_summary(b_count, w_count)
	var total_refund := 0.0

	if _has_multi_selection():
		if wire_system != null and wire_system.has_method("has_wire"):
			for t in _selected_wire_tiles:
				if wire_system.has_wire(t):
					wire_system.remove_wire(t)
		for bid in _selected_building_ids:
			var b := building_system.buildings_by_id.get(bid, null) as BuildingBase
			if b == null or not is_instance_valid(b) or b.definition == null or b.definition.id == &"core":
				continue
			total_refund += b.definition.build_cost_credits * b.definition.refund_ratio
			if selected_building == b:
				_select_building(null)
			if hovered_building == b:
				_set_hovered_building(null)
			building_system.remove_building(bid)
		if not economy_manager.sandbox_free_mode and total_refund > 0.0:
			economy_manager.add_credits(total_refund)
		_sync_compute_budget()
	elif selected_building != null and is_instance_valid(selected_building) and selected_building.definition != null and selected_building.definition.id != &"core":
		total_refund = selected_building.definition.build_cost_credits * selected_building.definition.refund_ratio
		_demolish_building(selected_building, false)

	if hud != null and hud.has_method("set_blueprint_available"):
		hud.set_blueprint_available(true, label)
	_enter_paste_blueprint_mode(bp)
	if not economy_manager.sandbox_free_mode and total_refund > 0.0:
		_post_toast("Cut %d buildings & %d belts (+%.0f) — click to place or press R to rotate" % [b_count, w_count, total_refund], "info")
	else:
		_post_toast("Cut %d buildings & %d belts — click to place or press R to rotate" % [b_count, w_count], "info")


func pack_selected_chain_into_recipe_box() -> void:
	if selected_building == null or not is_instance_valid(selected_building) or not (selected_building is OperatorMachine):
		_post_toast("Select an Adder, Multiplier, Divider, or Power machine first to Pack it!", "warning")
		return

	var target_op := selected_building as OperatorMachine
	var supported_ops := ["ADD", "SUB", "MUL", "DIV", "POW", "MOD", "NEG", "SQRT", "GCD"]
	if not (target_op.op in supported_ops):
		_post_toast("This machine can't be packed into a Recipe Box yet.", "warning")
		return

	var mk1_unlocked := research_manager.sandbox_unlocked or research_manager.is_building_unlocked(&"formula_mk1") or research_manager.is_tech_unlocked(&"t2_formula_1")
	if not mk1_unlocked:
		_post_toast("Unlock 'Mini Recipe Box' in Upgrades to pack machine chains!", "warning")
		return

	var mk2_unlocked := research_manager.sandbox_unlocked or research_manager.is_building_unlocked(&"formula_mk2") or research_manager.is_tech_unlocked(&"t3_formula_2")
	var max_allowed_vars := 3 if mk2_unlocked else 2
	var state := {"var_count": 0, "visited": {}, "max_vars": max_allowed_vars}
	var expr: String = _synthesize_building_expression(target_op, 0, state)
	var needed_vars: int = clampi(int(state["var_count"]), 1, max_allowed_vars)

	var target_def_id: StringName = &"formula_mk2" if (needed_vars >= 3 and mk2_unlocked) else &"formula_mk1"
	var recipe_def := _get_building_def(target_def_id)
	if recipe_def == null:
		recipe_def = _get_building_def(&"formula_mk1")
	if recipe_def == null:
		return

	var rot := target_op.rotation_steps
	var eff_fp := BuildingBase.get_rotated_footprint(recipe_def.footprint, rot)
	var old_id := target_op.building_id
	var old_origin := target_op.origin_tile
	var old_refund := target_op.definition.build_cost_credits * target_op.definition.refund_ratio if target_op.definition != null else 0.0
	var net_cost := maxf(0.0, recipe_def.build_cost_credits - old_refund)

	# Try to replace in place at or adjacent to selected machine
	var candidate_offsets: Array[Vector2i] = [
		Vector2i(0, 0),
		Vector2i(-1, 0),
		Vector2i(0, -1),
		Vector2i(-1, -1),
	]
	var chosen_origin := Vector2i(999999, 999999)
	for off in candidate_offsets:
		var cand := old_origin + off
		if _can_place_ignoring_id(cand, eff_fp, old_id):
			chosen_origin = cand
			break

	var cfg := recipe_def.default_config.duplicate(true)
	cfg["expression"] = expr

	if chosen_origin.x < 900000 and economy_manager.can_afford(net_cost):
		building_system.remove_building(old_id)
		var placed := building_system.place_building(recipe_def, chosen_origin, rot)
		if placed != null:
			if not economy_manager.sandbox_free_mode and net_cost > 0.0:
				economy_manager.spend_credits(net_cost)
			placed.apply_config(cfg)
			if placed is FormulaMachine:
				(placed as FormulaMachine).compile_expression(expr)
			_select_building(placed)
			_sync_compute_budget()
			if field_guide != null:
				field_guide.record_event(&"aha_algebra", 1)
			if _floating_popups != null:
				_floating_popups.spawn(placed.position + Vector2(0.0, -24.0), "Packed: %s" % expr, Color(0.702, 0.533, 1.0), 2.1, 12)
			_post_toast("Packed into %s: %s!" % [recipe_def.display_name, expr], "success")
			return

	# Fallback when tight on space or coins: load synthesized Recipe Box onto placement cursor!
	copied_blueprint = {
		"def_id": recipe_def.id,
		"display_name": recipe_def.display_name,
		"rot": rot,
		"config": cfg,
	}
	_clipboard_blueprint = {
		"size": [eff_fp.x, eff_fp.y],
		"buildings": [{
			"def_id": String(recipe_def.id),
			"rel_tile": [0, 0],
			"rot": rot,
			"config": cfg.duplicate(true),
		}],
		"wires": [],
	}
	_clipboard_bp_rev += 1
	if hud != null and hud.has_method("set_blueprint_available"):
		hud.set_blueprint_available(true, recipe_def.display_name)
	_cancel_wire_drag()
	current_state = ToolState.PLACING_BUILDING
	placing_def = recipe_def
	placing_rot = rot
	placing_blueprint_config = cfg
	hud.set_active_tool("b:%s" % String(recipe_def.id))
	if field_guide != null:
		field_guide.record_event(&"aha_algebra", 1)
	_post_toast("Packed '%s' into %s — click open space to place!" % [expr, recipe_def.display_name], "success")


func _can_place_ignoring_id(origin: Vector2i, fp: Vector2i, ignore_bid: int) -> bool:
	if not grid_system.is_rect_in_bounds(origin, fp):
		return false
	for x in range(fp.x):
		for y in range(fp.y):
			var occ := grid_system.get_building_id_at(origin + Vector2i(x, y))
			if occ != -1 and occ != ignore_bid:
				return false
	return true


func _alloc_var_name(state: Dictionary) -> String:
	var names := ["a", "b", "c", "d"]
	var idx: int = int(state.get("var_count", 0))
	var limit: int = clampi(int(state.get("max_vars", 2)), 1, 4)
	if idx >= limit:
		idx = limit - 1
	else:
		state["var_count"] = idx + 1
	return names[idx]


func _find_upstream_feeder(b: BuildingBase, input_port_idx: int, max_steps: int = 12) -> BuildingBase:
	if b == null or building_system == null:
		return null
	var port_tile := b.get_port_world_tile(input_port_idx)
	var port_facing := b.get_port_world_facing(input_port_idx)
	var adj := port_tile + port_facing

	# 1. Direct adjacent building whose output port points into port_tile
	var adj_b := building_system.get_building_at_tile(adj)
	if adj_b != null and adj_b != b:
		for out_idx in adj_b.get_output_port_indices():
			if adj_b.get_port_adjacent_tile(out_idx) == port_tile:
				return adj_b

	# 2. Trace backwards along a short chain of classic wires feeding into port_tile
	if wire_system == null or not wire_system.has_method("has_wire"):
		return null
	var cur_target := port_tile
	var cur_wire := adj
	var seen_tiles := {}
	for _step in range(max_steps):
		if seen_tiles.has(cur_wire) or not wire_system.has_wire(cur_wire):
			break
		seen_tiles[cur_wire] = true
		var wtype: String = str(wire_system.get_wire_type(cur_wire))
		if wtype == "wire":
			var wdir: Vector2i = wire_system.get_wire_dir(cur_wire)
			if cur_wire + wdir != cur_target:
				break
		# Check all 8 neighbors for a building output or upstream wire pointing into cur_wire
		var found_next := false
		for d in WIRE_DIRS:
			var prev_t := cur_wire - d
			var cand_b := building_system.get_building_at_tile(prev_t)
			if cand_b != null and cand_b != b:
				for out_idx in cand_b.get_output_port_indices():
					if cand_b.get_port_adjacent_tile(out_idx) == cur_wire:
						return cand_b
			if not seen_tiles.has(prev_t) and wire_system.has_wire(prev_t):
				if str(wire_system.get_wire_type(prev_t)) == "wire" and prev_t + wire_system.get_wire_dir(prev_t) == cur_wire:
					cur_target = cur_wire
					cur_wire = prev_t
					found_next = true
					break
		if not found_next:
			break
	return null


func _synthesize_building_expression(b: BuildingBase, depth: int, state: Dictionary) -> String:
	if b == null:
		return _alloc_var_name(state)
	var visited: Dictionary = state["visited"]
	if visited.has(b.building_id) or depth > 2:
		return _alloc_var_name(state)
	visited[b.building_id] = true

	if b is SourceMachine:
		var sm := b as SourceMachine
		if sm.mode == "constant":
			return ("(%d)" % sm.constant_value) if sm.constant_value < 0 else str(sm.constant_value)
		return _alloc_var_name(state)

	if b is OperatorMachine:
		var om := b as OperatorMachine
		var in_ports := om.get_input_port_indices()
		if om.op == "NEG" or om.op == "SQRT":
			var up_a := _find_upstream_feeder(om, in_ports[0]) if not in_ports.is_empty() else null
			var expr_a := _synthesize_building_expression(up_a, depth + 1, state) if up_a != null else _alloc_var_name(state)
			if om.op == "NEG":
				return "(-%s)" % expr_a if depth > 0 else ("-%s" % expr_a)
			return "sqrt(%s)" % expr_a

		var up0 := _find_upstream_feeder(om, in_ports[0]) if in_ports.size() >= 1 else null
		var up1 := _find_upstream_feeder(om, in_ports[1]) if in_ports.size() >= 2 else null
		var lhs := _synthesize_building_expression(up0, depth + 1, state) if up0 != null else _alloc_var_name(state)
		var rhs := _synthesize_building_expression(up1, depth + 1, state) if up1 != null else _alloc_var_name(state)

		if om.op == "GCD":
			return "gcd(%s, %s)" % [lhs, rhs]

		var op_sym := "+"
		match om.op:
			"ADD": op_sym = "+"
			"SUB": op_sym = "-"
			"MUL": op_sym = "*"
			"DIV": op_sym = "/"
			"MOD": op_sym = "%"
			"POW": op_sym = "^"
		var combined := "%s %s %s" % [lhs, op_sym, rhs]
		if depth > 0 and (om.op == "ADD" or om.op == "SUB"):
			return "(%s)" % combined
		return combined

	return _alloc_var_name(state)


func paste_blueprint() -> void:
	if not _clipboard_blueprint.is_empty():
		_enter_paste_blueprint_mode(_clipboard_blueprint)
		return
	if copied_blueprint.is_empty():
		_post_toast("No blueprint copied (select machines and press Ctrl+C, or open Blueprints)", "warning")
		return
	var def_id: StringName = copied_blueprint["def_id"]
	var def := _get_building_def(def_id)
	if def == null:
		return
	var rot := int(copied_blueprint.get("rot", 0))
	var eff_fp := BuildingBase.get_rotated_footprint(def.footprint, rot)
	var single_bp := {
		"size": [eff_fp.x, eff_fp.y],
		"buildings": [{
			"def_id": String(def_id),
			"rel_tile": [0, 0],
			"rot": rot,
			"config": (copied_blueprint.get("config", {}) as Dictionary).duplicate(true),
		}],
		"wires": [],
	}
	_enter_paste_blueprint_mode(single_bp)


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
	var unseen_unlocks_data: Array = []
	if hud != null and hud.has_method("get_unseen_unlocks"):
		var raw_unseen: Variant = hud.call("get_unseen_unlocks")
		if raw_unseen is Array:
			unseen_unlocks_data = (raw_unseen as Array).duplicate()

	return {
		"mode": game_mode,
		"defense_mode_enabled": defense_mode_enabled,
		"sim_clock": sim_clock.serialize(),
		"economy": economy_manager.serialize(),
		"research": research_manager.serialize(),
		"field_guide": field_guide.serialize() if field_guide != null else {},
		"camera": cam_data,
		"buildings": building_system.serialize_buildings(),
		"wires": wires_data,
		"wire_items": items_data,
		"unseen_unlocks": unseen_unlocks_data,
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

	var fg_d: Variant = data.get("field_guide", {})
	if field_guide != null and fg_d is Dictionary:
		field_guide.deserialize(fg_d)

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
	var unseen_arr: Variant = data.get("unseen_unlocks", [])
	if unseen_arr is Array:
		_loaded_unseen_unlocks = (unseen_arr as Array).duplicate()
		_has_loaded_unseen_unlocks = true
	else:
		_loaded_unseen_unlocks = []
		_has_loaded_unseen_unlocks = false
	if hud != null:
		hud.game_mode = game_mode
		hud.defense_mode_enabled = defense_mode_enabled
		if _has_loaded_unseen_unlocks and hud.has_method("set_unseen_unlocks"):
			hud.call("set_unseen_unlocks", _loaded_unseen_unlocks)
		hud.refresh_all()
	return true


func save_to_slot(slot: String, is_auto: bool = false) -> bool:
	var sm := _get_save_manager()
	if sm == null:
		return false
	var ok: bool = sm.save_game(slot, build_save_payload())
	if ok:
		_post_toast("Auto-saved workshop" if is_auto else ("Saved workshop to %s" % slot), "success")
	else:
		_post_toast("Failed to save workshop!", "error")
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
