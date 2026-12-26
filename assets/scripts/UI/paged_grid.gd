class_name PagedGrid
extends RefCounted
## Allgemeine Seitenverwaltung für Arrays beliebigen Inhalts.
## PagedGrid erzeugt oder verändert die Einträge selbst nicht.

signal page_changed(current_page: int, page_count: int)
signal items_changed(item_count: int, page_count: int)

var items: Array = []
var items_per_page: int = 1
var current_page: int = 0


func set_items(new_items: Array) -> void:
	var previous_page := current_page
	var previous_page_count := get_page_count()

	items = new_items.duplicate()
	current_page = clampi(current_page, 0, maxi(get_page_count() - 1, 0))

	items_changed.emit(items.size(), get_page_count())

	if current_page != previous_page or get_page_count() != previous_page_count:
		page_changed.emit(current_page, get_page_count())


func get_page_count() -> int:
	if items.is_empty():
		return 0

	return ceili(float(items.size()) / float(maxi(items_per_page, 1)))


func get_current_page_items() -> Array:
	return get_page_items(current_page)


func get_page_items(page: int) -> Array:
	var result: Array = []
	var page_count := get_page_count()

	if page_count == 0:
		return result

	var safe_page := clampi(page, 0, page_count - 1)
	var start_index := safe_page * maxi(items_per_page, 1)
	var end_index := mini(start_index + maxi(items_per_page, 1), items.size())

	for index in range(start_index, end_index):
		result.append(items[index])

	return result


func set_page(page: int) -> bool:
	var new_page := clampi(page, 0, maxi(get_page_count() - 1, 0))

	if new_page == current_page:
		return false

	current_page = new_page
	page_changed.emit(current_page, get_page_count())
	return true


func next_page() -> bool:
	if current_page + 1 >= get_page_count():
		return false

	return set_page(current_page + 1)


func previous_page() -> bool:
	if current_page <= 0:
		return false

	return set_page(current_page - 1)


func has_next_page() -> bool:
	return current_page + 1 < get_page_count()


func has_previous_page() -> bool:
	return current_page > 0


func get_page_number() -> int:
	return current_page + 1
