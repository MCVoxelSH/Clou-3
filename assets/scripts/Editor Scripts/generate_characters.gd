@tool
extends EditorScript
## Im Skripteditor öffnen und mit "Datei > Ausführen" starten.
## Legt je spielbarem Modell eine .tres an; vorhandene Dateien bleiben unverändert.

## An den tatsächlichen Ort deines animfix-Ordners anpassen (mit / am Ende).
const MODELS := "res://Clou2/Clou2_unpack_new_textures/animfix/models/Characters/"
const LAST_FRAME := 1383.0  # höchster Frame in character.gd ANIMATIONS
const FPS := 24.0


func _run() -> void:
	if not DirAccess.dir_exists_absolute(MODELS):
		push_error("Ordner nicht gefunden: " + MODELS)
		return
	DirAccess.make_dir_recursive_absolute(CharacterData.FOLDER)
	for file in DirAccess.get_files_at(MODELS):
		if not file.ends_with(".glb"):
			continue
		var target := CharacterData.FOLDER + file.get_basename() + ".tres"
		if ResourceLoader.exists(target):
			continue
		var data := CharacterData.new()
		data.model = load(MODELS + file)
		data.display_name = file.get_basename().rsplit("_", true, 1)[0]
		if not _has_everything(data.model):
			print("übersprungen (joint1 oder Animation fehlt): ", file)
			continue
		data.playable = true
		ResourceSaver.save(data, target)
		print("angelegt: ", target)


func _has_everything(scene: PackedScene) -> bool:
	var model := scene.instantiate()
	var player := model.find_child("AnimationPlayer") as AnimationPlayer
	var ok := model.find_child("joint1") != null and player != null \
			and player.has_animation("Take 001") \
			and player.get_animation("Take 001").length >= LAST_FRAME / FPS
	model.free()
	return ok
