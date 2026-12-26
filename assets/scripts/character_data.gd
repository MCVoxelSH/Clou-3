class_name CharacterData
extends Resource
## Alles, was einen Charakter von einem anderen unterscheidet.

const FOLDER := "res://data/characters/"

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


static func load_playable() -> Array[CharacterData]:
	var result: Array[CharacterData] = []
	for file in ResourceLoader.list_directory(FOLDER):
		if file.ends_with(".tres"):
			var data := load(FOLDER + file) as CharacterData
			if data and data.playable:
				result.append(data)
	return result
