extends Node
## Session configuration and atomic JSON persistence autoload.
## Do not declare a `class_name` here so it does not collide with the `SaveManager` autoload singleton.

const SCHEMA_VERSION: int = 1
const SAVES_DIR: String = "user://saves"
const SETTINGS_PATH: String = "user://settings.json"
const SLOT_AUTOSAVE: String = "autosave"
const SLOT_MANUAL: String = "slot_1"

var pending_mode: String = "tycoon" # "tycoon" | "sandbox"
var pending_load_slot: String = ""
var defense_mode_enabled: bool = false
var autosave_enabled: bool = true
var nerdy_mode: bool = false


func _ready() -> void:
	_load_settings()


func sanitize_slot(slot: String) -> String:
	var cleaned := slot.strip_edges()
	var out := ""
	for i in range(cleaned.length()):
		var ch := cleaned.substr(i, 1)
		if (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9") or ch == "_" or ch == "-":
			out += ch
	return out if not out.is_empty() else SLOT_MANUAL


func get_slot_path(slot: String) -> String:
	return SAVES_DIR.path_join("%s.json" % sanitize_slot(slot))


func _ensure_saves_dir() -> bool:
	var abs_dir := ProjectSettings.globalize_path(SAVES_DIR)
	if DirAccess.dir_exists_absolute(abs_dir):
		return true
	var err := DirAccess.make_dir_recursive_absolute(abs_dir)
	return err == OK


func _atomic_write_json(user_path: String, data: Dictionary) -> bool:
	var abs_target := ProjectSettings.globalize_path(user_path)
	var parent_dir := abs_target.get_base_dir()
	if not DirAccess.dir_exists_absolute(parent_dir):
		if DirAccess.make_dir_recursive_absolute(parent_dir) != OK:
			return false

	var tmp_path := user_path + ".tmp"
	var abs_tmp := ProjectSettings.globalize_path(tmp_path)
	var json_str := JSON.stringify(data, "\t")

	var file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		push_error("SaveManager: failed to open temp file for writing: %s" % tmp_path)
		return false
	file.store_string(json_str)
	file.flush()
	file.close()

	# Atomic swap; on Windows rename_absolute can fail if target exists, so fall back to safe replace.
	var rename_err := DirAccess.rename_absolute(abs_tmp, abs_target)
	if rename_err != OK and FileAccess.file_exists(user_path):
		var abs_bak := abs_target + ".bak"
		if FileAccess.file_exists(user_path + ".bak"):
			DirAccess.remove_absolute(abs_bak)
		DirAccess.rename_absolute(abs_target, abs_bak)
		rename_err = DirAccess.rename_absolute(abs_tmp, abs_target)
		if rename_err == OK:
			if FileAccess.file_exists(user_path + ".bak"):
				DirAccess.remove_absolute(abs_bak)
		else:
			# Restore backup on unexpected failure
			if FileAccess.file_exists(user_path + ".bak"):
				DirAccess.rename_absolute(abs_bak, abs_target)
			DirAccess.remove_absolute(abs_tmp)
			return false

	return rename_err == OK


func save_game(slot: String, payload: Dictionary) -> bool:
	if not _ensure_saves_dir():
		return false

	var safe_slot := sanitize_slot(slot)
	var out: Dictionary = payload.duplicate(true)
	out["schema_version"] = SCHEMA_VERSION
	out["slot"] = safe_slot
	out["saved_at_unix"] = int(Time.get_unix_time_from_system())
	out["saved_at"] = Time.get_datetime_string_from_system(false, true)
	if not out.has("mode"):
		out["mode"] = pending_mode

	return _atomic_write_json(get_slot_path(safe_slot), out)


func load_game(slot: String) -> Dictionary:
	var path := get_slot_path(slot)
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var raw := file.get_as_text()
	file.close()
	if raw.strip_edges().is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(raw)
	if not (parsed is Dictionary):
		push_warning("SaveManager: corrupt JSON in %s" % path)
		return {}
	var data: Dictionary = parsed
	var ver := int(data.get("schema_version", 0))
	if ver <= 0 or ver > SCHEMA_VERSION:
		push_warning("SaveManager: unsupported schema_version %d in %s" % [ver, path])
		return {}
	return data


func has_save(slot: String) -> bool:
	return FileAccess.file_exists(get_slot_path(slot))


func get_save_meta(slot: String) -> Dictionary:
	var safe_slot := sanitize_slot(slot)
	if not has_save(safe_slot):
		return {"exists": false, "slot": safe_slot}
	var data := load_game(safe_slot)
	if data.is_empty():
		return {"exists": false, "slot": safe_slot}

	var econ: Variant = data.get("economy", {})
	var credits := 0.0
	if econ is Dictionary:
		credits = float(econ.get("credits", 0.0))
	var clock: Variant = data.get("sim_clock", {})
	var sim_tick := 0
	if clock is Dictionary:
		sim_tick = int(clock.get("current_tick", 0))
	var buildings_arr: Variant = data.get("buildings", [])
	var wires_arr: Variant = data.get("wires", [])

	return {
		"exists": true,
		"slot": safe_slot,
		"schema_version": int(data.get("schema_version", SCHEMA_VERSION)),
		"saved_at": str(data.get("saved_at", "")),
		"saved_at_unix": int(data.get("saved_at_unix", 0)),
		"mode": str(data.get("mode", "tycoon")),
		"credits": credits,
		"sim_tick": sim_tick,
		"building_count": buildings_arr.size() if buildings_arr is Array else 0,
		"wire_count": wires_arr.size() if wires_arr is Array else 0,
	}


func delete_save(slot: String) -> bool:
	var path := get_slot_path(slot)
	if not FileAccess.file_exists(path):
		return false
	var abs_path := ProjectSettings.globalize_path(path)
	return DirAccess.remove_absolute(abs_path) == OK


func get_latest_save_slot() -> String:
	var has_manual := has_save(SLOT_MANUAL)
	var has_auto := has_save(SLOT_AUTOSAVE)
	if not has_manual and not has_auto:
		return ""
	if has_manual and not has_auto:
		return SLOT_MANUAL
	if has_auto and not has_manual:
		return SLOT_AUTOSAVE
	var m_meta := get_save_meta(SLOT_MANUAL)
	var a_meta := get_save_meta(SLOT_AUTOSAVE)
	if int(a_meta.get("saved_at_unix", 0)) > int(m_meta.get("saved_at_unix", 0)):
		return SLOT_AUTOSAVE
	return SLOT_MANUAL


func set_defense_mode(enabled: bool) -> void:
	defense_mode_enabled = enabled
	save_settings()
	var events := _get_events()
	if events != null:
		events.defense_mode_changed.emit(enabled)


func set_autosave_enabled(enabled: bool) -> void:
	autosave_enabled = enabled
	save_settings()


func set_nerdy_mode(enabled: bool) -> void:
	nerdy_mode = enabled
	save_settings()
	var events := _get_events()
	if events != null:
		events.nerdy_mode_changed.emit(enabled)


func save_settings() -> bool:
	return _atomic_write_json(SETTINGS_PATH, {
		"defense_mode_enabled": defense_mode_enabled,
		"autosave_enabled": autosave_enabled,
		"nerdy_mode": nerdy_mode,
	})


func _load_settings() -> void:
	if not FileAccess.file_exists(SETTINGS_PATH):
		return
	var file := FileAccess.open(SETTINGS_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if parsed is Dictionary:
		defense_mode_enabled = bool(parsed.get("defense_mode_enabled", false))
		autosave_enabled = bool(parsed.get("autosave_enabled", true))
		nerdy_mode = bool(parsed.get("nerdy_mode", false))


func _get_events() -> Node:
	if not is_inside_tree():
		return null
	var tree := get_tree()
	if tree != null and tree.root != null:
		return tree.root.get_node_or_null("GameEvents")
	return null
