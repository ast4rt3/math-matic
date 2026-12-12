extends Resource
class_name PortDef

enum Role {
	INPUT = 0,
	OUTPUT = 1,
}

@export var port_id: StringName = &""
@export_enum("Input:0", "Output:1") var role: int = Role.INPUT
@export var local_tile: Vector2i = Vector2i.ZERO
@export var facing: Vector2i = Vector2i.RIGHT
@export var label: String = ""
@export var max_buffer: int = 4


static func make(
	p_id: StringName,
	p_role: int,
	p_local_tile: Vector2i,
	p_facing: Vector2i,
	p_label: String = "",
	p_max_buffer: int = 4
) -> PortDef:
	var p := PortDef.new()
	p.port_id = p_id
	p.role = p_role
	p.local_tile = p_local_tile
	p.facing = p_facing
	p.label = p_label
	p.max_buffer = p_max_buffer
	return p
