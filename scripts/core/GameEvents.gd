extends Node
## Global event bus autoload for Math-matic.
## Do not declare a `class_name` here so it does not collide with the `GameEvents` autoload singleton.

signal number_delivered_to_core(value)
signal credits_changed(credits: float, delta: float)
signal compute_changed(used: float, capacity: float)
signal contract_updated(contract_id: String)
signal contract_completed(contract_id: String, reward: float)
signal research_progress_changed(tech_id: StringName)
signal tech_unlocked(tech_id: StringName)
signal building_placed(building_id: int, def_id: StringName, origin_tile: Vector2i)
signal building_removed(building_id: int, def_id: StringName)
signal building_selected(building: Node)
signal game_speed_changed(speed: float)
signal defense_mode_changed(enabled: bool)
signal notification_posted(text: String, level: String)
signal nerdy_mode_changed(enabled: bool)
signal aha_sticker_unlocked(sticker_id: StringName, title: String, math_name: String, blurb: String)
signal onboarding_step_changed(step: int)


func post_notification(text: String, level: String = "info") -> void:
	notification_posted.emit(text, level)
