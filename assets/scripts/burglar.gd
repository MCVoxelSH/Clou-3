extends "res://assets/scripts/character.gd"
 
@onready var bag= $Bag
 
## Platz in Global.crew: Burglar1 = 0, Burglar2 = 1, ... (-1 = nicht verwendet)
@export var slot := -1
# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	if slot >= 0 and not Global.crew.is_empty():
		if slot >= Global.crew.size():
			# Unbenutzter Platz darf von control.gd nicht mitgezählt werden.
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


func _apply_selected_tools(selected_tools: Array) -> void:
	# Die vorbereiteten doppelten Item-Nodes entfernen, bevor character.gd
	# in super() die Traglast aus den ausgewählten Werkzeugen berechnet.
	if bag == null or not is_instance_valid(bag):
		push_error("Die Tasche von %s konnte nicht gefunden werden." % name)
		return

	var camera := bag.get_node_or_null("SubViewport/Camera")
	if camera == null:
		push_error("Die Inventarkamera von %s konnte nicht gefunden werden." % name)
		return

	for item in camera.get_children():
		if item.is_in_group("Item") and not selected_tools.has(String(item.name)):
			camera.remove_child(item)
			item.free()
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
		
 
 
