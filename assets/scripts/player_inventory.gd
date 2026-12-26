extends Node
## Dauerhaftes Spielerinventar außerhalb der Einbruchsmissionen.
## Der Bestand wird pro Spielstand in user://player_inventory.cfg gespeichert.

signal inventory_changed

const SAVE_PATH := "user://player_inventory.cfg"
const INVENTORY_VERSION := 2

const TOOL_IDS: Array[String] = [
	"Crowbar",
	"SolderingIron",
	"Axe",
	"Drill",
	"Lockpick",
	"HandDrill"
]

# Bis zu zwölf identische Werkzeuge können für vier Einbrecher mit jeweils
# drei Werkzeugplätzen verteilt werden.
# Spätere Shops, Belohnungen oder Fundsysteme können add_tool() verwenden.
const STARTING_TOOL_COUNTS := {
	"Crowbar": 12,
	"SolderingIron": 12,
	"Axe": 12,
	"Drill": 12,
	"Lockpick": 12,
	"HandDrill": 12
}

var _tool_counts: Dictionary = {}


func _ready() -> void:
	load_inventory()


func load_inventory() -> void:
	var config := ConfigFile.new()
	var error := config.load(SAVE_PATH)

	if error == OK:
		var saved_version := int(config.get_value("inventory", "version", 1))
		for tool_id in TOOL_IDS:
			var saved_count: Variant = config.get_value(
				"tools",
				tool_id,
				STARTING_TOOL_COUNTS.get(tool_id, 0)
			)
			var count := maxi(int(saved_count), 0)
			if saved_version < INVENTORY_VERSION:
				count = maxi(count, int(STARTING_TOOL_COUNTS.get(tool_id, 0)))
			_tool_counts[tool_id] = count

		# Einmalige Migration: bestehende Spielstände bekommen genügend Kopien
		# für Mehrfachzuweisungen. Spätere Käufe/Verkäufe bleiben erhalten.
		if saved_version < INVENTORY_VERSION:
			save_inventory()
	elif error == ERR_FILE_NOT_FOUND:
		_tool_counts = STARTING_TOOL_COUNTS.duplicate(true)
		save_inventory()
	else:
		push_warning(
			"Spielerinventar konnte nicht geladen werden (%s). Es wird vorläufig die Startausrüstung verwendet."
			% error
		)
		_tool_counts = STARTING_TOOL_COUNTS.duplicate(true)

	inventory_changed.emit()


func save_inventory() -> Error:
	var config := ConfigFile.new()
	config.set_value("inventory", "version", INVENTORY_VERSION)

	for tool_id in TOOL_IDS:
		config.set_value("tools", tool_id, get_tool_count(tool_id))

	var error := config.save(SAVE_PATH)
	if error != OK:
		push_error("Spielerinventar konnte nicht gespeichert werden: %s" % error)

	return error


func get_tool_count(tool_id: String) -> int:
	if not TOOL_IDS.has(tool_id):
		return 0
	return maxi(int(_tool_counts.get(tool_id, 0)), 0)


func get_tool_counts() -> Dictionary:
	return _tool_counts.duplicate(true)


func get_owned_tool_ids() -> Array[String]:
	var result: Array[String] = []
	for tool_id in TOOL_IDS:
		if get_tool_count(tool_id) > 0:
			result.append(tool_id)
	return result


func has_tool(tool_id: String) -> bool:
	return get_tool_count(tool_id) > 0


func add_tool(tool_id: String, amount: int = 1) -> bool:
	if not TOOL_IDS.has(tool_id) or amount <= 0:
		return false

	_tool_counts[tool_id] = get_tool_count(tool_id) + amount
	if save_inventory() != OK:
		_tool_counts[tool_id] = maxi(get_tool_count(tool_id) - amount, 0)
		return false

	inventory_changed.emit()
	return true


func remove_tool(tool_id: String, amount: int = 1) -> bool:
	if not TOOL_IDS.has(tool_id) or amount <= 0:
		return false
	if get_tool_count(tool_id) < amount:
		return false

	_tool_counts[tool_id] = get_tool_count(tool_id) - amount
	if save_inventory() != OK:
		_tool_counts[tool_id] = get_tool_count(tool_id) + amount
		return false

	inventory_changed.emit()
	return true


func set_tool_count(tool_id: String, amount: int) -> bool:
	if not TOOL_IDS.has(tool_id) or amount < 0:
		return false

	var old_count := get_tool_count(tool_id)
	_tool_counts[tool_id] = amount
	if save_inventory() != OK:
		_tool_counts[tool_id] = old_count
		return false

	inventory_changed.emit()
	return true
