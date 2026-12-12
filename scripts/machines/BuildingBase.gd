extends Node2D
class_name BuildingBase

const TILE_SIZE: int = 16
const THROUGHPUT_WINDOW_TICKS: int = 40 # 2.0 seconds at 20 TPS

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

static var _texture_cache: Dictionary = {}


func _init() -> void:
	_in_ring.resize(THROUGHPUT_WINDOW_TICKS)
	_out_ring.resize(THROUGHPUT_WINDOW_TICKS)
	_in_ring.fill(0)
	_out_ring.fill(0)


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

	var eff_fp := get_effective_footprint()
	position = Vector2(origin_tile) * float(TILE_SIZE) + Vector2(eff_fp) * (float(TILE_SIZE) * 0.5)
	z_index = 5
	_on_setup()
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


func get_effective_footprint() -> Vector2i:
	if definition == null:
		return Vector2i(2, 2)
	return get_rotated_footprint(definition.footprint, rotation_steps)


func get_port_local_tile(port_idx: int) -> Vector2i:
	if definition == null or port_idx < 0 or port_idx >= definition.ports.size():
		return Vector2i.ZERO
	return rotate_tile(definition.ports[port_idx].local_tile, definition.footprint, rotation_steps)


func get_port_world_tile(port_idx: int) -> Vector2i:
	return origin_tile + get_port_local_tile(port_idx)


func get_port_world_facing(port_idx: int) -> Vector2i:
	if definition == null or port_idx < 0 or port_idx >= definition.ports.size():
		return Vector2i.RIGHT
	return rotate_dir(definition.ports[port_idx].facing, rotation_steps)


func get_port_adjacent_tile(port_idx: int) -> Vector2i:
	return get_port_world_tile(port_idx) + get_port_world_facing(port_idx)


func get_input_port_indices() -> Array[int]:
	var out: Array[int] = []
	if definition == null:
		return out
	for i in range(definition.ports.size()):
		if definition.ports[i].role == PortDef.Role.INPUT:
			out.append(i)
	return out


func get_output_port_indices() -> Array[int]:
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
	_update_throughput_window()
	_on_sim_tick(tick, efficiency)
	if _redraw_dirty:
		_redraw_dirty = false
		queue_redraw()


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
			return "Waiting Input"
		Status.BLOCKED:
			return "Output Full"
		Status.ERROR:
			return "Error"
		_:
			return "Idle"


func _get_category_color() -> Color:
	if definition == null:
		return Color(0.45, 0.55, 0.70)
	match definition.category:
		"Sources":
			return Color(0.18, 0.80, 0.56)
		"Operators":
			return Color(0.24, 0.68, 0.96)
		"Routing":
			return Color(0.95, 0.68, 0.22)
		"Formulas":
			return Color(0.72, 0.42, 0.98)
		"Utility":
			return Color(0.95, 0.85, 0.30)
		"Defense":
			return Color(0.92, 0.30, 0.34)
		_:
			return Color(0.55, 0.65, 0.80)


func _get_status_color() -> Color:
	match status:
		Status.RUNNING:
			return Color(0.25, 0.92, 0.45)
		Status.STARVED:
			return Color(0.96, 0.82, 0.25)
		Status.BLOCKED:
			return Color(0.98, 0.55, 0.20)
		Status.ERROR:
			return Color(0.96, 0.24, 0.28)
		_:
			return Color(0.48, 0.54, 0.62)


func _get_display_symbol() -> String:
	if definition == null:
		return "?"
	return definition.display_name.left(3).to_upper()


func _get_display_subtitle() -> String:
	return ""


func _draw() -> void:
	var fp := get_effective_footprint()
	var size_px := Vector2(fp) * float(TILE_SIZE)
	var half := size_px * 0.5
	var rect := Rect2(-half, size_px)
	var accent := _get_category_color()

	# Base chassis
	draw_rect(rect, Color(0.11, 0.13, 0.18, 0.96), true)
	draw_rect(rect.grow(-2.0), Color(0.15, 0.18, 0.24, 0.96), true)

	# Optional subtle texture underlay
	if _icon_tex != null:
		draw_texture_rect(_icon_tex, rect.grow(-3.0), false, Color(1.0, 1.0, 1.0, 0.32))

	# Outer frame
	var border_col := accent if not selected else Color(1.0, 1.0, 1.0)
	var border_w := 2.0 if selected else (1.5 if hovered else 1.2)
	draw_rect(rect.grow(-0.6), border_col, false, border_w)

	# Corner accent bars
	draw_line(rect.position + Vector2(2, 2), rect.position + Vector2(minf(10.0, size_px.x * 0.3), 2), accent, 2.0)

	# Status LED (top-right)
	var led_pos := Vector2(half.x - 5.0, -half.y + 5.0)
	draw_circle(led_pos, 2.5, _get_status_color())

	var font: Font = ThemeDB.fallback_font

	# Draw ports
	if definition != null:
		for i in range(definition.ports.size()):
			var p := definition.ports[i]
			var lt := get_port_local_tile(i)
			var facing := get_port_world_facing(i)
			var tile_center := -half + (Vector2(lt) + Vector2(0.5, 0.5)) * float(TILE_SIZE)
			var edge_pos := tile_center + Vector2(facing) * (float(TILE_SIZE) * 0.5 - 2.0)
			var port_col := Color(0.18, 0.86, 0.78) if p.role == PortDef.Role.INPUT else Color(0.98, 0.68, 0.20)

			# Arrow points INWARD for INPUT, OUTWARD for OUTPUT
			var arrow_dir := Vector2(-facing) if p.role == PortDef.Role.INPUT else Vector2(facing)
			var perp := Vector2(-arrow_dir.y, arrow_dir.x)
			var tip := edge_pos + arrow_dir * 3.0
			var base_center := edge_pos - arrow_dir * 2.5
			var tri := PackedVector2Array([
				tip,
				base_center + perp * 3.2,
				base_center - perp * 3.2,
			])
			draw_colored_polygon(tri, port_col)

			if p.label != "" and font != null:
				var lbl_pos := tile_center - Vector2(facing) * 1.5
				var fsize := 8
				var tsize := font.get_string_size(p.label, HORIZONTAL_ALIGNMENT_CENTER, -1, fsize)
				draw_string(font, lbl_pos + Vector2(-tsize.x * 0.5, tsize.y * 0.3), p.label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, port_col.lightened(0.25))

	# Center symbol & subtitle
	if font != null:
		var sym := _get_display_symbol()
		var sub := _get_display_subtitle()
		var sym_size := 12 if fp.x <= 2 else 14
		if sym.length() > 4:
			sym_size = 10
		var sym_dim := font.get_string_size(sym, HORIZONTAL_ALIGNMENT_CENTER, -1, sym_size)
		var y_offset := -2.0 if sub != "" else 4.0
		draw_string(font, Vector2(-sym_dim.x * 0.5, y_offset), sym, HORIZONTAL_ALIGNMENT_LEFT, -1, sym_size, Color(0.94, 0.96, 1.0))

		if sub != "":
			var sub_size := 8 if fp.x <= 2 else 9
			var sub_dim := font.get_string_size(sub, HORIZONTAL_ALIGNMENT_CENTER, -1, sub_size)
			draw_string(font, Vector2(-sub_dim.x * 0.5, 10.0), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, sub_size, accent.lightened(0.35))
