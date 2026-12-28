class_name CharacterData
extends Resource
## Alles, was einen Charakter von einem anderen unterscheidet.

const FOLDER := "res://data/characters/"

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

@export_category("Original WLD")
@export var has_original_wld_data := false
@export var source_model_id := -1
@export var original_wld_source_name := ""
@export var original_wld_character_type := -1
@export var original_wld_occupation := ""
@export var original_wld_speed := 0.0
@export var body_weight := 0.0
@export var has_original_body_weight := false
@export var has_original_carry_capacity := false
@export var original_wld_custom_values: Array[float] = []


## Compatibility with older callers. WLD values are already baked into this resource.
func apply_original_wld_data() -> void:
	pass


static func load_all() -> Array[CharacterData]:
	var result: Array[CharacterData] = []
	for file in ResourceLoader.list_directory(FOLDER):
		if not file.ends_with(".tres"):
			continue

		var data := load(FOLDER + file) as CharacterData
		if data != null:
			result.append(data)
	return result


static func load_playable() -> Array[CharacterData]:
	var result: Array[CharacterData] = []
	for file in ResourceLoader.list_directory(FOLDER):
		if not file.ends_with(".tres"):
			continue

		var data := load(FOLDER + file) as CharacterData
		if data != null and data.playable:
			result.append(data)
	return result
