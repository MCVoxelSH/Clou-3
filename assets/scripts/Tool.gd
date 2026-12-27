extends "res://assets/Scenes/Items/Loot/loot.gd"

const WldOriginalData = preload("res://assets/scripts/wld_original_data.gd")
const ORIGINAL_TOOL_WEIGHT_SCALE := 100.0

## lockpicking, safecracking,alarms efficency in percent (e.g. 50.0%)
@export var tool_efficencies:Array[float] = [0.0,0.0,0.0]

## Efficacy for wood, metal, glass and alarm systems in percent.
@export var material_efficencies:Array[float] = [0.0,0.0,0.0,0.0]

## Loudness for wood, metal, glass and alarm systems in percent.
@export var loudness:Array[float] = [0.0,0.0,0.0,0.0]

@export var damaging = false

## Referenz auf den eindeutigen Clou! 2-WLD-Werkzeugdatensatz.
@export var wld_source_model_id := -1
## Original WLD strength; the original tool panel displays this as alarm-system effectiveness.
@export var wld_strength := 0.0
@export var wld_volume := 0.0

var has_original_wld_data := false

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	if unique_name == "":
		unique_name = name

	apply_original_wld_data()
	super()


func apply_original_wld_data() -> void:
	has_original_wld_data = false

	# Clear hand-authored fallback values before reading the matching WLD record.
	weight = 0.0
	value = 0
	tool_efficencies = [0.0, 0.0, 0.0]
	material_efficencies = [0.0, 0.0, 0.0, 0.0]
	loudness = [0.0, 0.0, 0.0, 0.0]
	damaging = false
	wld_strength = 0.0
	wld_volume = 0.0

	if wld_source_model_id <= 0:
		return

	var original := WldOriginalData.get_entry("tools", wld_source_model_id)
	if original.is_empty():
		return

	has_original_wld_data = true

	# WLD tool weights use hundredths of the gameplay kg scale:
	# e.g. 0.12 in the WLD corresponds to the original game's 12 kg tool value.
	weight = float(original.get("weight", 0.0)) * ORIGINAL_TOOL_WEIGHT_SCALE
	value = int(roundi(float(original.get("value", 0.0))))
	wld_strength = float(original.get("strength", 0.0))
	wld_volume = float(original.get("volume", 0.0))
	damaging = bool(original.get("damaging", false))

	tool_efficencies = [
		float(original.get("pick_locks", 0.0)) * 100.0,
		float(original.get("pick_safes", 0.0)) * 100.0,
		float(original.get("alarm_systems", 0.0)) * 100.0
	]

	var applicability: Dictionary = original.get("applicability", {})
	material_efficencies = [
		float(applicability.get("wood", 0.0)) * 100.0,
		float(applicability.get("steel", 0.0)) * 100.0,
		float(applicability.get("glass", 0.0)) * 100.0,
		float(applicability.get("high_tech", 0.0)) * 100.0
	]

	var original_noise: Dictionary = original.get("noise", {})
	loudness = [
		float(original_noise.get("wood", 0.0)) * 100.0,
		float(original_noise.get("steel", 0.0)) * 100.0,
		float(original_noise.get("glass", 0.0)) * 100.0,
		float(original_noise.get("high_tech", 0.0)) * 100.0
	]

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	super(delta)
	
