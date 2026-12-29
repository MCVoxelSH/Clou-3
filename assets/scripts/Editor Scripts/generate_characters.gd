@tool
extends EditorScript
## Im Skripteditor öffnen und mit "Datei > Ausführen" starten.
## Stellt zuerst bei allen Charaktermodellen den Positionskanal auf Never
## und legt danach je spielbarem Modell eine .tres an. Vorhandene Dateien bleiben unverändert.

const MODELS := "res://Clou2/Clou2_unpack_new_textures/models/Characters/"
const MODEL_DIRECTORIES := [
	MODELS,
	"res://Clou2/Clou2_unpack_new_textures/animfix/models/Characters/",
	"res://Clou2/Clou2_unpack_new_textures/animfix/models/Characters_2209/",
	"res://Clou2/Clou2_unpack_new_textures/models/Characters_2209/",
	"res://Clou2/Clou2_unpack_new_textures/animfix/models/Characters_NEW_D/",
	"res://Clou2/Clou2_unpack_new_textures/models/Characters_NEW_D/"
	
]
const LAST_FRAME := 1383.0  # höchster Frame in character.gd ANIMATIONS
const FPS := 24.0
const POSITION_TRACKS_NEVER := 2
const ANIMATION_PLAYER_IMPORT_ID := "PATH:AnimationPlayer"


func _run() -> void:
	if not DirAccess.dir_exists_absolute(MODELS):
		push_error("Ordner nicht gefunden: " + MODELS)
		return

	var files_to_reimport := PackedStringArray()
	for directory in MODEL_DIRECTORIES:
		if not DirAccess.dir_exists_absolute(directory):
			push_warning("Charaktermodell-Ordner nicht gefunden: " + directory)
			continue

		for file in DirAccess.get_files_at(directory):
			if file.ends_with(".glb"):
				var model_path:String = directory + file
				if _set_position_tracks_never(model_path):
					files_to_reimport.append(model_path)

	if not files_to_reimport.is_empty():
		print("Importiere %d Charaktermodelle mit Position = Never neu." % files_to_reimport.size())
		EditorInterface.get_resource_filesystem().reimport_files(files_to_reimport)
	else:
		print("Alle Charaktermodelle verwenden bereits Position = Never.")

	DirAccess.make_dir_recursive_absolute(CharacterData.FOLDER)
	for file in DirAccess.get_files_at(MODELS):
		if not file.ends_with(".glb"):
			continue
		var target := CharacterData.FOLDER + file.get_basename() + ".tres"
		if ResourceLoader.exists(target):
			continue

		var model_path := MODELS + file
		var model := ResourceLoader.load(
			model_path,
			"",
			ResourceLoader.CACHE_MODE_REPLACE
		) as PackedScene
		if model == null:
			push_warning("Charaktermodell konnte nicht geladen werden: " + model_path)
			continue

		var data := CharacterData.new()
		data.model = model
		data.display_name = file.get_basename().rsplit("_", true, 1)[0]
		if not _has_everything(data.model):
			print("übersprungen (joint1 oder Animation fehlt): ", file)
			continue
		data.playable = true
		ResourceSaver.save(data, target)
		print("angelegt: ", target)


func _set_position_tracks_never(model_path: String) -> bool:
	var import_path := model_path + ".import"
	var config := ConfigFile.new()
	var error := config.load(import_path)
	if error != OK:
		push_warning("Importeinstellungen konnten nicht gelesen werden: " + import_path)
		return false

	var subresources: Dictionary = config.get_value("params", "_subresources", {})
	var nodes: Dictionary = subresources.get("nodes", {})
	var animation_player_settings: Dictionary = nodes.get(ANIMATION_PLAYER_IMPORT_ID, {})

	if int(animation_player_settings.get("import_tracks/position", -1)) == POSITION_TRACKS_NEVER:
		return false

	animation_player_settings["import_tracks/position"] = POSITION_TRACKS_NEVER
	nodes[ANIMATION_PLAYER_IMPORT_ID] = animation_player_settings
	subresources["nodes"] = nodes
	config.set_value("params", "_subresources", subresources)

	error = config.save(import_path)
	if error != OK:
		push_warning("Importeinstellungen konnten nicht gespeichert werden: " + import_path)
		return false

	return true


func _has_everything(scene: PackedScene) -> bool:
	var model := scene.instantiate()
	var player := model.find_child("AnimationPlayer") as AnimationPlayer
	var ok := (
		model.find_child("joint1") != null
		and player != null
		and player.has_animation("Take 001")
		and player.get_animation("Take 001").length >= LAST_FRAME / FPS
	)
	model.free()
	return ok
