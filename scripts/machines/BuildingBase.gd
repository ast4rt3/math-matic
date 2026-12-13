extends Node2D
class_name BuildingBase

const TILE_SIZE: int = 16
const THROUGHPUT_WINDOW_TICKS: int = 40 # 2.0 seconds at 20 TPS
const ThemePal = preload("res://scripts/ui/MathTheme.gd")

enum Status {
	IDLE = 0,
	RUNNING = 1,
	STARVED = 2,
	BLOCKED = 3,
	ERROR = 4,
}

var building_id: int = -1
var definition: BuildingDefinition = null
var origin_tile: Vector2i = Vector2i.ZERO
var rotation_steps: int = 0

var input_buffers: Array = [] # Array of Arrays (indexed by port_idx)
var output_buffers: Array = [] # Array of Arrays (indexed by port_idx)

var status: int = Status.IDLE
var status_message: String = ""
var selected: bool = false
var hovered: bool = false
var cycle_progress: float = 0.0

var items_in_s: float = 0.0
var items_out_s: float = 0.0

var _in_ring: PackedInt32Array = PackedInt32Array()
var _out_ring: PackedInt32Array = PackedInt32Array()
var _ring_idx: int = 0
var _in_tick_accum: int = 0
var _out_tick_accum: int = 0
var _in_window_sum: int = 0
var _out_window_sum: int = 0

var _icon_tex: Texture2D = null
var _redraw_dirty: bool = true
var world_rect: Rect2 = Rect2()

# Smooth procedural animation state (driven by BuildingSystem.update_visuals at 20 Hz when visible)
var _anim_phase: float = 0.0
var _emit_flash: float = 0.0
var _receive_flash: float = 0.0
var _visual_progress: float = 0.0

# Precomputed static geometry & port caches (rebuilt only in setup() / nerdy mode toggle)
var _cached_geometry_valid: bool = false
var _cached_eff_fp: Vector2i = Vector2i(2, 2)
var _cached_input_ports: Array[int] = []
var _cached_output_ports: Array[int] = []
var _cached_port_local_tiles: Array[Vector2i] = []
var _cached_port_world_tiles: Array[Vector2i] = []
var _cached_port_world_facings: Array[Vector2i] = []
var _cached_port_adj_tiles: Array[Vector2i] = []

var _cached_body_rect: Rect2 = Rect2()
var _cached_well_rect: Rect2 = Rect2()
var _cached_shadow_poly: PackedVector2Array = PackedVector2Array()
var _cached_body_poly: PackedVector2Array = PackedVector2Array()
var _cached_body_outline: PackedVector2Array = PackedVector2Array()
var _cached_well_poly: PackedVector2Array = PackedVector2Array()
var _cached_well_outline: PackedVector2Array = PackedVector2Array()
var _cached_sel_halo_outer_poly: PackedVector2Array = PackedVector2Array()
var _cached_sel_halo_inner_poly: PackedVector2Array = PackedVector2Array()
var _cached_hov_halo_poly: PackedVector2Array = PackedVector2Array()
var _cached_brass_ticks: PackedVector2Array = PackedVector2Array()
var _cached_select_brackets: PackedVector2Array = PackedVector2Array()
var _cached_chamfer_a: Vector2 = Vector2.ZERO
var _cached_chamfer_b: Vector2 = Vector2.ZERO
var _cached_bar_a: Vector2 = Vector2.ZERO
var _cached_bar_b: Vector2 = Vector2.ZERO
var _cached_led_pos: Vector2 = Vector2.ZERO
var _cached_accent: Color = ThemePal.ACCENT_DEFAULT
var _cached_port_draw_info: Array[Dictionary] = []

static var _texture_cache: Dictionary = {}
static var cached_nerdy_mode: bool = false
static var _cached_font: Font = null


func _init() -> void:
	set_process(false)
	_in_ring.resize(THROUGHPUT_WINDOW_TICKS)
	_out_ring.resize(THROUGHPUT_WINDOW_TICKS)
	_in_ring.fill(0)
	_out_ring.fill(0)


func _ready() -> void:
	set_process(false)


static func set_cached_nerdy_mode(enabled: bool) -> void:
	cached_nerdy_mode = enabled


static func get_cached_font() -> Font:
	if _cached_font == null:
		_cached_font = ThemeDB.fallback_font
	return _cached_font


static func _make_closed_polyline(pts: PackedVector2Array) -> PackedVector2Array:
	if pts.is_empty():
		return PackedVector2Array()
	var closed := PackedVector2Array(pts)
	closed.append(pts[0])
	return closed


static func get_rotated_footprint(fp: Vector2i, rot_steps: int) -> Vector2i:
	var steps := posmod(rot_steps, 4)
	if steps == 1 or steps == 3:
		return Vector2i(fp.y, fp.x)
	return fp


static func rotate_tile(local_tile: Vector2i, footprint: Vector2i, rot_steps: int) -> Vector2i:
	var steps := posmod(rot_steps, 4)
	var cur := local_tile
	var fp := footprint
	for _i in range(steps):
		cur = Vector2i(fp.y - 1 - cur.y, cur.x)
		fp = Vector2i(fp.y, fp.x)
	return cur


static func rotate_dir(facing: Vector2i, rot_steps: int) -> Vector2i:
	var steps := posmod(rot_steps, 4)
	var d := facing
	for _i in range(steps):
		d = Vector2i(-d.y, d.x)
	return d


func setup(p_building_id: int, p_def: BuildingDefinition, p_origin_tile: Vector2i, p_rot_steps: int = 0) -> void:
	building_id = p_building_id
	definition = p_def
	origin_tile = p_origin_tile
	rotation_steps = posmod(p_rot_steps, 4) if (p_def != null and p_def.rotatable) else 0

	input_buffers.clear()
	output_buffers.clear()
	if definition != null:
		for _p in definition.ports:
			input_buffers.append([])
			output_buffers.append([])
		if definition.icon_path != "":
			_icon_tex = _load_cached_texture(definition.icon_path)
		if not definition.default_config.is_empty():
			apply_config(definition.default_config)

	var eff_fp := get_rotated_footprint(definition.footprint, rotation_steps) if definition != null else Vector2i(2, 2)
	var size_px := Vector2(eff_fp) * float(TILE_SIZE)
	var origin_px := Vector2(origin_tile) * float(TILE_SIZE)
	world_rect = Rect2(origin_px, size_px)
	position = origin_px + size_px * 0.5
	z_index = 5
	_anim_phase = fmod(float(maxi(0, building_id)) * 1.37, TAU)
	_rebuild_geometry_cache()
	_on_setup()
	_redraw_dirty = false
	queue_redraw()


static func _load_cached_texture(path: String) -> Texture2D:
	if _texture_cache.has(path):
		return _texture_cache[path] as Texture2D
	if ResourceLoader.exists(path):
		var tex := ResourceLoader.load(path) as Texture2D
		_texture_cache[path] = tex
		return tex
	_texture_cache[path] = null
	return null


func _on_setup() -> void:
	pass


func _rebuild_geometry_cache() -> void:
	var fp := get_rotated_footprint(definition.footprint, rotation_steps) if definition != null else Vector2i(2, 2)
	_cached_eff_fp = fp
	var size_px := Vector2(fp) * float(TILE_SIZE)
	var half := size_px * 0.5
	world_rect = Rect2(Vector2(origin_tile) * float(TILE_SIZE), size_px)

	var rect := Rect2(-half, size_px)
	_cached_body_rect = rect.grow(-0.6)
	_cached_accent = _get_category_color()

	var radius := 3.0 if fp.x <= 2 else 4.5
	var shadow_rect := Rect2(_cached_body_rect.position + Vector2(2.0, 3.0), _cached_body_rect.size)
	_cached_shadow_poly = ThemePal.rounded_rect_points(shadow_rect, radius, 4)

	_cached_body_poly = ThemePal.rounded_rect_points(_cached_body_rect, radius, 4)
	_cached_body_outline = _make_closed_polyline(_cached_body_poly)

	_cached_sel_halo_outer_poly = ThemePal.rounded_rect_points(_cached_body_rect.grow(2.6), radius + 2.0, 4)
	_cached_sel_halo_inner_poly = ThemePal.rounded_rect_points(_cached_body_rect.grow(1.4), radius + 1.0, 4)
	_cached_hov_halo_poly = ThemePal.rounded_rect_points(_cached_body_rect.grow(1.8), radius + 1.4, 4)

	var top_inset := radius + 1.0
	_cached_chamfer_a = Vector2(_cached_body_rect.position.x + top_inset, _cached_body_rect.position.y + 0.9)
	_cached_chamfer_b = Vector2(_cached_body_rect.end.x - top_inset, _cached_body_rect.position.y + 0.9)

	var bar_margin := 4.5 if fp.x <= 2 else 7.0
	var bar_y := _cached_body_rect.position.y + 1.8
	_cached_bar_a = Vector2(_cached_body_rect.position.x + bar_margin, bar_y)
	_cached_bar_b = Vector2(_cached_body_rect.end.x - bar_margin, bar_y)

	var well_inset := 3.6 if fp.x <= 2 else 4.5
	_cached_well_rect = _cached_body_rect.grow(-well_inset)
	var well_radius := 2.0 if fp.x <= 2 else 3.0
	_cached_well_poly = ThemePal.rounded_rect_points(_cached_well_rect, well_radius, 4)
	_cached_well_outline = _make_closed_polyline(_cached_well_poly)

	# 4-corner brass registration ticks packed for single draw_multiline call
	var tick_rect := _cached_body_rect.grow(-1.6)
	var tlen := 2.2 if fp.x <= 2 else 3.5
	var tr := Vector2(tick_rect.end.x, tick_rect.position.y)
	var bl := Vector2(tick_rect.position.x, tick_rect.end.y)
	_cached_brass_ticks = PackedVector2Array([
		tick_rect.position, tick_rect.position + Vector2(tlen, 0.0),
		tick_rect.position, tick_rect.position + Vector2(0.0, tlen),
		tr, tr + Vector2(-tlen, 0.0),
		tr, tr + Vector2(0.0, tlen),
		bl, bl + Vector2(tlen, 0.0),
		bl, bl + Vector2(0.0, -tlen),
		tick_rect.end, tick_rect.end + Vector2(-tlen, 0.0),
		tick_rect.end, tick_rect.end + Vector2(0.0, -tlen),
	])

	# Selection corner brackets packed for single draw_multiline call
	var br_r := _cached_body_rect.grow(1.8)
	var blen := 4.5 if fp.x <= 2 else 6.5
	var b_tr := Vector2(br_r.end.x, br_r.position.y)
	var b_bl := Vector2(br_r.position.x, br_r.end.y)
	_cached_select_brackets = PackedVector2Array([
		br_r.position, br_r.position + Vector2(blen, 0.0),
		br_r.position, br_r.position + Vector2(0.0, blen),
		b_tr, b_tr + Vector2(-blen, 0.0),
		b_tr, b_tr + Vector2(0.0, blen),
		b_bl, b_bl + Vector2(blen, 0.0),
		b_bl, b_bl + Vector2(0.0, -blen),
		br_r.end, br_r.end + Vector2(-blen, 0.0),
		br_r.end, br_r.end + Vector2(0.0, -blen),
	])

	var led_offset := 3.8 if fp.x <= 2 else 5.0
	_cached_led_pos = Vector2(half.x - led_offset, -half.y + led_offset)

	# Precompute port topology & socket draw polygons
	_cached_input_ports.clear()
	_cached_output_ports.clear()
	_cached_port_local_tiles.clear()
	_cached_port_world_tiles.clear()
	_cached_port_world_facings.clear()
	_cached_port_adj_tiles.clear()
	_cached_port_draw_info.clear()

	if definition != null:
		var fsize := 7 if fp.x <= 2 else 8
		for i in range(definition.ports.size()):
			var p := definition.ports[i]
			var is_input := (p.role == PortDef.Role.INPUT)
			if is_input:
				_cached_input_ports.append(i)
			elif p.role == PortDef.Role.OUTPUT:
				_cached_output_ports.append(i)

			var lt := rotate_tile(p.local_tile, definition.footprint, rotation_steps)
			var wt := origin_tile + lt
			var wf := rotate_dir(p.facing, rotation_steps)
			_cached_port_local_tiles.append(lt)
			_cached_port_world_tiles.append(wt)
			_cached_port_world_facings.append(wf)
			_cached_port_adj_tiles.append(wt + wf)

			var fvec := Vector2(wf)
			var perp := Vector2(-fvec.y, fvec.x)
			var tile_center := -half + (Vector2(lt) + Vector2(0.5, 0.5)) * float(TILE_SIZE)
			var edge_pos := tile_center + fvec * (float(TILE_SIZE) * 0.5 - 1.2)
			var port_col := ThemePal.PORT_INPUT if is_input else ThemePal.PORT_OUTPUT
			var active_col := port_col.lightened(0.25)

			var plate_half_w := 3.6
			var plate_depth := 3.2
			var outer_c := edge_pos + fvec * 0.7
			var inner_c := edge_pos - fvec * plate_depth
			var plate_pts := PackedVector2Array([
				outer_c + perp * plate_half_w,
				outer_c - perp * plate_half_w,
				inner_c - perp * plate_half_w,
				inner_c + perp * plate_half_w,
			])
			var plate_closed := _make_closed_polyline(plate_pts)

			var arrow_dir := -fvec if is_input else fvec
			var a_perp := Vector2(-arrow_dir.y, arrow_dir.x)
			var chev_center := edge_pos - fvec * 1.1
			var tip := chev_center + arrow_dir * 2.1
			var base_c := chev_center - arrow_dir * 1.6
			var tri := PackedVector2Array([
				tip,
				base_c + a_perp * 2.5,
				base_c - a_perp * 2.5,
			])

			var raw_lbl := p.label
			var disp_lbl := _format_port_label(raw_lbl, cached_nerdy_mode) if raw_lbl != "" else ""
			_cached_port_draw_info.append({
				"port_idx": i,
				"is_input": is_input,
				"plate_poly": plate_pts,
				"plate_outline": plate_closed,
				"chev_tri": tri,
				"lbl_pos": edge_pos - fvec * 5.6,
				"fsize": fsize,
				"raw_label": raw_lbl,
				"disp_label": disp_lbl,
				"port_col": port_col,
				"active_col": active_col,
				"border_idle": Color(port_col.r, port_col.g, port_col.b, 0.65),
				"border_active": Color(active_col.r, active_col.g, active_col.b, 0.65),
				"lbl_col_idle": port_col.lightened(0.32),
				"lbl_col_active": active_col.lightened(0.32),
			})

	_cached_geometry_valid = true


func on_nerdy_mode_changed() -> void:
	for info in _cached_port_draw_info:
		var raw_lbl: String = info["raw_label"]
		if raw_lbl != "":
			info["disp_label"] = _format_port_label(raw_lbl, cached_nerdy_mode)
	_redraw_dirty = true
	queue_redraw()


func get_effective_footprint() -> Vector2i:
	if _cached_geometry_valid:
		return _cached_eff_fp
	if definition == null:
		return Vector2i(2, 2)
	return get_rotated_footprint(definition.footprint, rotation_steps)


func get_port_local_tile(port_idx: int) -> Vector2i:
	if _cached_geometry_valid:
		if port_idx >= 0 and port_idx < _cached_port_local_tiles.size():
			return _cached_port_local_tiles[port_idx]
		return Vector2i.ZERO
	if definition == null or port_idx < 0 or port_idx >= definition.ports.size():
		return Vector2i.ZERO
	return rotate_tile(definition.ports[port_idx].local_tile, definition.footprint, rotation_steps)


func get_port_world_tile(port_idx: int) -> Vector2i:
	if _cached_geometry_valid:
		if port_idx >= 0 and port_idx < _cached_port_world_tiles.size():
			return _cached_port_world_tiles[port_idx]
		return origin_tile
	return origin_tile + get_port_local_tile(port_idx)


func get_port_world_facing(port_idx: int) -> Vector2i:
	if _cached_geometry_valid:
		if port_idx >= 0 and port_idx < _cached_port_world_facings.size():
			return _cached_port_world_facings[port_idx]
		return Vector2i.RIGHT
	if definition == null or port_idx < 0 or port_idx >= definition.ports.size():
		return Vector2i.RIGHT
	return rotate_dir(definition.ports[port_idx].facing, rotation_steps)


func get_port_adjacent_tile(port_idx: int) -> Vector2i:
	if _cached_geometry_valid:
		if port_idx >= 0 and port_idx < _cached_port_adj_tiles.size():
			return _cached_port_adj_tiles[port_idx]
		return origin_tile
	return get_port_world_tile(port_idx) + get_port_world_facing(port_idx)


func get_input_port_indices() -> Array[int]:
	if _cached_geometry_valid:
		return _cached_input_ports
	var out: Array[int] = []
	if definition == null:
		return out
	for i in range(definition.ports.size()):
		if definition.ports[i].role == PortDef.Role.INPUT:
			out.append(i)
	return out


func get_output_port_indices() -> Array[int]:
	if _cached_geometry_valid:
		return _cached_output_ports
	var out: Array[int] = []
	if definition == null:
		return out
	for i in range(definition.ports.size()):
		if definition.ports[i].role == PortDef.Role.OUTPUT:
			out.append(i)
	return out


func can_accept_at_port(port_idx: int) -> bool:
	if definition == null or port_idx < 0 or port_idx >= definition.ports.size():
		return false
	var port := definition.ports[port_idx]
	if port.role != PortDef.Role.INPUT:
		return false
	var buf: Array = input_buffers[port_idx]
	return buf.size() < port.max_buffer


func receive_at_port(port_idx: int, value: Variant) -> bool:
	if definition == null or port_idx < 0 or port_idx >= definition.ports.size():
		return false
	var port := definition.ports[port_idx]
	if port.role != PortDef.Role.INPUT:
		return false
	var buf: Array = input_buffers[port_idx]
	buf.append(value)
	_in_tick_accum += 1
	trigger_receive_flash(0.75)
	_on_item_received(port_idx, value)
	_redraw_dirty = true
	return true


func _on_item_received(_port_idx: int, _value: Variant) -> void:
	pass


func can_push_output_at_port(port_idx: int) -> bool:
	if definition == null or port_idx < 0 or port_idx >= definition.ports.size():
		return false
	var port := definition.ports[port_idx]
	if port.role != PortDef.Role.OUTPUT:
		return false
	var buf: Array = output_buffers[port_idx]
	return buf.size() < port.max_buffer


func push_output_at_port(port_idx: int, value: Variant) -> bool:
	if not can_push_output_at_port(port_idx):
		return false
	var buf: Array = output_buffers[port_idx]
	buf.append(value)
	trigger_emit_flash(1.0)
	_redraw_dirty = true
	return true


func has_output_at_port(port_idx: int) -> bool:
	if port_idx < 0 or port_idx >= output_buffers.size():
		return false
	var buf: Array = output_buffers[port_idx]
	return not buf.is_empty()


func peek_output_at_port(port_idx: int) -> Variant:
	if not has_output_at_port(port_idx):
		return null
	var buf: Array = output_buffers[port_idx]
	return buf[0]


func pop_output_at_port(port_idx: int) -> Variant:
	if not has_output_at_port(port_idx):
		return null
	var buf: Array = output_buffers[port_idx]
	var val: Variant = buf.pop_front()
	_out_tick_accum += 1
	_redraw_dirty = true
	return val


func sim_tick(tick: int, efficiency: float) -> void:
	var prev_status := status
	_update_throughput_window()
	_on_sim_tick(tick, efficiency)
	if status != prev_status:
		_redraw_dirty = true


func _on_sim_tick(_tick: int, _efficiency: float) -> void:
	pass


func _update_throughput_window() -> void:
	_in_window_sum -= _in_ring[_ring_idx]
	_in_ring[_ring_idx] = _in_tick_accum
	_in_window_sum += _in_tick_accum
	_in_tick_accum = 0

	_out_window_sum -= _out_ring[_ring_idx]
	_out_ring[_ring_idx] = _out_tick_accum
	_out_window_sum += _out_tick_accum
	_out_tick_accum = 0

	_ring_idx = (_ring_idx + 1) % THROUGHPUT_WINDOW_TICKS
	# 40 ticks = 2.0 seconds
	items_in_s = float(_in_window_sum) * 0.5
	items_out_s = float(_out_window_sum) * 0.5


func get_compute_draw() -> float:
	if definition == null:
		return 0.0
	return maxf(0.0, definition.compute_draw)


func get_compute_bonus() -> float:
	if definition == null:
		return 0.0
	return maxf(0.0, -definition.compute_draw)


func set_selected(is_sel: bool) -> void:
	if selected != is_sel:
		selected = is_sel
		queue_redraw()


func set_hovered(is_hov: bool) -> void:
	if hovered != is_hov:
		hovered = is_hov
		queue_redraw()


func apply_config(_cfg: Dictionary) -> void:
	_redraw_dirty = true


func serialize_state() -> Dictionary:
	var in_ser: Array = []
	for buf in input_buffers:
		var arr: Array = []
		for v in buf:
			if v != null and v.has_method("to_dict"):
				arr.append(v.to_dict())
		in_ser.append(arr)

	var out_ser: Array = []
	for buf in output_buffers:
		var arr: Array = []
		for v in buf:
			if v != null and v.has_method("to_dict"):
				arr.append(v.to_dict())
		out_ser.append(arr)

	return {
		"cycle_progress": cycle_progress,
		"input_buffers": in_ser,
		"output_buffers": out_ser,
	}


func deserialize_state(data: Dictionary) -> void:
	cycle_progress = float(data.get("cycle_progress", 0.0))
	var in_ser: Array = data.get("input_buffers", [])
	for i in range(mini(in_ser.size(), input_buffers.size())):
		var buf: Array = input_buffers[i]
		buf.clear()
		for item_d in in_ser[i]:
			if item_d is Dictionary:
				buf.append(MathValue.from_dict(item_d))

	var out_ser: Array = data.get("output_buffers", [])
	for i in range(mini(out_ser.size(), output_buffers.size())):
		var buf: Array = output_buffers[i]
		buf.clear()
		for item_d in out_ser[i]:
			if item_d is Dictionary:
				buf.append(MathValue.from_dict(item_d))
	queue_redraw()


func get_inspector_info() -> Dictionary:
	var port_info: Array = []
	if definition != null:
		for i in range(definition.ports.size()):
			var p := definition.ports[i]
			var buf: Array = input_buffers[i] if p.role == PortDef.Role.INPUT else output_buffers[i]
			var front_str := ""
			if not buf.is_empty() and buf[0] != null and buf[0].has_method("display_short"):
				front_str = buf[0].display_short(8)
			port_info.append({
				"index": i,
				"port_id": String(p.port_id),
				"role": "INPUT" if p.role == PortDef.Role.INPUT else "OUTPUT",
				"label": p.label,
				"buffered": buf.size(),
				"max_buffer": p.max_buffer,
				"front": front_str,
			})
	return {
		"building_id": building_id,
		"def_id": String(definition.id) if definition != null else "",
		"display_name": definition.display_name if definition != null else name,
		"nerdy_name": definition.nerdy_name if definition != null else "",
		"category": definition.category if definition != null else "",
		"machine_kind": String(definition.machine_kind) if definition != null else "",
		"status": status,
		"status_name": _status_name(),
		"status_message": status_message,
		"items_in_s": items_in_s,
		"items_out_s": items_out_s,
		"compute_draw": get_compute_draw(),
		"compute_bonus": get_compute_bonus(),
		"ports": port_info,
	}


func _status_name() -> String:
	match status:
		Status.RUNNING:
			return "Running"
		Status.STARVED:
			return "Waiting"
		Status.BLOCKED:
			return "Belt Full"
		Status.ERROR:
			return "Hiccup"
		_:
			return "Idle"


func _get_category_color() -> Color:
	if definition == null:
		return ThemePal.ACCENT_DEFAULT
	return ThemePal.get_category_color(definition.category)


func _get_status_color() -> Color:
	return ThemePal.get_status_color(status)


func _get_display_symbol() -> String:
	if definition == null:
		return "?"
	return definition.display_name.left(3).to_upper()


func _get_display_subtitle() -> String:
	return ""


func trigger_emit_flash(strength: float = 1.0) -> void:
	_emit_flash = maxf(_emit_flash, clampf(strength, 0.0, 1.25))


func trigger_receive_flash(strength: float = 0.8) -> void:
	_receive_flash = maxf(_receive_flash, clampf(strength, 0.0, 1.25))


func _get_normalized_cycle_progress() -> float:
	if definition == null:
		return 0.0
	var needed := float(maxi(1, definition.base_cycle_ticks))
	return clampf(cycle_progress / needed, 0.0, 1.0)


func _is_visually_active() -> bool:
	return (
		status == Status.RUNNING
		or status == Status.ERROR
		or _emit_flash > 0.005
		or _receive_flash > 0.005
		or selected
	)


func _on_visual_process(_delta: float) -> void:
	pass


func step_visual(delta: float) -> bool:
	var active := _is_visually_active()
	if not active:
		var needs_redraw := _redraw_dirty
		_redraw_dirty = false
		if _visual_progress > 0.005 and status == Status.IDLE:
			_visual_progress = maxf(0.0, _visual_progress - delta * 4.0)
			needs_redraw = true
		if needs_redraw:
			queue_redraw()
		return needs_redraw

	_anim_phase += delta
	if _anim_phase > TAU * 120.0:
		_anim_phase -= TAU * 120.0

	if _emit_flash > 0.0:
		_emit_flash = maxf(0.0, _emit_flash - delta * 3.0)
	if _receive_flash > 0.0:
		_receive_flash = maxf(0.0, _receive_flash - delta * 3.6)

	var target_prog := _get_normalized_cycle_progress()
	if target_prog < _visual_progress - 0.45:
		_visual_progress = target_prog
	else:
		_visual_progress = lerpf(_visual_progress, target_prog, minf(1.0, delta * 18.0))

	_on_visual_process(delta)
	_redraw_dirty = false
	queue_redraw()
	return true


static func _format_port_label(raw_label: String, nerdy: bool = false) -> String:
	match raw_label:
		"A":
			return "a"
		"B":
			return "b"
		"C":
			return "c"
		"D":
			return "d"
		"T":
			return "⊤" if nerdy else "✓"
		"F":
			return "⊥" if nerdy else "✕"
		_:
			return raw_label


func _draw_rounded_rect(r: Rect2, radius: float, fill_col: Color, border_col: Color = Color.TRANSPARENT, border_w: float = 1.0) -> void:
	var pts := ThemePal.rounded_rect_points(r, radius, 4)
	if fill_col.a > 0.001:
		draw_colored_polygon(pts, fill_col)
	if border_col.a > 0.001 and border_w > 0.0:
		var closed := PackedVector2Array(pts)
		closed.append(pts[0])
		draw_polyline(closed, border_col, border_w, true)


func _draw_centered_text(font: Font, pos: Vector2, text: String, font_size: int, col: Color, shadow: bool = true) -> void:
	if font == null or text == "":
		return
	var dim := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var draw_pos := Vector2(pos.x - dim.x * 0.5, pos.y + dim.y * 0.30)
	if shadow:
		draw_string(font, draw_pos + Vector2(0.0, 0.8), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0.0, 0.0, 0.0, 0.65))
	draw_string(font, draw_pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, col)


func _draw_machine_interior(well_rect: Rect2, accent: Color, font: Font) -> void:
	if font == null:
		return
	var sym := _get_display_symbol()
	var sub := _get_display_subtitle()
	var sym_size := 11 if well_rect.size.x <= 26.0 else 13
	if sym.length() > 4:
		sym_size = 9
	var center := well_rect.get_center()
	var y_off := -3.0 if sub != "" else 0.0
	_draw_centered_text(font, center + Vector2(0.0, y_off), sym, sym_size, ThemePal.TEXT_PRIMARY)
	if sub != "":
		_draw_centered_text(font, center + Vector2(0.0, 7.5), sub, 7, accent.lightened(0.30))


func _draw() -> void:
	if not _cached_geometry_valid:
		_rebuild_geometry_cache()

	var accent := _cached_accent
	var flash_glow := clampf(_emit_flash, 0.0, 1.0)

	# 1. Soft drop shadow (cached polygon)
	draw_colored_polygon(_cached_shadow_poly, ThemePal.DROP_SHADOW)

	# 2. Selection / hover luminous halo (cached polygons)
	if selected:
		var pulse := 0.20 + 0.08 * sin(_anim_phase * 4.0)
		draw_colored_polygon(_cached_sel_halo_outer_poly, Color(accent.r, accent.g, accent.b, pulse))
		draw_colored_polygon(_cached_sel_halo_inner_poly, Color(0.93, 0.96, 1.0, 0.16))
	elif hovered:
		draw_colored_polygon(_cached_hov_halo_poly, Color(accent.r, accent.g, accent.b, 0.16))

	# 3. Beveled industrial drafting chassis (cached polygon + outline)
	var chassis_fill := ThemePal.CHASSIS_DARK.lerp(accent, flash_glow * 0.08) if flash_glow > 0.001 else ThemePal.CHASSIS_DARK
	var border_col := ThemePal.BORDER_SLATE
	var border_w := 1.1
	if selected:
		border_col = accent.lightened(0.45)
		border_w = 1.8
	elif hovered:
		border_col = accent.lerp(ThemePal.TEXT_PRIMARY, 0.25)
		border_w = 1.4
	elif flash_glow > 0.05:
		border_col = ThemePal.BORDER_SLATE.lerp(accent, flash_glow * 0.55)
	draw_colored_polygon(_cached_body_poly, chassis_fill)
	draw_polyline(_cached_body_outline, border_col, border_w, true)

	# Subtle top chamfer highlight
	draw_line(_cached_chamfer_a, _cached_chamfer_b, Color(1.0, 1.0, 1.0, 0.08), 1.0)

	# 4. Luminous top accent bar in category color
	var bar_col := accent.lightened(flash_glow * 0.30) if flash_glow > 0.001 else accent
	draw_line(_cached_bar_a, _cached_bar_b, Color(bar_col.r, bar_col.g, bar_col.b, 0.22), 3.2)
	draw_line(_cached_bar_a, _cached_bar_b, bar_col, 1.5)

	# 5. Inner recessed slate plate (cached polygon + outline)
	draw_colored_polygon(_cached_well_poly, ThemePal.RECESSED_WELL)
	draw_polyline(_cached_well_outline, Color(0.16, 0.24, 0.37, 0.85), 0.9, true)

	# 6. Four-corner brass registration ticks (batched single draw_multiline call)
	draw_multiline(_cached_brass_ticks, ThemePal.BRASS_TICK, 0.9)

	# Optional legacy texture underlay (only if explicitly provided)
	if _icon_tex != null:
		draw_texture_rect(_icon_tex, _cached_well_rect.grow(-1.0), false, Color(1.0, 1.0, 1.0, 0.25))

	var font: Font = get_cached_font()

	# 7. Subclass procedural mathematical artwork
	_draw_machine_interior(_cached_well_rect, accent, font)

	# 8. Crisp Port Sockets (precomputed polygons, chevrons, positions, and labels)
	for info in _cached_port_draw_info:
		var p_idx: int = info["port_idx"]
		var is_input: bool = info["is_input"]
		var buf: Array = input_buffers[p_idx] if is_input else output_buffers[p_idx]
		var has_items := not buf.is_empty()

		draw_colored_polygon(info["plate_poly"], ThemePal.SOCKET_WELL)
		draw_polyline(info["plate_outline"], info["border_active"] if has_items else info["border_idle"], 0.9, true)
		draw_colored_polygon(info["chev_tri"], info["active_col"] if has_items else info["port_col"])

		var disp_lbl: String = info["disp_label"]
		if disp_lbl != "" and font != null:
			_draw_centered_text(
				font,
				info["lbl_pos"],
				disp_lbl,
				info["fsize"],
				info["lbl_col_active"] if has_items else info["lbl_col_idle"],
				true
			)

	# 9. Soft glowing Status LED ring (top-right corner)
	var led_col := _get_status_color()
	var led_pos := _cached_led_pos
	var led_pulse := 1.0
	if status == Status.RUNNING:
		led_pulse = 0.68 + 0.32 * sin(_anim_phase * 3.6)
	elif status == Status.ERROR:
		led_pulse = 0.45 + 0.55 * sin(_anim_phase * 8.5)
	draw_circle(led_pos, 3.2, Color(led_col.r, led_col.g, led_col.b, 0.24 * led_pulse))
	draw_circle(led_pos, 2.0, ThemePal.SOCKET_WELL)
	draw_circle(led_pos, 1.4, led_col.lightened(0.18 * led_pulse))
	draw_circle(led_pos + Vector2(-0.4, -0.4), 0.45, Color(1.0, 1.0, 1.0, 0.72 * led_pulse))

	# 10. Selection corner brackets (batched single draw_multiline call)
	if selected:
		draw_multiline(_cached_select_brackets, ThemePal.TEXT_PRIMARY, 1.4)
