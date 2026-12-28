extends "res://assets/Scenes/Items/Loot/loot.gd"

const ToolDataScript = preload("res://assets/scripts/tool_data.gd")

## Eindeutige Referenz auf data/tools/<tool_id>.tres.
@export var tool_data_id := ""

## lockpicking, safecracking and alarm-system effectiveness in percent.
var tool_efficencies: Array[float] = [0.0, 0.0, 0.0]
## Efficacy for wood, metal, glass and alarm systems in percent.
var material_efficencies: Array[float] = [0.0, 0.0, 0.0, 0.0]
## Loudness for wood, metal, glass and alarm systems in percent.
var loudness: Array[float] = [0.0, 0.0, 0.0, 0.0]
var damaging := false

var has_original_wld_data := false
var wld_source_model_id := -1
var original_wld_source_name := ""
var wld_strength := 0.0
var wld_volume := 0.0


func _ready() -> void:
	if unique_name == "":
		unique_name = name

	apply_tool_data()
	super()


func apply_tool_data() -> void:
	has_original_wld_data = false
	wld_source_model_id = -1
	original_wld_source_name = ""
	wld_strength = 0.0
	wld_volume = 0.0

	weight = 0.0
	value = 0
	tool_efficencies = [0.0, 0.0, 0.0]
	material_efficencies = [0.0, 0.0, 0.0, 0.0]
	loudness = [0.0, 0.0, 0.0, 0.0]
	damaging = false

	if tool_data_id.is_empty():
		return

	var data := ToolDataScript.get_by_id(tool_data_id)
	if data == null:
		push_error(
			"ToolData not found for '%s'. Expected resource: %s%s.tres"
			% [tool_data_id, ToolDataScript.DATA_FOLDER, tool_data_id]
		)
		return

	weight = data.weight
	value = data.value
	tool_efficencies = data.tool_efficencies.duplicate()
	material_efficencies = data.material_efficencies.duplicate()
	loudness = data.loudness.duplicate()
	damaging = data.damaging

	has_original_wld_data = data.has_original_wld_data
	wld_source_model_id = data.wld_source_model_id
	original_wld_source_name = data.original_wld_source_name
	wld_strength = data.wld_strength
	wld_volume = data.wld_volume


# Kompatibilität für vorhandene Aufrufe des früheren Methodennamens.
func apply_original_wld_data() -> void:
	apply_tool_data()


func _process(delta: float) -> void:
	super(delta)
