extends Node
class_name SimClock

const TICKS_PER_SECOND: float = 20.0
const FIXED_DT: float = 0.05
const MAX_TICKS_PER_FRAME: int = 4
const MAX_DELTA: float = 0.15
const MAX_FRAME_DELTA: float = MAX_DELTA

var game_speed: float = 1.0
var current_tick: int = 0
var _accumulator: float = 0.0


func advance(delta: float) -> int:
	if game_speed <= 0.0:
		return 0
	var clamped_dt := clampf(delta, 0.0, MAX_FRAME_DELTA)
	_accumulator += clamped_dt * game_speed
	var ticks := 0
	while _accumulator >= FIXED_DT and ticks < MAX_TICKS_PER_FRAME:
		_accumulator -= FIXED_DT
		current_tick += 1
		ticks += 1
	if ticks >= MAX_TICKS_PER_FRAME and _accumulator > FIXED_DT * float(MAX_TICKS_PER_FRAME):
		_accumulator = 0.0
	return ticks


func set_speed(speed: float) -> void:
	game_speed = maxf(0.0, speed)


func get_sim_time() -> float:
	return float(current_tick) * FIXED_DT


func reset() -> void:
	current_tick = 0
	_accumulator = 0.0
	game_speed = 1.0


func serialize() -> Dictionary:
	return {
		"current_tick": current_tick,
		"game_speed": game_speed,
	}


func deserialize(data: Dictionary) -> void:
	current_tick = int(data.get("current_tick", 0))
	game_speed = maxf(0.0, float(data.get("game_speed", 1.0)))
	_accumulator = 0.0
