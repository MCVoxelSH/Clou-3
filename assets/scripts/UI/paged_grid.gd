class_name PagedGrid
extends RefCounted
## Allgemeine Seitenverwaltung für beliebige Einträge.
## Die Einträge bleiben die originalen Objekte bzw. Daten des jeweiligen Systems.

signal page_changed(current_page: int, page_count: int)
signal items_changed(item_count: int, page_count: int)

var items: Array = []
var items_per_page: int = 12:
	set(value):
		items_per_page = maxi(value, 1)
		_clamp_current_page()

var current_page: int = 0


func set_items(new_items: Array, reset_page: bool = false) -> void:
	var old_page := current_page
	items = new_items.duplicate()

	if reset_page:
		current_page = 0
	else:
		_clamp_current_page()

	items_changed.emit(items.size(), get_page_count())

	if current_page != old_page:
		page_changed.emit(current_page, get_page_count())


func clear() -> void:
	set_items([], true)


func reset_page() -> void:
	set_page(0)


func get_page_count() -> int:
	if items.is_empty():
		return 0

	return ceili(float(items.size()) / float(maxi(items_per_page, 1)))


func get_current_page_items() -> Array:
	return get_page_items(current_page)


func get_page_items(page: int) -> Array:
	var page_count := get_page_count()
	if page_count == 0:
		return []

	var safe_page := clampi(page, 0, page_count - 1)
	var start := safe_page * items_per_page
	var end := mini(start + items_per_page, items.size())
	return items.slice(start, end)


func set_page(page: int) -> bool:
	var page_count := get_page_count()
	var new_page := clampi(page, 0, maxi(page_count - 1, 0))

	if new_page == current_page:
		return false

	current_page = new_page
	page_changed.emit(current_page, page_count)
	return true


func next_page() -> bool:
	if !has_next_page():
		return false

	return set_page(current_page + 1)


func previous_page() -> bool:
	if !has_previous_page():
		return false

	return set_page(current_page - 1)


func has_next_page() -> bool:
	return current_page + 1 < get_page_count()


func has_previous_page() -> bool:
	return current_page > 0


func get_current_page_number() -> int:
	if get_page_count() == 0:
		return 0

	return current_page + 1


func _clamp_current_page() -> void:
	current_page = clampi(current_page, 0, maxi(get_page_count() - 1, 0))
