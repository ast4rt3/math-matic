class_name FormulaRecipe
extends Resource

@export var id: StringName = &""
@export var title: String = ""
@export var expression: String = ""
@export var description: String = ""
@export var required_tier: int = 1


static func create(
	p_id: StringName,
	p_title: String,
	p_expression: String,
	p_description: String = "",
	p_required_tier: int = 1
) -> FormulaRecipe:
	var r := FormulaRecipe.new()
	r.id = p_id
	r.title = p_title
	r.expression = p_expression
	r.description = p_description
	r.required_tier = p_required_tier
	return r
