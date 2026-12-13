class_name FieldGuideManager
extends Node
## Manages collectible post-mastery "Aha! Stickers" unlocked only after the player
## discovers and uses a workshop mechanic intuitively.

signal sticker_unlocked(sticker_id: StringName, title: String, math_name: String, blurb: String)
signal progress_changed(sticker_id: StringName)

const STICKER_DEFS: Array[Dictionary] = [
	{
		"id": &"aha_addition",
		"cozy_trigger": "Combine numbers with an Adder",
		"title": "Combining Piles",
		"math_name": "Addition (+)",
		"stage": 1,
		"blurb": "Putting two piles together works in any order — 2 + 3 always gives the same pile as 3 + 2!",
		"icon": "+",
		"target_count": 10,
	},
	{
		"id": &"aha_multiplication",
		"cozy_trigger": "Bundle numbers with a Multiplier",
		"title": "Fast Bundling",
		"math_name": "Multiplication (×)",
		"stage": 1,
		"blurb": "Multiplying is super-speed adding! Bundling 4 groups of 3 beats counting one by one.",
		"icon": "x",
		"target_count": 12,
	},
	{
		"id": &"aha_negatives",
		"cozy_trigger": "Craft or deliver numbers below zero",
		"title": "Below Zero",
		"math_name": "Negative Integers (ℤ)",
		"stage": 1,
		"blurb": "Numbers don't stop at 0! Flipping signs mirrors the number line like cozy basement floors.",
		"icon": "-1",
		"target_count": 10,
	},
	{
		"id": &"aha_fractions",
		"cozy_trigger": "Deliver exact slices from a Divider",
		"title": "Exact Slices",
		"math_name": "Rational Numbers (ℚ)",
		"stage": 2,
		"blurb": "Instead of rounding away leftovers, exact slices keep every piece — 3 divided by 4 stays 3/4!",
		"icon": "1/2",
		"target_count": 10,
	},
	{
		"id": &"aha_modulo",
		"cozy_trigger": "Wrap numbers through a Leftover Box",
		"title": "Clock Wrap-Around",
		"math_name": "Modular Arithmetic (mod)",
		"stage": 2,
		"blurb": "Keeping only the leftover wraps numbers in a loop — just like a 12-hour clock resetting at midnight!",
		"icon": "%",
		"target_count": 12,
	},
	{
		"id": &"aha_fizzle",
		"cozy_trigger": "Send a Fizzle Cube to the Scrap Bin",
		"title": "Wait… Can You Do That?",
		"math_name": "Undefined & Imaginary Numbers (i)",
		"stage": 2,
		"blurb": "Oops! Dividing by 0 breaks math, and un-squaring a minus needs a whole new dimension later!",
		"icon": "?",
		"target_count": 1,
	},
	{
		"id": &"aha_primes",
		"cozy_trigger": "Deliver unbreakable numbers to the Delivery Hub",
		"title": "Unbreakable Gems",
		"math_name": "Prime Numbers (ℙ)",
		"stage": 3,
		"blurb": "Some numbers can't be split into equal smaller piles! Every whole number is built out of these gems.",
		"icon": "P",
		"target_count": 10,
	},
	{
		"id": &"aha_fibonacci",
		"cozy_trigger": "Craft Spiral Steps in a Pattern Maker",
		"title": "Nature's Spiral",
		"math_name": "Fibonacci Sequence (Fₙ)",
		"stage": 3,
		"blurb": "Adding the last two steps makes 1, 1, 2, 3, 5, 8… — the exact spiral pattern in sunflowers and shells!",
		"icon": "Fib",
		"target_count": 10,
	},
	{
		"id": &"aha_algebra",
		"cozy_trigger": "Run a Recipe Box or Pack a machine chain",
		"title": "Secret Shorthand",
		"math_name": "Algebraic Functions (f(x))",
		"stage": 3,
		"blurb": "Packing a whole machine chain into one Recipe Box is what formulas really are — tidy shorthand for a rule!",
		"icon": "f(x)",
		"target_count": 1,
	},
	{
		"id": &"aha_derivative",
		"cozy_trigger": "Measure live jumps with a Speed Sensor",
		"title": "Speed of Change",
		"math_name": "Derivatives (Calculus!)",
		"stage": 5,
		"blurb": "Watching how fast a stream climbs or drops from beat to beat is literally calculus — the math of motion!",
		"icon": "d/dt",
		"target_count": 10,
	},
	{
		"id": &"aha_integral",
		"cozy_trigger": "Collect running totals in a Flow Tank",
		"title": "Running Total",
		"math_name": "Integrals (Calculus!)",
		"stage": 5,
		"blurb": "Piling up every passing number into a tank is the exact opposite of a Speed Sensor — they undo each other!",
		"icon": "Sum",
		"target_count": 10,
	},
	{
		"id": &"aha_matrix",
		"cozy_trigger": "Mix two lanes in a 2-Belt Blender",
		"title": "2-Lane Mixer Magic",
		"math_name": "Linear Algebra (2×2 Matrices)",
		"stage": 6,
		"blurb": "Those 4 mix knobs spin, stretch, and swap two belts at once — the exact engine behind 3D games!",
		"icon": "2x2",
		"target_count": 8,
	},
]

var _defs_by_id: Dictionary = {} # StringName -> Dictionary
var _counts: Dictionary = {} # StringName -> int
var _unlocked: Dictionary = {} # StringName -> bool


func _init() -> void:
	for def in STICKER_DEFS:
		var sid: StringName = def["id"]
		_defs_by_id[sid] = def
		_counts[sid] = 0
		_unlocked[sid] = false


func record_event(sticker_id: StringName, amount: int = 1) -> bool:
	if amount <= 0 or not _defs_by_id.has(sticker_id):
		return false
	var def: Dictionary = _defs_by_id[sticker_id]
	var target: int = maxi(1, int(def["target_count"]))
	var prev_count: int = int(_counts.get(sticker_id, 0))
	var new_count: int = prev_count + amount
	_counts[sticker_id] = new_count
	progress_changed.emit(sticker_id)

	if not bool(_unlocked.get(sticker_id, false)) and new_count >= target:
		_unlocked[sticker_id] = true
		var title: String = str(def["title"])
		var math_name: String = str(def["math_name"])
		var blurb: String = str(def["blurb"])
		sticker_unlocked.emit(sticker_id, title, math_name, blurb)
		var events := _get_events()
		if events != null:
			events.aha_sticker_unlocked.emit(sticker_id, title, math_name, blurb)
			if events.has_method("post_notification"):
				events.post_notification("New Field Guide entry: %s" % title, "success")
		return true
	return false


func on_number_delivered(val) -> void:
	if val == null:
		return
	if val.is_error():
		record_event(&"aha_fizzle", 1)
		return
	if val.is_rational():
		record_event(&"aha_fractions", 1)
	if val.is_int() and val.is_prime():
		record_event(&"aha_primes", 1)
	var fv: float = val.to_float()
	if not is_nan(fv) and fv < 0.0:
		record_event(&"aha_negatives", 1)


func is_unlocked(id: StringName) -> bool:
	return bool(_unlocked.get(id, false))


func get_progress(id: StringName) -> int:
	if not _defs_by_id.has(id):
		return 0
	var target: int = maxi(1, int(_defs_by_id[id]["target_count"]))
	return mini(int(_counts.get(id, 0)), target)


func get_sticker(id: StringName) -> Dictionary:
	if not _defs_by_id.has(id):
		return {}
	return _build_sticker_view(_defs_by_id[id])


func get_all_stickers() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for def in STICKER_DEFS:
		out.append(_build_sticker_view(def))
	return out


func get_unlocked_count() -> int:
	var n: int = 0
	for def in STICKER_DEFS:
		if bool(_unlocked.get(def["id"], false)):
			n += 1
	return n


func get_total_count() -> int:
	return STICKER_DEFS.size()


func serialize() -> Dictionary:
	var out_counts: Dictionary = {}
	var out_unlocked: Array[String] = []
	for def in STICKER_DEFS:
		var sid: StringName = def["id"]
		out_counts[String(sid)] = int(_counts.get(sid, 0))
		if bool(_unlocked.get(sid, false)):
			out_unlocked.append(String(sid))
	return {
		"counts": out_counts,
		"unlocked": out_unlocked,
	}


func deserialize(data: Dictionary) -> void:
	for def in STICKER_DEFS:
		var sid: StringName = def["id"]
		_counts[sid] = 0
		_unlocked[sid] = false

	var raw_counts = data.get("counts", {})
	if raw_counts is Dictionary:
		for k in raw_counts.keys():
			var sid := StringName(str(k))
			if _defs_by_id.has(sid):
				_counts[sid] = maxi(0, int(raw_counts[k]))

	var raw_unlocked = data.get("unlocked", [])
	if raw_unlocked is Array:
		for k in raw_unlocked:
			var sid := StringName(str(k))
			if _defs_by_id.has(sid):
				_unlocked[sid] = true

	# Ensure count >= target also marks unlocked cleanly
	for def in STICKER_DEFS:
		var sid: StringName = def["id"]
		if int(_counts.get(sid, 0)) >= int(def["target_count"]):
			_unlocked[sid] = true


func _build_sticker_view(def: Dictionary) -> Dictionary:
	var sid: StringName = def["id"]
	var target: int = maxi(1, int(def["target_count"]))
	var cur: int = mini(int(_counts.get(sid, 0)), target)
	var unlocked: bool = bool(_unlocked.get(sid, false))
	if unlocked:
		cur = target
	return {
		"id": sid,
		"cozy_trigger": str(def["cozy_trigger"]),
		"title": str(def["title"]),
		"math_name": str(def["math_name"]),
		"stage": int(def["stage"]),
		"blurb": str(def["blurb"]),
		"icon": str(def["icon"]),
		"target_count": target,
		"target": target,
		"current": cur,
		"unlocked": unlocked,
	}


func _get_events() -> Node:
	if not is_inside_tree():
		return null
	var tree := get_tree()
	if tree != null and tree.root != null:
		return tree.root.get_node_or_null("GameEvents")
	return null
