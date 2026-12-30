class_name VehicleData
extends Resource
## Daten eines auswählbaren Fluchtfahrzeugs. WLD-Werte liegen direkt in der Resource.

const DATA_FOLDER := "res://data/vehicles/"
const ORIGINAL_CAPACITY_SCALE := 100.0

@export var display_name := ""
@export var model: PackedScene
@export var max_capacity := 0.0
@export var speed := 90.0
@export_file("*.glb") var source_path := ""
@export var source_folder := ""

@export_category("Original WLD")
@export var has_original_wld_data := false
@export var source_model_id := -1
@export var original_wld_source_name := ""
@export var original_transport_space := 0.0
@export var original_transport_space_raw := 0.0
@export var original_max_speed := 0.0
@export var original_acceleration := 0.0
@export var original_value := 0.0
@export var original_handling := 0.0


## Compatibility with older callers. WLD values are already baked into this resource.
func apply_original_wld_data() -> void:
	pass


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
			result.append(data)

	result.sort_custom(
		func(a: VehicleData, b: VehicleData) -> bool:
			return a.display_name.naturalnocasecmp_to(b.display_name) < 0
	)
	return result
