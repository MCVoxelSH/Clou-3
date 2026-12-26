class_name CharacterSelectionModel
extends RefCounted
## Daten-/Seitenlogik für die Charakterauswahl.
## Keine UI und kein CatalogEntry: Die eigentlichen CharacterData-Ressourcen bleiben erhalten.

const PagedGrid = preload("res://assets/scripts/UI/paged_grid.gd")

var paged_grid := PagedGrid.new()


func _init(items_per_page := 8) -> void:
	paged_grid.items_per_page = maxi(items_per_page, 1)
	paged_grid.set_items(CharacterData.load_playable())


func reload() -> void:
	paged_grid.set_items(CharacterData.load_playable())


func get_current_characters() -> Array:
	return paged_grid.get_current_page_items()


func next_page() -> bool:
	return paged_grid.next_page()


func previous_page() -> bool:
	return paged_grid.previous_page()


func get_page_number() -> int:
	return paged_grid.get_current_page_number()


func get_page_count() -> int:
	return paged_grid.get_page_count()
