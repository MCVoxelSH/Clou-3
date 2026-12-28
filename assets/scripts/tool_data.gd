class_name ToolData
extends Resource
## Daten eines Werkzeugs. Originalwerte werden vom WLD-Generator in data/tools/*.tres geschrieben.

const DATA_FOLDER := "res://data/tools/"

@export var tool_id := ""
@export var display_name := ""
@export var scene: PackedScene
@export var sort_order := 0
@export_range(0, 999, 1) var starting_count := 12

## Gameplay-Werte in derselben Einheit wie Loot und Inventar.
@export var weight := 0.0
@export var value := 0
@export var tool_efficencies: Array[float] = [0.0, 0.0, 0.0]
@export var material_efficencies: Array[float] = [0.0, 0.0, 0.0, 0.0]
@export var loudness: Array[float] = [0.0, 0.0, 0.0, 0.0]
@export var damaging := false

@export_category("Original WLD")
@export var has_original_wld_data := false
@export var wld_source_model_id := -1
@export var original_wld_source_name := ""
@export var original_weight := 0.0
@export var wld_strength := 0.0
@export var wld_volume := 0.0

static var _cache_by_id: Dictionary = {}
static var _cache_loaded := false


static func load_all() -> Array[ToolData]:
	_ensure_cache()
	var result: Array[ToolData] = []
	for value in _cache_by_id.values():
		var data := value as ToolData
		if data != null:
			result.append(data)

	result.sort_custom(
		func(a: ToolData, b: ToolData) -> bool:
			if a.sort_order == b.sort_order:
				return a.tool_id < b.tool_id
			return a.sort_order < b.sort_order
	)
	return result


static func get_by_id(id: String) -> ToolData:
	_ensure_cache()
	return _cache_by_id.get(id) as ToolData


static func get_ids() -> Array[String]:
	var result: Array[String] = []
	for data in load_all():
		result.append(data.tool_id)
	return result


static func _ensure_cache() -> void:
	if _cache_loaded:
		return

	_cache_loaded = true
	for file in ResourceLoader.list_directory(DATA_FOLDER):
		if not file.ends_with(".tres"):
			continue

		var data := load(DATA_FOLDER + file) as ToolData
		if data == null:
			push_warning("ToolData resource could not be loaded: " + DATA_FOLDER + file)
			continue
		if data.tool_id.is_empty():
			push_warning("ToolData resource has no tool_id: " + DATA_FOLDER + file)
			continue
		if _cache_by_id.has(data.tool_id):
			push_warning("Duplicate ToolData id: " + data.tool_id)
			continue

		_cache_by_id[data.tool_id] = data
