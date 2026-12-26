extends "res://assets/scripts/character.gd"
 
@onready var bag= $Bag
 
## Platz in Global.crew: Burglar1 = 0, Burglar2 = 1, ... (-1 = nicht verwendet)
@export var slot := -1
# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	if data:
		_apply_data()
	
	if slot >= 0 and not Global.crew.is_empty():
		if slot >= Global.crew.size():
			# unbenutzter Platz: darf von control.gd nicht mitgezählt werden
			remove_from_group("Actor")
			process_mode = Node.PROCESS_MODE_DISABLED
			queue_free()
			return
		data = Global.crew[slot]
	super()
	
	if(process_mode == PROCESS_MODE_DISABLED):
		self.call_deferred("queue_free")
	
	for c in GlobalFunctions.get_all_children(self):
		if(c.name == "Bag2" || c.name == "Bag3"):
			c.visible = false
		elif(c.name == "Bag1" && is_guard):
			c.visible = false
 
# Called every frame. 'delta' is the elapsed time since the previous frame.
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
		
 
