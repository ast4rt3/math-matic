extends Node
class_name GridSystem

const TILE_SIZE: int = 16

var wire_system: Node = null

var tile_min: Vector2i = Vector2i(-128, -128)
var tile_max: Vector2i = Vector2i(128, 128)

var limit_left: float = -2048.0
var limit_top: float = -2048.0
var limit_right: float = 2048.0
var limit_bottom: float = 2048.0

var tile_to_building: Dictionary = {} # Vector2i -> int (building_id)
var buildings_by_id: Dictionary = {} # int -> {node, def_id, origin_tile, footprint}


func setup_bounds(world_rect: Rect2) -> void:
	tile_min = Vector2i(
		int(ceil(world_rect.position.x / float(TILE_SIZE))),
		int(ceil(world_rect.position.y / float(TILE_SIZE)))
	)
	tile_max = Vector2i(
		int(floor((world_rect.position.x + world_rect.size.x) / float(TILE_SIZE))),
		int(floor((world_rect.position.y + world_rect.size.y) / float(TILE_SIZE)))
	)
	limit_left = float(tile_min.x * TILE_SIZE)
	limit_top = float(tile_min.y * TILE_SIZE)
	limit_right = float(tile_max.x * TILE_SIZE)
	limit_bottom = float(tile_max.y * TILE_SIZE)


func pos_to_tile(world_pos: Vector2) -> Vector2i:
	return Vector2i(
		int(floor(world_pos.x / float(TILE_SIZE))),
		int(floor(world_pos.y / float(TILE_SIZE)))
	)


func tile_to_world_center(tile: Vector2i) -> Vector2:
	return Vector2(
		(float(tile.x) + 0.5) * float(TILE_SIZE),
		(float(tile.y) + 0.5) * float(TILE_SIZE)
	)


func footprint_to_world_center(origin_tile: Vector2i, footprint: Vector2i) -> Vector2:
	return Vector2(origin_tile) * float(TILE_SIZE) + Vector2(footprint) * (float(TILE_SIZE) * 0.5)


func world_to_origin_tile(world_pos: Vector2, footprint: Vector2i) -> Vector2i:
	var half_size := Vector2(footprint) * (float(TILE_SIZE) * 0.5)
	var origin_f := (world_pos - half_size) / float(TILE_SIZE)
	return Vector2i(int(round(origin_f.x)), int(round(origin_f.y)))


func is_tile_in_bounds(tile: Vector2i) -> bool:
	return (
		tile.x >= tile_min.x
		and tile.y >= tile_min.y
		and tile.x < tile_max.x
		and tile.y < tile_max.y
	)


func is_rect_in_bounds(origin_tile: Vector2i, footprint: Vector2i) -> bool:
	if footprint.x <= 0 or footprint.y <= 0:
		return false
	return (
		origin_tile.x >= tile_min.x
		and origin_tile.y >= tile_min.y
		and (origin_tile.x + footprint.x) <= tile_max.x
		and (origin_tile.y + footprint.y) <= tile_max.y
	)


func can_place(origin_tile: Vector2i, footprint: Vector2i) -> bool:
	if not is_rect_in_bounds(origin_tile, footprint):
		return false
	for x in range(footprint.x):
		for y in range(footprint.y):
			var tile := origin_tile + Vector2i(x, y)
			if tile_to_building.has(tile):
				return false
	return true


func register_building(
	building_id: int,
	node: Node,
	def_id: StringName,
	origin_tile: Vector2i,
	footprint: Vector2i
) -> void:
	if buildings_by_id.has(building_id):
		unregister_building(building_id)

	buildings_by_id[building_id] = {
		"node": node,
		"def_id": def_id,
		"origin_tile": origin_tile,
		"footprint": footprint,
	}

	var removed_any_wire := false
	for x in range(footprint.x):
		for y in range(footprint.y):
			var tile := origin_tile + Vector2i(x, y)
			tile_to_building[tile] = building_id
			if wire_system != null and wire_system.has_method("has_wire") and wire_system.has_wire(tile):
				wire_system.remove_wire(tile)
				removed_any_wire = true

	if removed_any_wire and wire_system != null and wire_system.has_method("queue_redraw"):
		wire_system.queue_redraw()


func unregister_building(building_id: int) -> void:
	if not buildings_by_id.has(building_id):
		return
	var rec: Dictionary = buildings_by_id[building_id]
	var origin: Vector2i = rec["origin_tile"]
	var fp: Vector2i = rec["footprint"]
	for x in range(fp.x):
		for y in range(fp.y):
			var tile := origin + Vector2i(x, y)
			if tile_to_building.get(tile, -1) == building_id:
				tile_to_building.erase(tile)
	buildings_by_id.erase(building_id)


func get_building_id_at(tile: Vector2i) -> int:
	return int(tile_to_building.get(tile, -1))


func get_building_at(tile: Vector2i) -> Node:
	var bid := get_building_id_at(tile)
	if bid == -1:
		return null
	var rec: Dictionary = buildings_by_id.get(bid, {})
	if rec.is_empty():
		return null
	var node: Variant = rec.get("node", null)
	if node != null and is_instance_valid(node):
		return node as Node
	return null


func get_building_record(building_id: int) -> Dictionary:
	return buildings_by_id.get(building_id, {})


func clear() -> void:
	tile_to_building.clear()
	buildings_by_id.clear()
