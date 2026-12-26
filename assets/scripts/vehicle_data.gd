class_name VehicleData
extends Resource
## Daten eines auswählbaren Fluchtfahrzeugs.
## Die Standardwerte entsprechen den Exportwerten aus Interactable/Vehicle.gd.

const DATA_FOLDER := "res://data/vehicles/"

@export var display_name := ""
@export var model: PackedScene
@export var max_capacity := 100.0
@export var speed := 90.0
@export_file("*.glb") var source_path := ""
@export var source_folder := ""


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
