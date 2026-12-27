class_name VehicleData
extends Resource
## Daten eines auswählbaren Fluchtfahrzeugs.
## max_capacity/speed bleiben die bestehenden gameplay-Werte des Projekts;
## die nicht einheitlich skalierten WLD-Originalwerte werden separat gespeichert.

const DATA_FOLDER := "res://data/vehicles/"
const ORIGINAL_DATA_PATH := "res://data/wld_original_data.json"

static var _original_data_cache: Dictionary = {}
static var _original_data_loaded := false

@export var display_name := ""
@export var model: PackedScene
@export var max_capacity := 100.0
@export var speed := 90.0
@export_file("*.glb") var source_path := ""
@export var source_folder := ""

## Originalangaben aus der extrahierten Clou! 2 WLD-Datei.
var has_original_wld_data := false
var source_model_id := -1
var original_wld_source_name := ""
var original_transport_space := 0.0
var original_max_speed := 0.0
var original_acceleration := 0.0
var original_value := 0.0
var original_handling := 0.0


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
	var model_path := source_path
	if model_path.is_empty() and model != null:
		model_path = model.resource_path
	if model_path.is_empty():
		return ""

	var parts := model_path.get_file().get_basename().split("_")
	if parts.is_empty():
		return ""
	var candidate := String(parts[parts.size() - 1])
	return candidate if candidate.is_valid_int() else ""


func apply_original_wld_data() -> void:
	var model_id := _get_source_model_id()
	if model_id == "":
		return

	var all_data := _load_original_data()
	var vehicle_data: Dictionary = all_data.get("vehicles", {})
	var variants: Array = vehicle_data.get(model_id, [])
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
		# Some WLD objects share a model ID but have different stats.
		# Require an exact name match instead of silently choosing one.
		if selected_entry.is_empty():
			return

	has_original_wld_data = true
	source_model_id = int(model_id)
	original_wld_source_name = String(selected_entry.get("source_name", ""))
	original_transport_space = float(selected_entry.get("transport_space", 0.0)) * 100.0
	original_max_speed = float(selected_entry.get("max_speed", 0.0))
	original_acceleration = float(selected_entry.get("acceleration", 0.0))
	original_value = float(selected_entry.get("value", 0.0))
	original_handling = float(selected_entry.get("driving", 0.0))


func is_valid_for_getaway() -> bool:
	return (
		has_original_wld_data
		and original_transport_space > 0.0
		and max_capacity > 0.0
	)


static func load_all() -> Array[VehicleData]:
	var result: Array[VehicleData] = []

	for file in ResourceLoader.list_directory(DATA_FOLDER):
		if not file.ends_with(".tres"):
			continue

		var data := load(DATA_FOLDER + file) as VehicleData
		if data != null and data.model != null:
			data.apply_original_wld_data()
			result.append(data)

	result.sort_custom(
		func(a: VehicleData, b: VehicleData) -> bool:
			return a.display_name.naturalnocasecmp_to(b.display_name) < 0
	)
	return result
