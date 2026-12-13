extends Node2D
class_name BuildingSystem

const VISUAL_REDRAW_INTERVAL: float = 0.05 # 20 Hz ambient visual cadence

@export var grid_system: GridSystem
@export var wire_system: Node2D

var economy_manager: EconomyManager = null
var research_manager: ResearchManager = null
var field_guide: Node = null
var defense_mode_enabled: bool = false
var current_sim_speed: float = 1.0

var next_building_id: int = 1
var buildings_by_id: Dictionary = {} # int -> BuildingBase

# Performance caches (maintained on place/remove/clear/recompile)
var _sorted_buildings: Array[BuildingBase] = []
var _core_building: CoreBuilding = null
var _port_accept_cache: Dictionary = {} # (bid << 8) | port_idx -> bool
var _direct_output_links: Dictionary = {} # (src_bid << 8) | src_port_idx -> [target: BuildingBase, t_pidx: int]
var _compute_totals_dirty: bool = true
var _cached_compute_draw: float = 0.0
var _cached_compute_bonus: float = 0.0
var _visual_redraw_accum: float = 0.0


func _ready() -> void:
	BuildingBase.set_cached_nerdy_mode(BuildingBase.ThemePal.is_nerdy_mode(self))
	var events := _get_events()
	if events != null and events.has_signal("nerdy_mode_changed"):
		if not events.nerdy_mode_changed.is_connected(_on_nerdy_mode_changed):
			events.nerdy_mode_changed.connect(_on_nerdy_mode_changed)


func _on_nerdy_mode_changed(enabled: bool) -> void:
	BuildingBase.set_cached_nerdy_mode(enabled)
	for b in _sorted_buildings:
		if is_instance_valid(b):
			b.on_nerdy_mode_changed()


func update_visuals(delta: float, view_rect: Rect2 = Rect2()) -> void:
	_visual_redraw_accum += delta
	if _visual_redraw_accum < VISUAL_REDRAW_INTERVAL:
		return
	var step_dt := minf(_visual_redraw_accum, 0.25)
	_visual_redraw_accum = fmod(_visual_redraw_accum, VISUAL_REDRAW_INTERVAL)

	var use_cull := view_rect.size.x > 0.0 and view_rect.size.y > 0.0
	var cull_rect := view_rect.grow(32.0) if use_cull else Rect2()

	for b in _sorted_buildings:
		if not is_instance_valid(b):
			continue
		if use_cull and not b.selected and not b.hovered and not cull_rect.intersects(b.world_rect):
			continue
		b.step_visual(step_dt)


func invalidate_compute_cache() -> void:
	_compute_totals_dirty = true


func _recompute_compute_totals() -> void:
	var draw_total := 0.0
	var bonus_total := 0.0
	for b in _sorted_buildings:
		if is_instance_valid(b):
			draw_total += b.get_compute_draw()
			bonus_total += b.get_compute_bonus()
	_cached_compute_draw = draw_total
	_cached_compute_bonus = bonus_total
	_compute_totals_dirty = false


func _insert_sorted_building(b: BuildingBase) -> void:
	var bid := b.building_id
	var n := _sorted_buildings.size()
	if n == 0 or _sorted_buildings[n - 1].building_id < bid:
		_sorted_buildings.append(b)
		return
	# Binary search insertion by building_id
	var lo := 0
	var hi := n
	while lo < hi:
		var mid := (lo + hi) >> 1
		if _sorted_buildings[mid].building_id < bid:
			lo = mid + 1
		else:
			hi = mid
	_sorted_buildings.insert(lo, b)


func _remove_sorted_building(b: BuildingBase, bid: int) -> void:
	var idx := _sorted_buildings.find(b)
	if idx >= 0:
		_sorted_buildings.remove_at(idx)
		return
	for i in range(_sorted_buildings.size() - 1, -1, -1):
		if not is_instance_valid(_sorted_buildings[i]) or _sorted_buildings[i].building_id == bid:
			_sorted_buildings.remove_at(i)


func _register_direct_links_for(b: BuildingBase) -> void:
	if grid_system == null or b == null:
		return
	var bid := b.building_id
	var bid_shift := bid << 8

	# 1. Outgoing direct links from b's OUTPUT ports to adjacent neighbor INPUT ports
	for out_pidx in b.get_output_port_indices():
		var adj_tile := b.get_port_adjacent_tile(out_pidx)
		var push_dir := b.get_port_world_facing(out_pidx)
		var target_bid := grid_system.get_building_id_at(adj_tile)
		if target_bid == -1 or target_bid == bid:
			continue
		var target: BuildingBase = buildings_by_id.get(target_bid, null) as BuildingBase
		if target == null or not is_instance_valid(target):
			continue
		for t_pidx in target.get_input_port_indices():
			if target.get_port_world_tile(t_pidx) != adj_tile:
				continue
			var t_facing := target.get_port_world_facing(t_pidx)
			if t_facing == Vector2i.ZERO or t_facing == -push_dir:
				_direct_output_links[bid_shift | out_pidx] = [target, t_pidx]
				break

	# 2. Incoming direct links from adjacent neighbors' OUTPUT ports into b's INPUT ports
	for in_pidx in b.get_input_port_indices():
		var in_tile := b.get_port_world_tile(in_pidx)
		var in_facing := b.get_port_world_facing(in_pidx)
		var check_dirs: Array[Vector2i]
		if in_facing == Vector2i.ZERO:
			check_dirs = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
		else:
			check_dirs = [in_facing]
		for d in check_dirs:
			var neighbor_tile := in_tile + d
			var n_bid := grid_system.get_building_id_at(neighbor_tile)
			if n_bid == -1 or n_bid == bid:
				continue
			var neighbor: BuildingBase = buildings_by_id.get(n_bid, null) as BuildingBase
			if neighbor == null or not is_instance_valid(neighbor):
				continue
			var n_shift := n_bid << 8
			for n_out_pidx in neighbor.get_output_port_indices():
				if neighbor.get_port_adjacent_tile(n_out_pidx) != in_tile:
					continue
				var n_push_dir := neighbor.get_port_world_facing(n_out_pidx)
				if in_facing == Vector2i.ZERO or in_facing == -n_push_dir:
					_direct_output_links[n_shift | n_out_pidx] = [b, in_pidx]


func _unregister_direct_links_for(b: BuildingBase, bid: int) -> void:
	var bid_shift := bid << 8
	if b != null and is_instance_valid(b):
		for out_pidx in b.get_output_port_indices():
			_direct_output_links.erase(bid_shift | out_pidx)
	# Remove any incoming links targeting this building (or stale entries)
	var keys := _direct_output_links.keys()
	for k in keys:
		if (int(k) >> 8) == bid:
			_direct_output_links.erase(k)
			continue
		var link: Array = _direct_output_links[k]
		var tgt: BuildingBase = link[0] as BuildingBase
		if tgt == b or not is_instance_valid(tgt) or tgt.building_id == bid:
			_direct_output_links.erase(k)


func _clear_port_accept_cache_for(b: BuildingBase, bid: int) -> void:
	var bid_shift := bid << 8
	if b != null and is_instance_valid(b):
		for port_idx in b.get_input_port_indices():
			_port_accept_cache.erase(bid_shift | port_idx)
	else:
		var keys := _port_accept_cache.keys()
		for k in keys:
			if (int(k) >> 8) == bid:
				_port_accept_cache.erase(k)


func set_managers(p_economy: EconomyManager, p_research: ResearchManager) -> void:
	economy_manager = p_economy
	research_manager = p_research
	for b in buildings_by_id.values():
		if not is_instance_valid(b):
			continue
		if b is CoreBuilding:
			b.economy_manager = economy_manager
			b.research_manager = research_manager
		elif b is FormulaMachine:
			b.research_manager = research_manager


func set_defense_mode(enabled: bool) -> void:
	defense_mode_enabled = enabled
	for b in buildings_by_id.values():
		if is_instance_valid(b) and b is TurretMachine:
			b.set_defense_mode(enabled)


func set_sim_speed(speed: float) -> void:
	current_sim_speed = maxf(0.0, speed)
	for b in buildings_by_id.values():
		if is_instance_valid(b) and b is TurretMachine:
			b.sim_speed = current_sim_speed


func place_building(
	def: BuildingDefinition,
	origin_tile: Vector2i,
	rot_steps: int = 0,
	forced_id: int = -1
) -> BuildingBase:
	if def == null:
		return null

	var eff_rot := posmod(rot_steps, 4) if def.rotatable else 0
	var eff_fp := BuildingBase.get_rotated_footprint(def.footprint, eff_rot)
	if grid_system != null and not grid_system.can_place(origin_tile, eff_fp):
		return null

	var bid: int
	if forced_id > 0:
		bid = forced_id
		next_building_id = maxi(next_building_id, forced_id + 1)
	else:
		bid = next_building_id
		next_building_id += 1

	var b := _instantiate_machine(def)
	b.name = "%s_%d" % [String(def.id), bid]

	# Wire manager references before setup so FormulaMachine / CoreBuilding have them immediately
	if b is CoreBuilding:
		b.economy_manager = economy_manager
		b.research_manager = research_manager
	elif b is FormulaMachine:
		b.research_manager = research_manager
	elif b is TurretMachine:
		b.defense_mode_enabled = defense_mode_enabled
		b.sim_speed = current_sim_speed

	b.setup(bid, def, origin_tile, eff_rot)
	add_child(b)
	buildings_by_id[bid] = b
	_insert_sorted_building(b)
	if b is CoreBuilding:
		_core_building = b as CoreBuilding
	_compute_totals_dirty = true

	if grid_system != null:
		grid_system.register_building(bid, b, def.id, origin_tile, eff_fp)

	_register_direct_links_for(b)

	if wire_system != null and wire_system.has_method("register_input_port"):
		var has_set_accept := wire_system.has_method("set_port_can_accept")
		var bid_shift := bid << 8
		for port_idx in b.get_input_port_indices():
			var w_tile := b.get_port_world_tile(port_idx)
			var w_facing := b.get_port_world_facing(port_idx)
			wire_system.register_input_port(w_tile, bid, port_idx, w_facing)
			var can_acc := b.can_accept_at_port(port_idx)
			if has_set_accept:
				wire_system.set_port_can_accept(bid, port_idx, can_acc)
				_port_accept_cache[bid_shift | port_idx] = can_acc

	var events := _get_events()
	if events != null:
		events.building_placed.emit(bid, def.id, origin_tile)

	return b


func _instantiate_machine(def: BuildingDefinition) -> BuildingBase:
	match def.machine_kind:
		&"core":
			return CoreBuilding.new()
		&"source":
			return SourceMachine.new()
		&"operator":
			return OperatorMachine.new()
		&"routing":
			return RoutingMachine.new()
		&"formula":
			return FormulaMachine.new()
		&"compute_gen":
			return ComputeGenerator.new()
		&"turret":
			return TurretMachine.new()
		&"stream":
			return StreamMachine.new()
		&"blender":
			return MatrixBlenderMachine.new()
		_:
			return BuildingBase.new()


func remove_building(building_id: int) -> bool:
	if not buildings_by_id.has(building_id):
		return false
	var b: BuildingBase = buildings_by_id[building_id] as BuildingBase
	if b != null and is_instance_valid(b) and b.definition != null and b.definition.id == &"core":
		return false

	var def_id: StringName = b.definition.id if (b != null and is_instance_valid(b) and b.definition != null) else &""

	_unregister_direct_links_for(b, building_id)
	_clear_port_accept_cache_for(b, building_id)

	if wire_system != null and wire_system.has_method("unregister_building_ports"):
		wire_system.unregister_building_ports(building_id)
	if grid_system != null:
		grid_system.unregister_building(building_id)

	buildings_by_id.erase(building_id)
	_remove_sorted_building(b, building_id)
	if b == _core_building:
		_core_building = null
	_compute_totals_dirty = true
	if b != null and is_instance_valid(b):
		b.queue_free()

	var events := _get_events()
	if events != null:
		events.building_removed.emit(building_id, def_id)

	return true


func tick_buildings(tick: int, compute_efficiency: float = 1.0) -> void:
	var has_ws := wire_system != null
	# 1. Drain pending deliveries from FastWireSystem into building input ports
	if has_ws and wire_system.has_method("drain_deliveries"):
		var deliveries: Array = wire_system.drain_deliveries()
		for entry in deliveries:
			if not (entry is Array) or entry.size() < 8:
				continue
			var bid: int = int(entry[0])
			var port_idx: int = int(entry[1])
			var b: BuildingBase = buildings_by_id.get(bid, null) as BuildingBase
			if b == null or not is_instance_valid(b):
				continue
			var mv := MathValue.from_wire_tuple(
				int(entry[2]),
				int(entry[3]),
				int(entry[4]),
				float(entry[5]),
				int(entry[6]),
				int(entry[7])
			)
			b.receive_at_port(port_idx, mv)

	# 2. Tick all buildings in deterministic ID order (using pre-sorted array, zero allocations)
	for b in _sorted_buildings:
		if not is_instance_valid(b):
			continue
		b.sim_tick(tick, compute_efficiency)

	# 3. Push ready items from OUTPUT ports to cached direct neighbor or adjacent wire
	var ws_has_wire := has_ws and wire_system.has_method("has_wire")
	var ws_get_type := has_ws and wire_system.has_method("get_wire_type")
	var ws_accept := has_ws and wire_system.has_method("accept_math_item")
	for b in _sorted_buildings:
		if not is_instance_valid(b):
			continue
		var out_ports := b.get_output_port_indices()
		if out_ports.is_empty():
			continue
		var bid_shift := b.building_id << 8
		for port_idx in out_ports:
			if not b.has_output_at_port(port_idx):
				continue
			var mv: MathValue = b.peek_output_at_port(port_idx) as MathValue
			if mv == null:
				continue

			# Fast O(1) cached direct butt-to-butt building handoff
			var direct_link: Variant = _direct_output_links.get(bid_shift | port_idx, null)
			if direct_link != null:
				var target: BuildingBase = direct_link[0] as BuildingBase
				var t_pidx: int = int(direct_link[1])
				if target != null and is_instance_valid(target):
					if target.can_accept_at_port(t_pidx):
						b.pop_output_at_port(port_idx)
						_record_machine_field_guide(b, port_idx, mv)
						target.receive_at_port(t_pidx, mv)
					continue

			if ws_has_wire:
				var adj_tile := b.get_port_adjacent_tile(port_idx)
				if wire_system.has_wire(adj_tile):
					# Do not push backward into a classic wire whose direction points back into this building
					if ws_get_type and wire_system.get_wire_type(adj_tile) == "wire":
						var wdir: Vector2i = wire_system.get_wire_dir(adj_tile)
						if grid_system != null and grid_system.get_building_id_at(adj_tile + wdir) == b.building_id:
							continue
					if ws_accept:
						var push_dir := b.get_port_world_facing(port_idx)
						var accepted: bool = wire_system.accept_math_item(
							adj_tile,
							push_dir,
							mv.kind,
							mv.num,
							mv.den,
							mv.fval,
							mv.error_code,
							mv.complexity
						)
						if accepted:
							b.pop_output_at_port(port_idx)
							_record_machine_field_guide(b, port_idx, mv)

	# 4. Sync backpressure ONLY for INPUT ports whose can_accept state actually changed
	if has_ws and wire_system.has_method("set_port_can_accept"):
		for b in _sorted_buildings:
			if not is_instance_valid(b):
				continue
			var in_ports := b.get_input_port_indices()
			if in_ports.is_empty():
				continue
			var bid := b.building_id
			var bid_shift := bid << 8
			for port_idx in in_ports:
				var can_acc := b.can_accept_at_port(port_idx)
				var key := bid_shift | port_idx
				if not _port_accept_cache.has(key) or _port_accept_cache[key] != can_acc:
					_port_accept_cache[key] = can_acc
					wire_system.set_port_can_accept(bid, port_idx, can_acc)


func _try_direct_building_handoff(
	src: BuildingBase,
	src_port_idx: int,
	adj_tile: Vector2i,
	push_dir: Vector2i,
	mv: MathValue
) -> bool:
	if grid_system == null:
		return false
	var target_bid := grid_system.get_building_id_at(adj_tile)
	if target_bid == -1 or target_bid == src.building_id:
		return false
	var target: BuildingBase = buildings_by_id.get(target_bid, null) as BuildingBase
	if target == null or not is_instance_valid(target):
		return false
	for t_pidx in target.get_input_port_indices():
		if target.get_port_world_tile(t_pidx) != adj_tile:
			continue
		var t_facing := target.get_port_world_facing(t_pidx)
		if t_facing == Vector2i.ZERO or t_facing == -push_dir:
			if target.can_accept_at_port(t_pidx):
				src.pop_output_at_port(src_port_idx)
				_record_machine_field_guide(src, src_port_idx, mv)
				target.receive_at_port(t_pidx, mv)
				return true
			return false
	return false


func get_building(building_id: int) -> BuildingBase:
	var b: Variant = buildings_by_id.get(building_id, null)
	if b != null and is_instance_valid(b):
		return b as BuildingBase
	return null


func get_building_at_tile(tile: Vector2i) -> BuildingBase:
	if grid_system == null:
		return null
	var bid := grid_system.get_building_id_at(tile)
	if bid == -1:
		return null
	return get_building(bid)


func get_core_building() -> CoreBuilding:
	if _core_building != null and is_instance_valid(_core_building):
		return _core_building
	for b in _sorted_buildings:
		if is_instance_valid(b) and b is CoreBuilding:
			_core_building = b as CoreBuilding
			return _core_building
	return null


func get_all_buildings() -> Array[BuildingBase]:
	var out: Array[BuildingBase] = []
	for b in _sorted_buildings:
		if is_instance_valid(b):
			out.append(b)
	return out


func get_total_compute_draw() -> float:
	if _compute_totals_dirty:
		_recompute_compute_totals()
	return _cached_compute_draw


func get_total_compute_bonus() -> float:
	if _compute_totals_dirty:
		_recompute_compute_totals()
	return _cached_compute_bonus


func serialize_buildings() -> Array:
	var out: Array = []
	for b in _sorted_buildings:
		if not is_instance_valid(b) or b.definition == null:
			continue
		out.append({
			"id": b.building_id,
			"def": String(b.definition.id),
			"tile": [b.origin_tile.x, b.origin_tile.y],
			"rot": b.rotation_steps,
			"state": b.serialize_state(),
		})
	return out


func deserialize_buildings(data: Array, catalog_lookup: Dictionary = {}) -> void:
	clear()

	var lookup := catalog_lookup
	if lookup.is_empty():
		lookup = {}
		for d in BuildingDefinition.build_default_catalog():
			lookup[String(d.id)] = d
			lookup[d.id] = d

	for entry in data:
		if not (entry is Dictionary):
			continue
		var def_key := String(entry.get("def", ""))
		var def: BuildingDefinition = lookup.get(def_key, lookup.get(StringName(def_key), null)) as BuildingDefinition
		if def == null:
			continue
		var tile_arr: Array = entry.get("tile", [0, 0])
		var origin := Vector2i(int(tile_arr[0]), int(tile_arr[1])) if tile_arr.size() >= 2 else Vector2i.ZERO
		var rot := int(entry.get("rot", 0))
		var forced_id := int(entry.get("id", -1))

		var b := place_building(def, origin, rot, forced_id)
		if b != null:
			var st: Variant = entry.get("state", {})
			if st is Dictionary:
				b.deserialize_state(st)
	_compute_totals_dirty = true


func clear() -> void:
	var ids := buildings_by_id.keys()
	for bid in ids:
		var b: BuildingBase = buildings_by_id[bid] as BuildingBase
		if wire_system != null and wire_system.has_method("unregister_building_ports"):
			wire_system.unregister_building_ports(bid)
		if grid_system != null:
			grid_system.unregister_building(bid)
		if b != null and is_instance_valid(b):
			b.queue_free()
	buildings_by_id.clear()
	_sorted_buildings.clear()
	_core_building = null
	_port_accept_cache.clear()
	_direct_output_links.clear()
	_cached_compute_draw = 0.0
	_cached_compute_bonus = 0.0
	_compute_totals_dirty = false
	next_building_id = 1


func _record_machine_field_guide(b: BuildingBase, port_idx: int, mv: MathValue) -> void:
	if field_guide == null or not is_instance_valid(field_guide) or not field_guide.has_method("record_event"):
		return
	if mv == null:
		return
	if mv.is_error():
		field_guide.record_event(&"aha_fizzle", 1)
		return

	if b is OperatorMachine:
		var om := b as OperatorMachine
		match om.op:
			"ADD":
				field_guide.record_event(&"aha_addition", 1)
			"MUL":
				field_guide.record_event(&"aha_multiplication", 1)
			"SUB", "NEG":
				if mv.to_float() < 0.0 or om.op == "NEG":
					field_guide.record_event(&"aha_negatives", 1)
			"DIV":
				if om.div_mode == "divmod":
					var out_ports := b.get_output_port_indices()
					if out_ports.size() >= 2 and port_idx == out_ports[1]:
						field_guide.record_event(&"aha_modulo", 1)
				elif mv.is_rational():
					field_guide.record_event(&"aha_fractions", 1)
			"MOD":
				field_guide.record_event(&"aha_modulo", 1)
	elif b is SourceMachine:
		var sm := b as SourceMachine
		if sm.mode == "sequence":
			if sm.sequence_type == "primes":
				field_guide.record_event(&"aha_primes", 1)
			elif sm.sequence_type == "fibonacci":
				field_guide.record_event(&"aha_fibonacci", 1)
	elif b is FormulaMachine:
		field_guide.record_event(&"aha_algebra", 1)
	elif b is StreamMachine:
		var stm := b as StreamMachine
		if stm.stream_mode == "delta":
			field_guide.record_event(&"aha_derivative", 1)
		elif stm.stream_mode == "integral":
			field_guide.record_event(&"aha_integral", 1)
	elif b is MatrixBlenderMachine:
		var mbm := b as MatrixBlenderMachine
		if mbm.blender_mode == MatrixBlenderMachine.MODE_MATRIX:
			var out_ports := b.get_output_port_indices()
			if not out_ports.is_empty() and port_idx == out_ports[0]:
				field_guide.record_event(&"aha_matrix", 1)
		elif mbm.blender_mode == MatrixBlenderMachine.MODE_MODPOW:
			field_guide.record_event(&"aha_modulo", 1)


func _get_events() -> Node:
	if is_inside_tree():
		return get_node_or_null("/root/GameEvents")
	return null
