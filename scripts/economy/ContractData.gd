class_name ContractData
extends RefCounted
## Represents an active quota, sustained-flux, predicate, or standing proof commission.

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
		return "◈ %.2f/ea (%d proved)" % [per_item_credits, current_count]
	return "%d / %d" % [current_count, target_count]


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
