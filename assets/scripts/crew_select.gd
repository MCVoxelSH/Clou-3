extends Control
## Startbildschirm: Crew wählen, dann die Mission laden.

@export_file("*.tscn") var mission := "res://assets/Scenes/Missions/Test Scene.tscn"
@export var max_crew := 4  ## so viele Burglar-Knoten hat die Mission

var _grid := PagedGrid.new()
var _start := Button.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var rows := VBoxContainer.new()
	add_child(rows)
	rows.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 20)

	_grid.max_selected = max_crew
	_grid.closable = false
	_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var entries: Array[CatalogEntry] = []
	for data in CharacterData.load_playable():
		entries.append(CatalogEntry.from_character(data))
	_grid.set_entries(entries)
	_grid.selection_changed.connect(_update_button)
	rows.add_child(_grid)

	_start.pressed.connect(_on_start)
	rows.add_child(_start)
	_update_button(_grid.selected)


func _update_button(crew: Array) -> void:
	_start.text = "Los geht's (%d / %d)" % [crew.size(), max_crew]
	_start.disabled = crew.is_empty()


func _on_start() -> void:
	Global.crew.assign(_grid.selected)
	get_tree().change_scene_to_file(mission)
