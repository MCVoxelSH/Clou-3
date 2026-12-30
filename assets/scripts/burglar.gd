extends "res://assets/scripts/character.gd"

const ToolDataScript = preload("res://assets/scripts/tool_data.gd")
 
@onready var bag= $Bag
 
## Platz in Global.crew: Burglar1 = 0, Burglar2 = 1, ... (-1 = nicht verwendet)
@export var slot := -1
# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	if slot >= 0 and not Global.crew.is_empty():
		if slot >= Global.crew.size() or Global.crew[slot] == null:
			# Empty crew slots must not become active burglars after a reload.
			remove_from_group("Actor")
			process_mode = Node.PROCESS_MODE_DISABLED
			queue_free()
			return

		data = Global.crew[slot]
		if slot < Global.crew_tools.size():
			_apply_selected_tools(Global.crew_tools[slot])

	if data:
		_apply_data()
	super()

	if process_mode == ProcessMode.PROCESS_MODE_DISABLED:
		call_deferred("queue_free")

	for c in GlobalFunctions.get_all_children(self):
		if c.name == "Bag2" or c.name == "Bag3":
			c.visible = false
		elif c.name == "Bag1" and is_guard:
			c.visible = false


func _get_tool_ids() -> Array[String]:
	return ToolDataScript.get_ids()


func _apply_selected_tools(selected_tools: Array) -> void:
	# Im Inventar liegen mehrere Kopien bestimmter Werkzeuge (Crowbar2,
	# Crowbar3 usw.). Die Zuteilung speichert den Werkzeugtyp und darf ihn
	# deshalb auch mehrfach enthalten. Hier werden genau so viele Kopien
	# behalten, wie für diesen Einbrecher vorgesehen sind.
	if bag == null or not is_instance_valid(bag):
		push_error("Die Tasche von %s konnte nicht gefunden werden." % name)
		return

	var camera := bag.get_node_or_null("SubViewport/Camera")
	if camera == null:
		push_error("Die Inventarkamera von %s konnte nicht gefunden werden." % name)
		return

	var remaining_by_tool: Dictionary = {}
	for tool_id in selected_tools:
		var id := String(tool_id)
		if _get_tool_ids().has(id):
			remaining_by_tool[id] = int(remaining_by_tool.get(id, 0)) + 1

	for item in camera.get_children():
		if not item.is_in_group("Item"):
			continue

		var tool_id := _get_tool_id_from_item_name(String(item.name))
		var remaining := int(remaining_by_tool.get(tool_id, 0))

		if tool_id == "" or remaining <= 0:
			camera.remove_child(item)
			item.free()
		else:
			remaining_by_tool[tool_id] = remaining - 1


func _get_tool_id_from_item_name(item_name: String) -> String:
	for tool_id in _get_tool_ids():
		if item_name == tool_id:
			return tool_id

		if item_name.begins_with(tool_id):
			var suffix := item_name.substr(tool_id.length())
			if suffix.is_valid_int():
				return tool_id

	return ""


func _process(delta: float) -> void:
	super(delta)
 
func update_bag():
	if(current_carrying_weight >= max_capacity * 0.7):
		for c in GlobalFunctions.get_all_children(self):
			if(c.name == "Bag1" || c.name == "Bag2"):
				c.visible = false
			elif(c.name == "Bag3"):
				c.visible = true
	elif(current_carrying_weight >= max_capacity * 0.05):
		for c in GlobalFunctions.get_all_children(self):
			if(c.name == "Bag1" || c.name == "Bag3"):
				c.visible = false
			elif(c.name == "Bag2"):
				c.visible = true
	else:
		for c in GlobalFunctions.get_all_children(self):
			if(c.name == "Bag2" || c.name == "Bag3"):
				c.visible = false
			elif(c.name == "Bag1"):
				c.visible = true
		
 
 
