class_name CharacterData
extends Resource
## Alles, was einen Charakter von einem anderen unterscheidet.

const FOLDER := "res://data/characters/"
const WldOriginalData = preload("res://assets/scripts/wld_original_data.gd")

@export var display_name := ""
@export var model: PackedScene
## Schlösser, Safes, Alarmanlagen
@export var skills: Array[int] = [0, 0, 0]
@export var speed := 0.0
@export var max_capacity := 0.0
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
var has_original_body_weight := false
var has_original_carry_capacity := false
var original_wld_custom_values: Array[float] = []


static func _normalise_source_name(value: String) -> String:
	return WldOriginalData.normalise_source_name(value)

func _get_source_model_id() -> String:
	if model == null:
		return ""

	var parts := model.resource_path.get_file().get_basename().split("_")
	if parts.is_empty():
		return ""
	var candidate := String(parts[parts.size() - 1])
	return candidate if candidate.is_valid_int() else ""


func apply_original_wld_data() -> void:
	has_original_wld_data = false
	has_original_body_weight = false
	has_original_carry_capacity = false
	source_model_id = -1
	original_wld_source_name = ""
	original_wld_occupation = ""
	body_weight = 0.0
	speed = 0.0
	max_capacity = 0.0
	skills = [0, 0, 0]
	original_wld_custom_values.clear()

	var model_id := _get_source_model_id()
	if model_id == "":
		return

	var selected_entry := WldOriginalData.get_entry(
		"characters",
		int(model_id),
		display_name
	)
	if selected_entry.is_empty():
		return

	has_original_wld_data = true
	source_model_id = int(model_id)
	original_wld_source_name = String(selected_entry.get("source_name", ""))
	original_wld_occupation = String(selected_entry.get("occupation", ""))
	speed = float(selected_entry.get("speed", 0.0))

	var raw_values: Array = selected_entry.get("custom_values", [])
	for raw_value in raw_values:
		original_wld_custom_values.append(float(raw_value))

	# In character_a (WLD type 4), values[1] is the original body weight.
	# The WLD stores this directly in kg; unlike tool weights, no scaling is applied.
	if raw_values.size() >= 2:
		body_weight = float(raw_values[1])
		has_original_body_weight = body_weight > 0.0

	if raw_values.size() >= 5:
		skills[0] = roundi(float(raw_values[2]) * 100.0)
		skills[1] = roundi(float(raw_values[3]) * 100.0)
		skills[2] = roundi(float(raw_values[4]) * 100.0)

	if raw_values.size() >= 6:
		max_capacity = float(raw_values[5])
		has_original_carry_capacity = max_capacity > 0.0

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
