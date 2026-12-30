extends RefCounted
class_name PlanStorage


const PLAN_DIRECTORY := "user://plans"
const PLAN_FORMAT_VERSION := 1


static func ensure_plan_directory() -> void:
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path(PLAN_DIRECTORY)
	)


static func get_plan_id_from_path(path: String) -> String:
	return sanitize_plan_id(path.get_file().get_basename())


static func sanitize_plan_id(value: String) -> String:
	var safe := value.strip_edges()
	for character in ["/", "\\", ":", "*", "?", "\"", "<", ">", "|", " "]:
		safe = safe.replace(character, "_")

	while safe.contains(".."):
		safe = safe.replace("..", "_")

	return safe if not safe.is_empty() else "Plan"


static func save_plan_file(path: String, plan_data: Dictionary) -> Error:
	if path.strip_edges().is_empty():
		return ERR_INVALID_PARAMETER

	ensure_plan_directory()
	var absolute_directory := ProjectSettings.globalize_path(path.get_base_dir())
	var directory_error := DirAccess.make_dir_recursive_absolute(absolute_directory)
	if directory_error != OK:
		push_error("Could not create plan directory: " + absolute_directory)
		return directory_error

	var data := plan_data.duplicate(true)
	data["format_version"] = PLAN_FORMAT_VERSION
	data["plan_name"] = String(data.get("plan_name", path.get_file().get_basename()))

	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		var open_error := FileAccess.get_open_error()
		push_error("Could not write plan file '%s': %s" % [path, error_string(open_error)])
		return open_error

	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	return OK


static func load_plan_file(path: String) -> Dictionary:
	if path.strip_edges().is_empty() or not FileAccess.file_exists(path):
		return {}

	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("Could not read plan file '%s': %s" % [path, error_string(FileAccess.get_open_error())])
		return {}

	var json_text := file.get_as_text()
	file.close()

	var parsed: Variant = JSON.parse_string(json_text)
	if not parsed is Dictionary:
		push_warning("Plan file does not contain a JSON object: " + path)
		return {}

	var result: Dictionary = parsed.duplicate(true)
	var version := int(result.get("format_version", 0))
	if version > PLAN_FORMAT_VERSION:
		push_warning("Plan file was created by a newer version: " + path)
		return {}

	result["_plan_id"] = get_plan_id_from_path(path)
	result["_plan_path"] = path
	return result


static func format_modified_time(unix_time: int) -> String:
	if unix_time <= 0:
		return "Date unavailable"

	var time_zone := Time.get_time_zone_from_system()
	var local_unix_time := unix_time + int(time_zone.get("bias", 0)) * 60
	return Time.get_datetime_string_from_unix_time(local_unix_time, true)


static func get_saved_plan_paths() -> Array[String]:
	ensure_plan_directory()

	var paths: Array[String] = []
	var directory := DirAccess.open(PLAN_DIRECTORY)
	if directory == null:
		push_warning("Could not open plan directory: " + PLAN_DIRECTORY)
		return paths

	directory.list_dir_begin()
	var file_name := directory.get_next()
	while not file_name.is_empty():
		if not directory.current_is_dir() and file_name.to_lower().ends_with(".json"):
			paths.append(PLAN_DIRECTORY.path_join(file_name))
		file_name = directory.get_next()
	directory.list_dir_end()

	paths.sort_custom(
		func(a: String, b: String) -> bool:
			return FileAccess.get_modified_time(a) > FileAccess.get_modified_time(b)
	)
	return paths


static func delete_plan(path: String) -> bool:
	var plan_directory := ProjectSettings.globalize_path(PLAN_DIRECTORY).simplify_path()
	var plan_file := ProjectSettings.globalize_path(path).simplify_path()

	# Only allow deleting a JSON plan directly inside user://plans.
	if plan_file.get_base_dir() != plan_directory or not plan_file.get_file().to_lower().ends_with(".json"):
		push_warning("Refusing to delete a file outside the saved plan list: " + path)
		return false

	if not FileAccess.file_exists(plan_file):
		push_warning("Saved plan does not exist: " + path)
		return false

	var plan_id := get_plan_id_from_path(path)
	var replay_directory := plan_directory.path_join(plan_id)
	if not _remove_directory_recursive(replay_directory):
		push_warning("Could not remove replay data for plan: " + plan_id)
		return false

	var remove_error := DirAccess.remove_absolute(plan_file)
	if remove_error != OK:
		push_warning(
			"Could not remove saved plan '%s': %s"
			% [plan_file, error_string(remove_error)]
		)
		return false

	return true


static func _remove_directory_recursive(path: String) -> bool:
	var directory := DirAccess.open(path)
	if directory == null:
		return not DirAccess.dir_exists_absolute(path)

	var succeeded := true
	directory.list_dir_begin()
	var entry_name := directory.get_next()
	while not entry_name.is_empty():
		var entry_path := path.path_join(entry_name)
		if directory.current_is_dir():
			if not _remove_directory_recursive(entry_path):
				succeeded = false
		else:
			var remove_error := DirAccess.remove_absolute(entry_path)
			if remove_error != OK:
				push_warning(
					"Could not remove plan replay file '%s': %s"
					% [entry_path, error_string(remove_error)]
				)
				succeeded = false
		entry_name = directory.get_next()
	directory.list_dir_end()
	# Release the directory handle before removing the now-empty directory.
	directory = null

	if not succeeded:
		return false

	var remove_directory_error := DirAccess.remove_absolute(path)
	if remove_directory_error != OK:
		push_warning(
			"Could not remove plan replay directory '%s': %s"
			% [path, error_string(remove_directory_error)]
		)
		return false

	return true


static func get_replay_file_path(
	plan_id: String,
	mission_name: String,
	actor_suffix: String,
	is_waiting_positions: bool,
	is_guard: bool
) -> String:
	var prefix := "waiting_positions" if is_waiting_positions else "replay"

	if plan_id.strip_edges().is_empty():
		if is_guard:
			return "res://guard_replays/" + prefix + mission_name + actor_suffix + ".txt"
		return "user://" + prefix + mission_name + actor_suffix + ".txt"

	# In plan folders burglars and guards need separate namespaces. Both can
	# legitimately have replay suffix "1", and must never overwrite/read each other.
	if is_guard:
		prefix = "guard_" + prefix

	var safe_plan_id := sanitize_plan_id(plan_id)
	var plan_directory := PLAN_DIRECTORY.path_join(safe_plan_id)
	return plan_directory.path_join(prefix + mission_name + actor_suffix + ".txt")


static func ensure_replay_directory(plan_id: String) -> void:
	if plan_id.strip_edges().is_empty():
		return

	var plan_directory := PLAN_DIRECTORY.path_join(sanitize_plan_id(plan_id))
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path(plan_directory)
	)


static func has_burglar_replay(plan_id: String, mission_name: String, slot: int) -> bool:
	var path := get_replay_file_path(
		plan_id,
		mission_name,
		str(slot),
		false,
		false
	)
	return FileAccess.file_exists(path)
