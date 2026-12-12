class_name ContractData
extends RefCounted
## Represents an active quota, steady-flow, special, or auto-sell workshop order.

const _TechNode := preload("res://scripts/research/TechNode.gd")

var id: String = ""
var title: String = ""
var description: String = ""
## One of: "quota", "rate", "predicate", "standing"
var kind: String = "quota"
var tier: int = 1
## Matcher dictionary compatible with TechNode.matches_requirement:
##   {"matcher": "exact"|"prime_gt"|"rational"|"int_gt"|"even"|"square", ...}
var matcher: Dictionary = {}
var target_count: int = 10
var current_count: int = 0
var target_rate: float = 0.0
var sustain_seconds: float = 0.0
var sustain_elapsed: float = 0.0
var reward_credits: float = 50.0
var per_item_credits: float = 0.0
var completed: bool = false

## Runtime tracking for sustained-rate contracts (not required for persistence beyond elapsed).
var recent_delivery_times: Array[float] = []
var current_rate: float = 0.0
var window_start_time: float = 0.0


func matches(val) -> bool:
	return _TechNode.matches_requirement(matcher, val)


func get_progress_ratio() -> float:
	if completed:
		return 1.0
	if kind == "rate":
		if sustain_seconds <= 0.0:
			return 0.0
		return clampf(sustain_elapsed / sustain_seconds, 0.0, 1.0)
	if kind == "standing":
		return 1.0
	if target_count <= 0:
		return 1.0
	return clampf(float(current_count) / float(target_count), 0.0, 1.0)


func get_progress_text() -> String:
	if kind == "rate":
		return "%.1f/%.1f/s (%.1f/%.0fs)" % [current_rate, target_rate, sustain_elapsed, sustain_seconds]
	if kind == "standing":
		return "◉ %.2f/ea (%d shipped)" % [per_item_credits, current_count]
	return "%d / %d" % [current_count, target_count]


func get_hint_data(nerdy: bool = false, research_manager = null) -> Dictionary:
	var m_type: String = str(matcher.get("matcher", "exact"))
	var min_v: int = int(matcher.get("min", 0))
	var tgt: String = str(matcher.get("target", ""))
	var goal_text: String = description if not description.is_empty() else ("Deliver matching numbers to your Delivery Hub.")
	var examples := ""
	var how_to := ""

	var has_mul: bool = true
	var has_div: bool = true
	var has_pow: bool = true
	var has_seq: bool = true
	if research_manager != null and research_manager.has_method("is_building_unlocked"):
		has_mul = research_manager.is_building_unlocked(&"multiplier")
		has_div = research_manager.is_building_unlocked(&"divider")
		has_pow = research_manager.is_building_unlocked(&"power_op")
		has_seq = research_manager.is_building_unlocked(&"seq_generator")

	match m_type:
		"square":
			if min_v >= 64:
				examples = "81, 100, 121, 144, 169"
				how_to = "Multiply a number by itself in a Multiplier (9×9 = 81, 10×10 = 100)" + (", or boost to power 2 in a Growth Booster!" if has_pow else "!")
			else:
				examples = "4, 9, 16, 25, 36"
				if has_mul:
					how_to = "Multiply any whole number by itself in a Multiplier (2×2 = 4, 3×3 = 9)" + (", or use a Growth Booster (a²)!" if has_pow else "!")
				else:
					how_to = "Start easy: 2 + 2 = 4 is a square number! Chain Adders to ship 4s (or unlock Multiplier in ★ Upgrades for 9, 16, 25)."
			if nerdy:
				how_to += " (Perfect squares n² > %d.)" % min_v
		"rational":
			examples = "1/2, 2/3, 3/4, 5/2"
			if has_div:
				how_to = "Feed two numbers that don't divide evenly into a Divider set to Exact Slice (e.g. 1 ÷ 2 = 1/2, or 3 ÷ 4 = 3/4)!"
			else:
				how_to = "Unlock Divider (Slices & Leftovers) in ★ Upgrades, then divide 1 ÷ 2 or 3 ÷ 4!"
			if nerdy:
				how_to += " (Reduced non-integer fractions p/q ∈ ℚ.)"
		"prime_gt":
			if min_v >= 100:
				examples = "101, 103, 107, 109, 113"
			elif min_v >= 50:
				examples = "53, 59, 61, 67, 71"
			else:
				examples = "11, 13, 17, 19, 23"
			if has_seq:
				how_to = "Set a Pattern Maker to Unbreakables, or craft one directly (e.g. 10 + 1 = 11)!"
			else:
				how_to = "Numbers that only divide evenly by 1 and themselves! Craft 11 (e.g. 10 + 1) with Adders & Multipliers, or unlock Pattern Maker later."
			if nerdy:
				how_to += " (Prime numbers p ∈ ℙ with p > %d.)" % min_v
		"even":
			var start_e: int = (min_v + 2) if (min_v % 2 == 0) else (min_v + 1)
			examples = "%d, %d, %d, %d, %d" % [start_e, start_e + 2, start_e + 4, start_e + 6, start_e + 8]
			if has_mul:
				how_to = "Multiply any whole number by 2 in a Multiplier, or add two matching numbers in an Adder!"
			else:
				how_to = "Add two identical numbers in an Adder (e.g. 3 + 3 = 6, 4 + 4 = 8)!"
		"int_gt":
			examples = "%d, %d, %d" % [min_v + 1, min_v + 20, min_v + 50]
			how_to = "Chain Multipliers together (e.g. 12 × 10 = 120)" + (" or use a Growth Booster!" if has_pow else "!")
		"exact":
			examples = tgt if not tgt.is_empty() else "Exact match"
			if tgt.contains("/"):
				var parts := tgt.split("/")
				if parts.size() == 2:
					how_to = "Use a Divider set to Exact Slice with %s on Input A and %s on Input B!" % [parts[0], parts[1]]
				else:
					how_to = "Use a Divider set to Exact Slice to craft %s!" % tgt
			elif kind == "rate":
				how_to = "Ship %s fast enough to hold %.1f/s for %.0fs straight — add a second line or faster belts!" % [tgt, target_rate, sustain_seconds]
			else:
				if has_mul:
					how_to = "Combine Number Taps with Adders or Multipliers to craft exact %s and belt them to your Delivery Hub!" % tgt
				else:
					how_to = "Combine Number Taps with Adders to craft exact %s and belt them to your Delivery Hub!" % tgt
		_:
			how_to = "Belt matching numbers straight into your Delivery Hub."

	return {
		"title": title,
		"goal": goal_text,
		"examples": examples,
		"how_to": how_to,
	}


func to_dict() -> Dictionary:
	return {
		"id": id,
		"title": title,
		"description": description,
		"kind": kind,
		"tier": tier,
		"matcher": matcher.duplicate(true),
		"target_count": target_count,
		"current_count": current_count,
		"target_rate": target_rate,
		"sustain_seconds": sustain_seconds,
		"sustain_elapsed": sustain_elapsed,
		"reward_credits": reward_credits,
		"per_item_credits": per_item_credits,
		"completed": completed,
		"window_start_time": window_start_time,
	}


static func from_dict(d: Dictionary) -> ContractData:
	var c := ContractData.new()
	c.id = str(d.get("id", ""))
	c.title = str(d.get("title", ""))
	c.description = str(d.get("description", ""))
	c.kind = str(d.get("kind", "quota"))
	c.tier = int(d.get("tier", 1))
	var m = d.get("matcher", {})
	if m is Dictionary:
		c.matcher = m.duplicate(true)
	c.target_count = int(d.get("target_count", 10))
	c.current_count = int(d.get("current_count", 0))
	c.target_rate = float(d.get("target_rate", 0.0))
	c.sustain_seconds = float(d.get("sustain_seconds", 0.0))
	c.sustain_elapsed = float(d.get("sustain_elapsed", 0.0))
	c.reward_credits = float(d.get("reward_credits", 50.0))
	c.per_item_credits = float(d.get("per_item_credits", 0.0))
	c.completed = bool(d.get("completed", false))
	c.window_start_time = float(d.get("window_start_time", 0.0))
	return c
