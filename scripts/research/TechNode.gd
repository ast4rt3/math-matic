class_name TechNode
extends Resource
## Data-driven research node resource describing prerequisites, costs,
## number delivery requirements, unlocks, and global tycoon modifiers.

@export var id: StringName = &""
@export var title: String = ""
@export_multiline var description: String = ""
@export var tier: int = 0
@export var grid_pos: Vector2 = Vector2.ZERO
@export var prerequisites: Array[StringName] = []
@export var credit_cost: float = 0.0
## Entries like:
##   {"matcher": "exact", "target": "42", "count": 50, "label": "42"}
##   {"matcher": "prime_gt", "min": 10, "count": 30, "label": "Prime > 10"}
##   {"matcher": "rational", "count": 25, "label": "Any Fraction"}
##   {"matcher": "int_gt", "min": 20, "count": 40, "label": "Int > 20"}
##   {"matcher": "even", "count": 30, "label": "Even"}
##   {"matcher": "square", "count": 20, "label": "Perfect Square"}
@export var number_requirements: Array[Dictionary] = []
@export var unlocks_buildings: Array[StringName] = []
@export var unlocks_formula_ops: Array[StringName] = []
@export var unlocks_digits: Array[int] = []
## Global modifier dictionary keys:
##   "wire_speed_mult": float
##   "formula_complexity_cap": int
##   "contract_slots": int
##   "market_price_mult": float
##   "standing_orders": bool
##   "compute_bonus": float
@export var global_modifiers: Dictionary = {}


## Shared matcher evaluation used by both ResearchManager and ContractData.
## Expects `val` implementing the MathValue contract:
##   kind (INT=0, RATIONAL=1, FLOAT=2, ERROR=3), num, den, fval,
##   canonical_key(), to_float(), is_error(), is_int(), is_rational(),
##   is_prime(), is_even(), is_perfect_square().
static func matches_requirement(req: Dictionary, val) -> bool:
	if val == null or req.is_empty():
		return false

	var matcher: String = str(req.get("matcher", "exact"))
	if matcher == "error":
		return val.is_error()

	if val.is_error():
		return false

	match matcher:
		"exact":
			var target: String = str(req.get("target", "")).strip_edges()
			if target.is_empty():
				return false
			if val.canonical_key() == target:
				return true
			# Allow fraction target match even if unreduced in config, or float epsilon match.
			var eps: float = float(req.get("eps", 1e-6))
			if target.contains("/"):
				var parts: PackedStringArray = target.split("/")
				if parts.size() == 2 and parts[0].strip_edges().is_valid_int() and parts[1].strip_edges().is_valid_int():
					var tn: int = parts[0].strip_edges().to_int()
					var td: int = parts[1].strip_edges().to_int()
					if td != 0:
						if val.is_int() or val.is_rational():
							return val.num * td == tn * val.den
						return absf(val.to_float() - (float(tn) / float(td))) <= eps
				return false
			if target.is_valid_float():
				var tf: float = target.to_float()
				if val.kind == 2: # FLOAT
					return absf(val.to_float() - tf) <= eps
				if target.is_valid_int() and val.is_int():
					return val.num == target.to_int()
			return false
		"prime_gt":
			var min_val: int = int(req.get("min", 0))
			return val.is_int() and val.is_prime() and val.num > min_val
		"prime":
			var min_p: int = int(req.get("min", 2))
			return val.is_int() and val.is_prime() and val.num >= min_p
		"rational":
			return val.is_rational()
		"int_gt":
			var min_i: int = int(req.get("min", 0))
			return val.is_int() and val.num > min_i
		"even":
			if not val.is_even():
				return false
			if req.has("min"):
				return val.is_int() and val.num > int(req.get("min"))
			return true
		"square":
			if not val.is_perfect_square():
				return false
			if req.has("min"):
				return val.is_int() and val.num > int(req.get("min"))
			return true
		"any":
			return true
		_:
			return false
