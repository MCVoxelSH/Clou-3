extends RefCounted
## Gemeinsamer Zugriff auf die aus der Original-WLD extrahierten Clou! 2 Daten.

const DATA_PATH := "res://data/wld_original_data.json"

static var _data_cache: Dictionary = {}
static var _data_loaded := false


static func get_data() -> Dictionary:
	if _data_loaded:
		return _data_cache

	_data_loaded = true
	if not FileAccess.file_exists(DATA_PATH):
		push_error("Original-WLD-Daten fehlen: " + DATA_PATH)
		return {}

	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if not parsed is Dictionary:
		push_error("Original-WLD-Daten sind kein gültiges JSON-Dictionary: " + DATA_PATH)
		return {}

	_data_cache = parsed
	return _data_cache


static func normalise_source_name(value: String) -> String:
	var result := value.to_lower()
	for character in ["_", " ", "-", "(", ")", "[", "]", "'", "."]:
		result = result.replace(character, "")
	return result


static func get_entry(
	section: String,
	source_id: int,
	expected_source_name: String = ""
) -> Dictionary:
	var all_data := get_data()
	var section_data: Dictionary = all_data.get(section, {})
	var variants: Array = section_data.get(str(source_id), [])
	if variants.is_empty():
		return {}

	if variants.size() == 1:
		return variants[0]

	var expected_name := normalise_source_name(expected_source_name)
	if expected_name.is_empty():
		return {}

	for candidate in variants:
		var candidate_name := normalise_source_name(
			String(candidate.get("source_name", ""))
		)
		if candidate_name == expected_name:
			return candidate

	return {}
