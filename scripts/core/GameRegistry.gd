extends Node
## Autoload registry indexing building definitions, tech nodes, and preset formula recipes
## from `res://data/*/*.tres` with resilient built-in fallbacks for both editor and exported PCK.
## Do not declare a `class_name` here so it does not collide with the `GameRegistry` autoload singleton.

const _TechNode := preload("res://scripts/research/TechNode.gd")
const _ResearchManager := preload("res://scripts/research/ResearchManager.gd")

const BUILDINGS_DIR := "res://data/buildings"
const TECH_DIR := "res://data/tech"
const RECIPES_DIR := "res://data/recipes"

var buildings: Dictionary = {} # StringName -> Resource (BuildingDefinition)
var building_order: Array[StringName] = []
var techs: Dictionary = {} # StringName -> TechNode
var tech_order: Array[StringName] = []
var recipes: Dictionary = {} # StringName -> Resource (FormulaRecipe) or Dictionary fallback
var recipe_order: Array[StringName] = []

var _loaded: bool = false


func _ready() -> void:
	ensure_loaded()


func ensure_loaded() -> void:
	if not _loaded:
		reload_all()


func reload_all() -> void:
	_load_buildings()
	_load_techs()
	_load_recipes()
	_loaded = true


func get_building(id: StringName):
	ensure_loaded()
	return buildings.get(id, null)


func get_all_buildings() -> Array:
	ensure_loaded()
	var result: Array = []
	for id in building_order:
		var b = buildings.get(id, null)
		if b != null:
			result.append(b)
	return result


func get_buildings_by_category(category: String) -> Array:
	ensure_loaded()
	var result: Array = []
	for id in building_order:
		var b = buildings.get(id, null)
		if b != null and str(b.get("category")) == category:
			result.append(b)
	return result


func get_tech(id: StringName) -> _TechNode:
	ensure_loaded()
	return techs.get(id, null)


func get_all_techs() -> Array[_TechNode]:
	ensure_loaded()
	var result: Array[_TechNode] = []
	for id in tech_order:
		var t: _TechNode = techs.get(id, null)
		if t != null:
			result.append(t)
	return result


func get_recipe(id: StringName):
	ensure_loaded()
	return recipes.get(id, null)


func get_all_recipes() -> Array:
	ensure_loaded()
	var result: Array = []
	for id in recipe_order:
		var r = recipes.get(id, null)
		if r != null:
			result.append(r)
	return result


func _load_buildings() -> void:
	buildings.clear()
	building_order.clear()

	var loaded_res: Array[Resource] = _scan_resources(BUILDINGS_DIR)
	for res in loaded_res:
		var raw_id = res.get("id")
		if raw_id == null:
			continue
		var id := StringName(str(raw_id))
		if id == &"":
			continue
		if not buildings.has(id):
			building_order.append(id)
		buildings[id] = res

	if buildings.is_empty():
		var fallback := _try_build_default_buildings()
		for b in fallback:
			if b == null:
				continue
			var raw_id = b.get("id")
			if raw_id == null:
				continue
			var id := StringName(str(raw_id))
			if id == &"":
				continue
			if not buildings.has(id):
				building_order.append(id)
			buildings[id] = b


func _load_techs() -> void:
	techs.clear()
	tech_order.clear()

	var loaded_res: Array[Resource] = _scan_resources(TECH_DIR)
	for res in loaded_res:
		if res is _TechNode and res.id != &"":
			if not techs.has(res.id):
				tech_order.append(res.id)
			techs[res.id] = res

	if techs.is_empty():
		for t in _ResearchManager.build_default_tech_tree():
			if t != null and t.id != &"":
				if not techs.has(t.id):
					tech_order.append(t.id)
				techs[t.id] = t


func _load_recipes() -> void:
	recipes.clear()
	recipe_order.clear()

	var loaded_res: Array[Resource] = _scan_resources(RECIPES_DIR)
	for res in loaded_res:
		var raw_id = res.get("id")
		if raw_id == null:
			continue
		var id := StringName(str(raw_id))
		if id == &"":
			continue
		if not recipes.has(id):
			recipe_order.append(id)
		recipes[id] = res

	if recipes.is_empty():
		for r in _build_default_recipes():
			var id: StringName = StringName(str(r.get("id")))
			if id == &"":
				continue
			if not recipes.has(id):
				recipe_order.append(id)
			recipes[id] = r


func _scan_resources(dir_path: String) -> Array[Resource]:
	var results: Array[Resource] = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return results

	var seen_paths: Dictionary = {}
	var file_paths: Array[String] = []

	dir.list_dir_begin()
	var file_name: String = dir.get_next()
	while file_name != "":
		if not dir.current_is_dir():
			var normalized: String = file_name
			# Exported PCKs may append `.remap` to resource files.
			if normalized.ends_with(".remap"):
				normalized = normalized.trim_suffix(".remap")
			if normalized.ends_with(".tres") or normalized.ends_with(".res"):
				var full_path: String = dir_path.path_join(normalized)
				if not seen_paths.has(full_path):
					seen_paths[full_path] = true
					file_paths.append(full_path)
		file_name = dir.get_next()
	dir.list_dir_end()

	file_paths.sort()
	for full_path in file_paths:
		var res := ResourceLoader.load(full_path)
		if res != null:
			results.append(res)
	return results


func _try_build_default_buildings() -> Array:
	const DEF_PATH := "res://scripts/machines/BuildingDefinition.gd"
	if not ResourceLoader.exists(DEF_PATH):
		return []
	var def_script = ResourceLoader.load(DEF_PATH)
	if def_script == null:
		return []
	for method_name in ["build_default_catalog", "build_default_definitions", "create_default_catalog"]:
		if def_script.has_method(method_name):
			var arr = def_script.call(method_name)
			if arr is Array:
				return arr
	return []


func _build_default_recipes() -> Array:
	var specs: Array[Dictionary] = [
		{
			"id": &"linear",
			"title": "Double & Add 3",
			"expression": "2*a + 3",
			"description": "Doubles Belt A and adds 3: 2*a + 3.",
			"required_tier": 1,
		},
		{
			"id": &"pythagorean",
			"title": "Corner Distance",
			"expression": "sqrt(a^2 + b^2)",
			"description": "Finds the diagonal reach across sides a and b: sqrt(a^2 + b^2).",
			"required_tier": 2,
		},
		{
			"id": &"average",
			"title": "Exact Halfway",
			"expression": "(a + b) / 2",
			"description": "Finds the exact middle between Belt A and Belt B: (a + b) / 2.",
			"required_tier": 1,
		},
		{
			"id": &"diff_squares",
			"title": "Square Difference",
			"expression": "a^2 - b^2",
			"description": "Squares Belt A and takes away Belt B squared: a^2 - b^2.",
			"required_tier": 2,
		},
		{
			"id": &"quadratic",
			"title": "Clean Square",
			"expression": "a^2 + 2*a + 1",
			"description": "Builds the neat next square up from Belt A: (a + 1)^2.",
			"required_tier": 2,
		},
		{
			"id": &"harmonic",
			"title": "Balanced Blend",
			"expression": "2*a*b / (a + b)",
			"description": "Blends two speeds or rates evenly: 2*a*b / (a + b).",
			"required_tier": 2,
		},
		{
			"id": &"clamp_positive",
			"title": "Keep Positive",
			"expression": "if(a > 0, a, 0)",
			"description": "Passes positive numbers through and turns anything below zero into 0.",
			"required_tier": 3,
		},
		{
			"id": &"modular_hash",
			"title": "Clock Wrap Mix",
			"expression": "(a * 7 + b) % 13",
			"description": "Mixes Belts A and B and wraps the leftover around a 13-step wheel.",
			"required_tier": 1,
		},
		{
			"id": &"golden_ratio",
			"title": "Golden Step",
			"expression": "(1 + sqrt(5)) / 2",
			"description": "Crafts nature's favorite spiral ratio (~1.618) from simple numbers.",
			"required_tier": 2,
		},
		{
			"id": &"circle_area",
			"title": "Circle Size",
			"expression": "pi * a^2",
			"description": "Finds the size inside a circle of radius a using pi * a^2.",
			"required_tier": 3,
		},
	]

	const RECIPE_SCRIPT_PATH := "res://scripts/math/FormulaRecipe.gd"
	var recipe_script = null
	if ResourceLoader.exists(RECIPE_SCRIPT_PATH):
		recipe_script = ResourceLoader.load(RECIPE_SCRIPT_PATH)

	var out: Array = []
	for spec in specs:
		if recipe_script != null and recipe_script is Script:
			var r = recipe_script.new()
			r.set("id", spec["id"])
			r.set("title", spec["title"])
			r.set("expression", spec["expression"])
			r.set("description", spec["description"])
			r.set("required_tier", spec["required_tier"])
			out.append(r)
		else:
			out.append(spec.duplicate(true))
	return out
