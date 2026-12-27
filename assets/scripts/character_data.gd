class_name CharacterData
extends Resource
## Alles, was einen Charakter von einem anderen unterscheidet.

const FOLDER := "res://data/characters/"
const ORIGINAL_DATA_PATH := "res://data/wld_original_data.json"

static var _original_data_cache: Dictionary = {}
static var _original_data_loaded := false

@export var display_name := ""
@export var model: PackedScene
## Schlösser, Safes, Alarmanlagen
@export var skills: Array[int] = [0, 0, 0]
@export var speed := 1.0
@export var max_capacity := 40.0
## "1" bis "4"; leer = zufällig
@export var idle_anim := ""
## Nur für Wachen: wie gut sie hören (0 = taub)
@export var hearing := 0.5
## Nur spielbare Charaktere erscheinen in der Auswahl.
@export var playable := false

## Originalangaben aus der extrahierten Clou! 2 WLD-Datei.
var has_original_wld_data := false
var source_model_id := -1
var original_wld_source_name := ""
var original_wld_occupation := ""
var body_weight := 0.0
var original_wld_custom_values: Array[float] = []


static func _load_original_data() -> Dictionary:
	if _original_data_loaded:
		return _original_data_cache

	_original_data_loaded = true
	if not FileAccess.file_exists(ORIGINAL_DATA_PATH):
		return {}

	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ORIGINAL_DATA_PATH))
	if parsed is Dictionary:
		_original_data_cache = parsed
	return _original_data_cache


static func _normalise_source_name(value: String) -> String:
	var result := value.to_lower()
	for character in ["_", " ", "-", "(", ")", "[", "]", "'", "."]:
		result = result.replace(character, "")
	return result


func _get_source_model_id() -> String:
	if model == null:
		return ""

	var parts := model.resource_path.get_file().get_basename().split("_")
	if parts.is_empty():
		return ""
	var candidate := String(parts[parts.size() - 1])
	return candidate if candidate.is_valid_int() else ""


func apply_original_wld_data() -> void:
	var model_id := _get_source_model_id()
	if model_id == "":
		return

	var all_data := _load_original_data()
	var character_data: Dictionary = all_data.get("characters", {})
	var variants: Array = character_data.get(model_id, [])
	if variants.is_empty():
		return

	var selected_entry: Dictionary = {}
	if variants.size() == 1:
		selected_entry = variants[0]
	else:
		var expected_name := _normalise_source_name(display_name)
		for candidate in variants:
			if _normalise_source_name(String(candidate.get("source_name", ""))) == expected_name:
				selected_entry = candidate
				break
		# The WLD has multiple characters using this same model ID. Do not
		# guess which character the resource represents when the names differ.
		if selected_entry.is_empty():
			return

	has_original_wld_data = true
	source_model_id = int(model_id)
	original_wld_source_name = String(selected_entry.get("source_name", ""))
	original_wld_occupation = String(selected_entry.get("occupation", ""))
	speed = float(selected_entry.get("speed", speed))

	var raw_values: Array = selected_entry.get("custom_values", [])
	original_wld_custom_values.clear()
	for raw_value in raw_values:
		original_wld_custom_values.append(float(raw_value))

	# In character_a (WLD type 4), the eight raw values contain weight at
	# index 1, three skill coefficients at 2-4, and carry capacity at 5.
	# Keep all eight original values because the remaining fields are not
	# documented and should not be given invented meanings.
	if raw_values.size() >= 6:
		body_weight = float(raw_values[1])
		skills[0] = roundi(float(raw_values[2]) * 100.0)
		skills[1] = roundi(float(raw_values[3]) * 100.0)
		skills[2] = roundi(float(raw_values[4]) * 100.0)
		max_capacity = float(raw_values[5])


static func load_all() -> Array[CharacterData]:
	var result: Array[CharacterData] = []
	for file in ResourceLoader.list_directory(FOLDER):
		if not file.ends_with(".tres"):
			continue

		var data := load(FOLDER + file) as CharacterData
		if data != null:
			data.apply_original_wld_data()
			result.append(data)
	return result


static func load_playable() -> Array[CharacterData]:
	var result: Array[CharacterData] = []
	for file in ResourceLoader.list_directory(FOLDER):
		if file.ends_with(".tres"):
			var data := load(FOLDER + file) as CharacterData
			if data and data.playable:
				data.apply_original_wld_data()
				result.append(data)
	return result
