class_name VehicleData
extends Resource
## Daten eines auswählbaren Fluchtfahrzeugs. Gameplay-Werte kommen aus der Original-WLD.

const DATA_FOLDER := "res://data/vehicles/"
const WldOriginalData = preload("res://assets/scripts/wld_original_data.gd")
const ORIGINAL_CAPACITY_SCALE := 100.0

@export var display_name := ""
@export var model: PackedScene
@export var max_capacity := 0.0
@export var speed := 0.0
@export_file("*.glb") var source_path := ""
@export var source_folder := ""

## Originalangaben aus der extrahierten Clou! 2 WLD-Datei.
var has_original_wld_data := false
var source_model_id := -1
var original_wld_source_name := ""
var original_transport_space := 0.0
var original_transport_space_raw := 0.0
var original_max_speed := 0.0
var original_acceleration := 0.0
var original_value := 0.0
var original_handling := 0.0


static static static func _normalise_source_name(value: String) -> String:
	return WldOriginalData.normalise_source_name(value)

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


func _get_source_model_name(model_id: String) -> String:
	var model_path := source_path
	if model_path.is_empty() and model != null:
		model_path = model.resource_path
	if model_path.is_empty():
		return ""

	var model_name := model_path.get_file().get_basename()
	var id_suffix := "_" + model_id
	if model_name.ends_with(id_suffix):
		model_name = model_name.trim_suffix(id_suffix)
	return model_name


func apply_original_wld_data() -> void:
	has_original_wld_data = false
	source_model_id = -1
	original_wld_source_name = ""
	original_transport_space = 0.0
	original_transport_space_raw = 0.0
	original_max_speed = 0.0
	original_acceleration = 0.0
	original_value = 0.0
	original_handling = 0.0

	# Never fall back to manually authored .tres gameplay values.
	max_capacity = 0.0
	speed = 0.0

	var model_id := _get_source_model_id()
	if model_id == "":
		return

	var selected_entry := WldOriginalData.get_entry(
		"vehicles",
		int(model_id),
		_get_source_model_name(model_id)
	)
	if selected_entry.is_empty():
		# The display name is a secondary exact-match option for older resources.
		selected_entry = WldOriginalData.get_entry(
			"vehicles",
			int(model_id),
			display_name
		)
	if selected_entry.is_empty():
		return

	has_original_wld_data = true
	source_model_id = int(model_id)
	original_wld_source_name = String(selected_entry.get("source_name", ""))
	original_transport_space_raw = float(selected_entry.get("transport_space", 0.0))
	original_transport_space = original_transport_space_raw * ORIGINAL_CAPACITY_SCALE
	max_capacity = original_transport_space

	original_max_speed = float(selected_entry.get("max_speed", 0.0))
	original_acceleration = float(selected_entry.get("acceleration", 0.0))
	original_value = float(selected_entry.get("value", 0.0))
	original_handling = float(selected_entry.get("driving", 0.0))
	speed = original_max_speed

func is_valid_for_getaway() -> bool:
	return (
		has_original_wld_data
		and original_transport_space_raw > 0.0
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
